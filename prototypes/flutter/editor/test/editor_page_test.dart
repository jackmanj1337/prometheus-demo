import 'dart:io';
import 'dart:ui' show AppExitResponse;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:prometheus_battle/battle.dart';
import 'package:prometheus_board/board.dart';
import 'package:prometheus_play/play.dart';

import 'support.dart';

void main() {
  void useDesktopSize(WidgetTester tester) {
    tester.view
      ..physicalSize = const Size(1280, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  testWidgets('E1: every edit can be made, undone and redone', (tester) async {
    useDesktopSize(tester);
    await tester.startEditor(copyOf('reference-battle.json'));

    /// Makes an edit, then checks [read] changes, returns and changes again.
    Future<void> check<T>(
      T Function(Pack pack) read,
      T expected,
      Future<void> Function() edit,
    ) async {
      final before = read(tester.shownPack);
      await edit();
      expect(read(tester.shownPack), expected);
      await tester.click('Undo');
      expect(read(tester.shownPack), before);
      await tester.click('Redo');
      expect(read(tester.shownPack), expected);
    }

    await check((p) => p.grid[0].join(), '.###....', () async {
      await tester.click('wall');
      await tester.dragTiles([(1, 0), (3, 0)]);
    });
    await check((p) => p.units[1].tile, at(2, 7), () async {
      await tester.click('Select and move');
      await tester.dragTiles([(1, 6), (2, 7)]);
    });
    await check((p) => p.units.length, 7, () async {
      await tester.click('Add unit like Blade');
      await tester.clickTile(5, 6);
    });
    expect(tester.shownPack.units.last.tile, at(5, 6));
    await check((p) => p.units.last.hp, 31, () async {
      await tester.type('Health', '31');
    });
    await check((p) => p.units.last.weapon, 'bow', () async {
      await tester.choose('sword', 'bow');
    });
    await check(
      (p) => p.objectives['allies']!.victory.single.tile,
      at(7, 2),
      () async {
        await tester.click('Move objective');
        await tester.clickTile(7, 2);
      },
    );
  });

  testWidgets('typed values that do not fit are explained and not kept', (
    tester,
  ) async {
    useDesktopSize(tester);
    await tester.startEditor(copyOf('reference-battle.json'));
    await tester.type('Health', '');
    expect(find.text('Enter a whole number.'), findsOneWidget);
    await tester.type('Health', '0');
    expect(find.text('The lowest value is 1.'), findsOneWidget);
    await tester.type('ID', 'blade');
    expect(find.text('Another entry already uses this ID.'), findsOneWidget);
    expect(tester.shownPack.units.first.id, 'captain');
    expect(tester.isEnabled('Undo'), isFalse);

    // Leaving the box brings the real value back.
    await tester.clickTile(0, 6);
    expect(find.text('Another entry already uses this ID.'), findsNothing);
    expect(find.widgetWithText(TextField, 'captain'), findsOneWidget);
  });

  testWidgets('E2: playing does not change what is saved', (tester) async {
    useDesktopSize(tester);
    final path = copyOf('reference-battle.json');
    await tester.startEditor(path);
    await tester.type('Health', '24');
    await tester.click('Save');
    final saved = File(path).readAsStringSync();
    await tester.type('Health', '25');

    await tester.click('Play');
    await tester.clickTile(1, 6);
    await tester.clickTile(3, 4);
    expect(find.text('Seize'), findsNothing);
    await tester.click('Attack Lancer');
    await tester.click('Attack');
    await tester.skip();
    await tester.endTurn();
    expect(find.text('Turn 2'), findsOneWidget);
    await tester.restart(7);
    expect(find.text('Turn 1'), findsOneWidget);
    expect(find.text('Battle starts with seed 7'), findsOneWidget);
    await tester.click('Return to editor');

    expect(find.textContaining('unsaved changes'), findsOneWidget);
    expect(File(path).readAsStringSync(), saved);
    await tester.click('Save');
    expect(
      File(path).readAsStringSync(),
      saved.replaceFirst('"hp": 24', '"hp": 25'),
    );
    await tester.click('Undo');
    expect(tester.shownPack.units.first.hp, 24);
  });

  testWidgets('the preview saves its log', (tester) async {
    useDesktopSize(tester);
    final path = copyOf('reference-battle.json');
    await tester.startEditor(path);
    await tester.click('Play');
    await tester.endTurn();
    await tester.click('Menu');
    await tester.click('Save log');
    await tester.click('Save');
    final log = File(path).parent.uri.resolve('reference_battle-seed-1.json');
    expect(
      readJson(log.toFilePath()),
      runScript(
        Pack.fromJson(referenceJson()),
        BattleScript.fromJson({
          'id': 'x',
          'seed': 1,
          'actions': [
            {'do': 'end_phase'},
          ],
        }),
      ),
    );
  });

  group('A7: a test setup is played in the preview:', () {
    final scripts = [
      for (final json in parseJson(
        File(milestonePath('action-scripts.json')).readAsStringSync(),
      ) as List)
        BattleScript.fromJson(jsonObject(json)),
    ];
    for (final script in scripts) {
      final expected = runScript(Pack.fromJson(referenceJson()), script);
      // The preview never offers the illegal commands that two scripts need.
      if ((expected['rejected']! as List).isNotEmpty) continue;
      testWidgets(script.id, (tester) async {
        useDesktopSize(tester);
        final path = copyOf('reference-battle.json');
        final folder = File(path).parent.path;
        File(milestonePath('action-scripts.json'))
            .copySync('$folder/action-scripts.json');
        await tester.startEditor(path);
        await tester.click('Play');
        await tester.click('Test setup');
        await tester.click('action-scripts.json');
        await tester.ensureVisible(find.text(script.id));
        await tester.click(script.id);
        await tester.play(script.commands);
        if (find.text('Save log').evaluate().isEmpty) {
          await tester.click('Menu');
        }
        await tester.click('Save log');
        await tester.click('Save');
        expect(readJson('$folder/${script.id}.json'), expected);
      });
    }
  });

  testWidgets('a file without test setups leaves the preview as it was', (
    tester,
  ) async {
    useDesktopSize(tester);
    final path = copyOf('reference-battle.json');
    await tester.startEditor(path);
    await tester.click('Play');
    await tester.endTurn();
    final session = tester.widget<BattleView>(find.byType(BattleView)).session;
    await tester.click('Test setup');
    await tester.click(fileNameOf(path));
    expect(find.textContaining('no test setup'), findsOneWidget);
    await tester.click('OK');
    expect(
      tester.widget<BattleView>(find.byType(BattleView)).session,
      same(session),
    );
  });

  testWidgets('E3: save as, close and reopen', (tester) async {
    useDesktopSize(tester);
    final path = copyOf('reference-battle.json');
    await tester.startEditor(path);
    await tester.clickTile(0, 7);
    await tester.type('Name', 'Mage "é戦"');
    await tester.click('Save as');
    await tester.enterText(find.byKey(const ValueKey('file name')), 'second');
    await tester.click('Save');
    expect(readJson(path), referenceJson());

    final second = File(path).parent.uri.resolve('second.json').toFilePath();
    await tester.pumpWidget(const SizedBox());
    await tester.startEditor(second);
    expect(tester.shownPack.units[2].name, 'Mage "é戦"');
    final expected = writeAt(referenceJson(), '/units/2/name', 'Mage "é戦"');
    expect(readJson(second), expected);
  });

  testWidgets('saving over another file asks first', (tester) async {
    useDesktopSize(tester);
    final path = copyOf('reference-battle.json');
    await tester.startEditor(path);
    await tester.click('Save as');
    await tester.click('Save');
    expect(find.textContaining('already exists'), findsOneWidget);
    await tester.click('Cancel');
    expect(File(path).readAsStringSync(), contains('\n    "lance"'));
  });

  group('E4: a broken pack', () {
    final expected = readJson(milestonePath('broken-packs/expected.json'));

    /// What an author does to fix each problem, starting from its entry in the
    /// problem list.
    final fixes = <String, Future<void> Function(WidgetTester)>{
      'missing_objective': (tester) => tester.click('Add seize objective'),
      'no_eligible_unit': (tester) async {
        await tester.clickTile(0, 6);
        await tester.ensureVisible(find.text('Can seize'));
        await tester.pumpAndSettle();
        await tester.click('Can seize');
      },
      'invalid_objective_tile': (tester) async {
        await tester.click('Pick on map');
        await tester.clickTile(6, 1);
      },
      'missing_protected_unit': (tester) => tester.choose('nobody', 'captain'),
      'unit_outside_map': (tester) async {
        await tester.click('Pick on map');
        await tester.clickTile(0, 7);
      },
      'unit_on_wall': (tester) => tester.dragTiles([(2, 3), (0, 7)]),
      'overlapping_units': (tester) => tester.dragTiles([(0, 6), (1, 6)]),
    };

    for (final MapEntry(key: name, value: answer) in expected.entries) {
      final opens = readAt(answer, '/opens_for_editing')! as bool;
      final code = readAt(answer, '/problems/0/code')! as String;
      final location = readAt(answer, '/problems/0/at')! as String;
      final message = ProblemCode.values
          .firstWhere((value) => value.code == code)
          .message;

      if (!opens) {
        testWidgets('$name is refused and the open pack stays', (tester) async {
          useDesktopSize(tester);
          await tester.startEditor(copyOf('reference-battle.json'));
          await tester.type('Health', '29');
          await tester.click('Open');
          await tester.enterText(
            find.byKey(const ValueKey('folder')),
            milestonePath('broken-packs/$name'),
          );
          await tester.testTextInput.receiveAction(TextInputAction.done);
          await tester.pumpAndSettle();
          await tester.click('Discard');
          expect(find.textContaining('$code at $location'), findsOneWidget);
          await tester.click('OK');
          expect(tester.shownPack.units.first.hp, 29);
          expect(tester.isEnabled('Undo'), isTrue);
        });
        continue;
      }

      testWidgets('$name opens, saves, and plays once fixed', (tester) async {
        useDesktopSize(tester);
        final path = copyOf('broken-packs/$name');
        final before = readJson(path);
        await tester.startEditor(path);
        expect(tester.isEnabled('Play'), isFalse);

        await tester.click('Save');
        expect(readJson(path), before);

        // Once in the list, and once where it can be fixed.
        await tester.click(message);
        expect(find.text(message).hitTestable(), findsNWidgets(2));

        await fixes[code]!(tester);
        expect(find.text(message), findsNothing);
        expect(tester.isEnabled('Play'), isTrue);
        await tester.click('Undo');
        expect(tester.isEnabled('Play'), isFalse);
        await tester.click('Redo');
        await tester.click('Play');
        expect(find.text('Turn 1'), findsOneWidget);
      });
    }
  });

  testWidgets('skins change, and missing art is announced', (tester) async {
    useDesktopSize(tester);
    await tester.startEditor(copyOf('reference-battle.json'));
    Future<void> choose(String from, String to) async {
      await tester.click(from);
      await tester.click(to);
      await tester.waitForSkin();
    }

    String skin() => tester.widget<Board>(find.byType(Board)).skin.name;
    await choose('skin-default', 'skin-alternate');
    expect(skin(), 'Alternate');
    await choose('skin-alternate', 'skin-missing-image');
    expect(find.textContaining('does_not_exist.png'), findsOneWidget);
    await tester.click('Play');
    expect(find.textContaining('does_not_exist.png'), findsOneWidget);
    await tester.endTurn();
    expect(find.text('Turn 2'), findsOneWidget);
    expect(tester.isEnabled('End turn'), isTrue);
  });

  testWidgets('keyboard shortcuts work, also after typing', (tester) async {
    useDesktopSize(tester);
    final path = copyOf('reference-battle.json');
    await tester.startEditor(path);
    Future<void> control(LogicalKeyboardKey key) async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(key);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
    }

    await tester.type('Health', '27');
    await control(LogicalKeyboardKey.keyS);
    expect(readAt(readJson(path), '/units/0/hp'), 27);
    await tester.dragTiles([(0, 6), (0, 5)]);
    await control(LogicalKeyboardKey.keyZ);
    expect(tester.shownPack.units.first.tile, at(0, 6));
    await control(LogicalKeyboardKey.keyY);
    expect(tester.shownPack.units.first.tile, at(0, 5));
  });

  testWidgets('closing with unsaved changes asks first', (tester) async {
    useDesktopSize(tester);
    final path = copyOf('reference-battle.json');
    await tester.startEditor(path);
    Future<AppExitResponse> close([String? answer]) async {
      final response = tester.binding.handleRequestAppExit();
      await tester.pumpAndSettle();
      if (answer != null) await tester.click(answer);
      return response;
    }

    expect(await close(), AppExitResponse.exit);
    await tester.type('Health', '27');
    expect(await close('Cancel'), AppExitResponse.cancel);
    expect(await close('Discard'), AppExitResponse.exit);
    expect(readAt(readJson(path), '/units/0/hp'), 20);
  });
}
