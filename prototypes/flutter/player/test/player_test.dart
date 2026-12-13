import 'dart:convert';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:prometheus_battle/battle.dart';
import 'package:prometheus_board/board.dart';
import 'package:prometheus_play/play.dart';

import 'support.dart';

/// Logs saved through the interface, for `check.py` to compare with the frozen
/// ones.
const _played = 'build/played';

void main() {
  setUpAll(() => Directory(_played).createSync(recursive: true));

  test('the included battle is an exact copy of the frozen one', () {
    expect(
      File('assets/reference-battle.json').readAsBytesSync(),
      File(milestonePath('reference-battle.json')).readAsBytesSync(),
    );
  });

  group(
    'A8 and U2: the full battle, from the start page to a saved log, by',
    () {
      final script = scriptNamed('FULL_win_from_start');

      Future<void> play(
        WidgetTester tester,
        String name,
        List<Hands> Function(FakePads pads) allHands,
      ) async {
        final folder = folderWith(['reference-battle.json']);
        final pads = FakePads();
        await tester.startPlayer(
          openPath: '$folder/reference-battle.json',
          pads: pads,
        );
        final hands = allHands(pads);
        await hands.first.button('Change seed');
        for (final digit in '${script.seed}'.split('')) {
          await hands.first.button(digit);
        }
        await hands.first.button('Use seed');
        await hands.first.button('Start battle');
        await playCommands(
          tester,
          script.commands,
          (index) => hands[index % hands.length],
        );

        expect(find.text('Victory'), findsWidgets);
        expect(tester.shows('End turn'), isFalse);
        final path = '$folder/reference_battle-seed-329.json';
        final log = await saveLog(tester, hands.last, path);
        expect(jsonDecode(log), runScript(referencePack(), script));
        File('$_played/FULL_win_from_start-$name.json').writeAsStringSync(log);
      }

      for (final (name, width, height) in [
        ('1280x800', 1280.0, 800.0),
        ('844x390', 844.0, 390.0),
      ]) {
        testWidgets('mouse at $name', (tester) async {
          tester.useSize(width, height);
          await play(
            tester,
            'mouse-$name',
            (_) => [PointerHands(tester, PointerDeviceKind.mouse)],
          );
        });
        testWidgets('touch at $name', (tester) async {
          tester.useSize(width, height);
          await play(
            tester,
            'touch-$name',
            (_) => [PointerHands(tester, PointerDeviceKind.touch)],
          );
        });
        testWidgets('controller at $name', (tester) async {
          tester.useSize(width, height);
          await play(
            tester,
            'controller-$name',
            (pads) => [PadHands(tester, pads)],
          );
        });
        testWidgets('all three in turn at $name', (tester) async {
          tester.useSize(width, height);
          await play(
            tester,
            'mixed-$name',
            (pads) => [
              PointerHands(tester, PointerDeviceKind.mouse),
              PadHands(tester, pads),
              PointerHands(tester, PointerDeviceKind.touch),
            ],
          );
        });
      }
    },
  );

  group('A1 to A7: a test setup is chosen and played by mouse:', () {
    for (final script in scripts()) {
      final expected = runScript(referencePack(), script);
      if ((expected['rejected']! as List).isNotEmpty) continue;
      testWidgets(script.id, (tester) async {
        tester.useSize(1280, 800);
        final folder = folderWith([
          'reference-battle.json',
          'action-scripts.json',
        ]);
        final hands = PointerHands(tester, PointerDeviceKind.mouse);
        await tester.startPlayer(openPath: '$folder/reference-battle.json');
        await _chooseSetup(hands, script.id);
        await playCommands(tester, script.commands, (_) => hands);
        final log = await saveLog(tester, hands, '$folder/${script.id}.json');
        expect(jsonDecode(log), expected);
        File('$_played/${script.id}.json').writeAsStringSync(log);
      });
    }
  });

  testWidgets('A2: Blade on the objective is never offered Seize', (
    tester,
  ) async {
    tester.useSize(1280, 800);
    final folder = folderWith(['action-scripts.json', 'reference-battle.json']);
    final hands = PointerHands(tester, PointerDeviceKind.mouse);
    await tester.startPlayer(openPath: '$folder/reference-battle.json');
    await _chooseSetup(hands, 'A2_ineligible_rejected');
    await hands.tile(at(5, 1));
    await hands.tile(at(6, 1));
    expect(_menu(tester), ['Wait', 'Undo move']);
  });

  testWidgets('R8: illegal actions are never offered', (tester) async {
    tester.useSize(1280, 800);
    final folder = folderWith(['action-scripts.json', 'reference-battle.json']);
    final hands = PointerHands(tester, PointerDeviceKind.mouse);
    await tester.startPlayer(openPath: '$folder/reference-battle.json');
    await _chooseSetup(hands, 'R8_rejections');
    final before = tester.session.logText;

    await hands.tile(at(4, 4));
    expect(tester.session.selected, isNull, reason: 'an enemy unit');
    await hands.tile(at(1, 6));
    await hands.tile(at(7, 7));
    expect(tester.session.destination, isNull, reason: 'out of reach');
    await hands.tile(at(3, 4));
    await hands.tile(at(3, 4));
    expect(_menu(tester), ['Attack Lancer', 'Wait', 'Undo move']);
    expect(tester.session.logText, before);
    await hands.button('Wait');
    tester.session.playback.skip();
    await tester.pump();
    await hands.tile(at(3, 4));
    expect(tester.session.selected, isNull, reason: 'already acted');
  });

  testWidgets('menus match the rules wherever each unit can go', (
    tester,
  ) async {
    tester.useSize(1280, 800);
    await tester.startPlayer();
    final hands = PointerHands(tester, PointerDeviceKind.mouse);
    await hands.button('Start battle');
    final session = tester.session;
    final battle = session.battle;
    for (final unit in session.ready) {
      for (final tile in battle.reachableTiles(unit)) {
        await hands.tile(unit.tile);
        await hands.tile(tile);
        expect(_menu(tester), [
          for (final target in battle.units)
            if (battle.check(
                  UnitCommand(
                    unit.id,
                    tile,
                    ActionKind.attack,
                    target: target.id,
                  ),
                ) ==
                null)
              'Attack ${target.definition.name}',
          if (battle.check(UnitCommand(unit.id, tile, ActionKind.seize)) ==
              null)
            'Seize',
          'Wait',
          'Undo move',
        ], reason: '${unit.id} at $tile');
        await hands.button('Undo move');
        await hands.button('Cancel');
      }
    }
  });

  testWidgets('L1: the full battle gives the same log under every skin', (
    tester,
  ) async {
    tester.useSize(1280, 800);
    final folder = folderWith(['reference-battle.json']);
    final script = scriptNamed('FULL_win_from_start');
    final hands = PointerHands(tester, PointerDeviceKind.mouse);
    await tester.startPlayer(openPath: '$folder/reference-battle.json');
    var current = 'skin-default';
    for (final (skin, file) in [
      ('Alternate', 'skin-alternate'),
      ('Missing image test', 'skin-missing-image'),
    ]) {
      await hands.button(current);
      await hands.button(file);
      await tester.waitForImages();
      current = file;
      expect(find.byKey(const ValueKey('Skin')), findsOneWidget);
      await hands.button('Start battle');
      await _restart(tester, hands, script.seed);
      final shown = tester.widget<Board>(find.byType(Board)).skin;
      expect(
        find.textContaining('does_not_exist.png'),
        file == 'skin-missing-image' ? findsOneWidget : findsNothing,
        reason: '$skin, shown as ${shown.name}',
      );
      await playCommands(tester, script.commands, (_) => hands);
      final path = '$folder/reference_battle-seed-329.json';
      final log = await saveLog(tester, hands, path);
      expect(jsonDecode(log), runScript(referencePack(), script));
      File(path).deleteSync();
      File('$_played/FULL_win_from_start-$file.json').writeAsStringSync(log);
      await hands.button('Leave battle');
    }
  });

  testWidgets('the skin can change during a battle', (tester) async {
    tester.useSize(844, 390);
    final pads = FakePads();
    await tester.startPlayer(pads: pads);
    final hands = PadHands(tester, pads);
    await hands.button('Start battle');
    final before = tester.session.logText;
    await hands.openMenu();
    await hands.button('skin-default');
    await hands.button('skin-alternate');
    await tester.waitForImages();
    await hands.press(PadButton.cancel);
    expect(tester.widget<Board>(find.byType(Board)).skin.name, 'Alternate');
    expect(tester.session.logText, before);
    await hands.tile(at(1, 6));
    expect(tester.session.selected!.id, 'blade');
  });

  testWidgets('a banner over the map leaves the map as it was', (tester) async {
    tester.useSize(844, 390);
    await tester.startPlayer();
    final hands = PointerHands(tester, PointerDeviceKind.touch);
    await hands.button('Start battle');
    final before = tester.rectOf(at(7, 7));
    await hands.button('End turn');
    await tester.tap(find.text('End anyway'));
    await tester.pump();
    final banners = <String>{};
    while (tester.session.stage == Stage.watching) {
      banners.add(tester.session.playback.banner ?? '');
      expect(tester.rectOf(at(7, 7)), before);
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(banners, containsAll(['Enemy phase', 'Your phase']));
  });

  testWidgets('a battle is kept after every action and can be continued', (
    tester,
  ) async {
    tester.useSize(844, 390);
    final script = scriptNamed('FULL_win_from_start');
    final slot = MemorySlot();
    final hands = PointerHands(tester, PointerDeviceKind.touch);
    await tester.startPlayer(saves: slot);
    expect(tester.shows('Continue saved battle'), isFalse);
    await hands.button('Start battle');
    await _restart(tester, hands, script.seed);
    expect(slot.text, isNull);

    // The app is closed and opened again after every third command.
    for (var done = 0; done < script.commands.length; done += 3) {
      await playCommands(
        tester,
        script.commands.skip(done).take(3),
        (_) => hands,
      );
      final log = tester.session.logText;
      await tester.startPlayer(saves: slot);
      await hands.button('Continue saved battle');
      expect(tester.session.logText, log);
    }
    expect(find.text('Victory'), findsWidgets);
    expect(
      jsonDecode(tester.session.logText),
      runScript(referencePack(), script),
    );
  });

  testWidgets('play goes on when a battle cannot be kept or continued', (
    tester,
  ) async {
    tester.useSize(844, 390);
    final slot = MemorySlot()
      ..text = '{"save_version": 1}'
      ..isFull = true;
    final hands = PointerHands(tester, PointerDeviceKind.touch);
    await tester.startPlayer(saves: slot);
    await hands.button('Continue saved battle');
    expect(find.textContaining('cannot be continued'), findsOneWidget);
    await hands.button('Start battle');
    await hands.tile(at(1, 6));
    await hands.tile(at(1, 6));
    await hands.button('Wait');
    expect(find.textContaining('cannot be kept'), findsOneWidget);
    expect(tester.session.battle.events, hasLength(3));
  });

  testWidgets('screen readers can find and press tiles', (tester) async {
    tester.useSize(1280, 800);
    final semantics = tester.ensureSemantics();
    await tester.startPlayer();
    final hands = PointerHands(tester, PointerDeviceKind.mouse);
    await hands.button('Start battle');
    tester.semantics.tap(
      find.semantics.byLabel('1,6 plain, Blade, player, health 20'),
    );
    await tester.pumpAndSettle();
    expect(tester.session.selected!.id, 'blade');
    semantics.dispose();
  });

  testWidgets('seeds that browsers would round are refused', (tester) async {
    tester.useSize(1280, 800);
    await tester.startPlayer();
    final hands = PointerHands(tester, PointerDeviceKind.mouse);
    await hands.button('Change seed');
    await tester.enterText(
      find.byKey(const ValueKey('seed')),
      '9007199254740993',
    );
    await hands.button('Use seed');
    expect(find.textContaining('at most 15 digits'), findsOneWidget);
    await hands.button('Cancel');
    expect(find.text('1'), findsOneWidget);
  });

  testWidgets('a saved log is announced without covering a button', (
    tester,
  ) async {
    tester.useSize(844, 390);
    final folder = folderWith(['reference-battle.json']);
    await tester.startPlayer(openPath: '$folder/reference-battle.json');
    final hands = PointerHands(tester, PointerDeviceKind.touch);
    await hands.button('Start battle');
    await saveLog(tester, hands, '$folder/reference_battle-seed-1.json');
    expect(find.textContaining('Saved to'), findsOneWidget);
    await hands.button('End turn');
    expect(find.text('End anyway'), findsOneWidget);
    await hands.button('Keep playing');
    await tester.pump(const Duration(seconds: 5));
    expect(find.textContaining('Saved to'), findsNothing);
  });

  testWidgets('a window taller than wide can be played', (tester) async {
    tester.useSize(390, 844);
    await tester.startPlayer();
    final hands = PointerHands(tester, PointerDeviceKind.touch);
    await hands.button('Start battle');
    expect(tester.rectOf(at(0, 0)).width, greaterThanOrEqualTo(40));
    await hands.tile(at(1, 6));
    await hands.tile(at(3, 4));
    await hands.button('Attack Lancer');
    await hands.button('Attack');
    expect(tester.session.battle.events, hasLength(greaterThan(3)));
    tester.session.playback.skip();
    await tester.pumpAndSettle();
    await hands.endTurn();
    await hands.skip();
    expect(tester.session.playback.turn, 2);
  });

  testWidgets('a pack that cannot be played leaves the open one', (
    tester,
  ) async {
    tester.useSize(844, 390);
    final folder = folderWith([
      'broken-packs/unknown_version.json',
      'broken-packs/unit_on_wall.json',
      'specification.md',
    ]);
    File('$folder/specification.md').renameSync('$folder/text.json');
    await tester.startPlayer();
    final hands = PointerHands(tester, PointerDeviceKind.touch);
    for (final (file, reason) in [
      ('unknown_version.json', 'unknown_version at /format_version'),
      ('unit_on_wall.json', 'unit_on_wall at /units/'),
      ('text.json', 'not valid JSON'),
    ]) {
      await hands.button('Open pack');
      await tester.enterText(
        find.byKey(const ValueKey('folder')),
        '$folder/$file',
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.textContaining(reason), findsOneWidget, reason: file);
      expect(find.text('Reference battle'), findsWidgets);
    }
    await hands.button('Start battle');
    expect(find.byType(BattleView), findsOneWidget);
  });

  testWidgets('the keyboard can play too', (tester) async {
    tester.useSize(1280, 800);
    await tester.startPlayer();
    Future<void> keys(List<LogicalKeyboardKey> keys) async {
      for (final key in keys) {
        await tester.sendKeyEvent(key);
        await tester.pumpAndSettle();
      }
    }

    await keys([LogicalKeyboardKey.enter]);
    expect(find.byType(BattleView), findsOneWidget);
    // Blade, two up and two right, then the forecast.
    await keys([
      LogicalKeyboardKey.keyE,
      LogicalKeyboardKey.enter,
      LogicalKeyboardKey.arrowUp,
      LogicalKeyboardKey.arrowUp,
      LogicalKeyboardKey.arrowRight,
      LogicalKeyboardKey.arrowRight,
      LogicalKeyboardKey.enter,
      LogicalKeyboardKey.enter,
    ]);
    expect(tester.session.stage, Stage.forecast);
    await keys([LogicalKeyboardKey.escape, LogicalKeyboardKey.escape]);
    expect(tester.session.stage, Stage.choosingTile);
    await keys([LogicalKeyboardKey.keyM]);
    expect(find.text('Battle menu'), findsOneWidget);
    await keys([LogicalKeyboardKey.escape]);
    expect(find.text('Battle menu'), findsNothing);
  });

  testWidgets('a controller is ignored while another window is in front', (
    tester,
  ) async {
    tester.useSize(1280, 800);
    final pads = FakePads();
    await tester.startPlayer(pads: pads);
    void become(AppLifecycleState state) =>
        tester.binding.handleAppLifecycleStateChanged(state);
    become(AppLifecycleState.inactive);
    final hands = PadHands(tester, pads);
    await hands.press(PadButton.accept);
    expect(find.byType(BattleView), findsNothing);
    become(AppLifecycleState.resumed);
    await tester.pump(const Duration(milliseconds: 40));
    await hands.press(PadButton.accept);
    expect(find.byType(BattleView), findsOneWidget);
  });
}

/// The choices the panel offers now, in order.
List<String> _menu(WidgetTester tester) => [
  for (final text in tester.widgetList<Text>(
    find.descendant(
      of: find.descendant(
        of: find.byType(BattleView),
        matching: find.bySubtype<ButtonStyleButton>(),
      ),
      matching: find.byType(Text),
    ),
  ))
    if (text.data != 'Menu') text.data!,
];

Future<void> _chooseSetup(Hands hands, String id) async {
  await hands.button('Test setup');
  await hands.button('action-scripts.json');
  await hands.button(id);
  await hands.button('Start battle');
}

Future<void> _restart(WidgetTester tester, Hands hands, int seed) async {
  await hands.openMenu();
  await hands.button('Restart');
  await tester.enterText(find.byKey(const ValueKey('seed')), '$seed');
  await hands.button('Restart battle');
}
