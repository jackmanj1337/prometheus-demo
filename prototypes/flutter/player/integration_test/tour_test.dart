import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:prometheus_battle/battle.dart';
import 'package:prometheus_board/board.dart';
import 'package:prometheus_play/play.dart';

import '../test/support.dart';

const _pictures = String.fromEnvironment('PICTURES');

/// Plays in the real desktop app with its real fonts, and checks at each stop
/// that nothing needed is cut off or too small to read (U1).
///
/// With `--dart-define=PICTURES=<folder>` it also saves what the window shows.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  for (final (width, height) in [(1280.0, 800.0), (844.0, 390.0)]) {
    final name = '${width.round()}x${height.round()}';
    var stop = 0;

    Future<void> look(
      WidgetTester tester,
      String what, {
      bool mayScroll = false,
    }) async {
      _expectReadable(
        tester,
        Size(width, height),
        '$name $what',
        mayScroll: mayScroll,
      );
      if (_pictures.isEmpty) return;
      final view = tester.binding.renderViews.single;
      final layer = view.debugLayer! as OffsetLayer;
      final image = await layer.toImage(Offset.zero & Size(width, height));
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      final number = '${++stop}'.padLeft(2, '0');
      File('$_pictures/$name-$number-$what.png')
        ..createSync(recursive: true)
        ..writeAsBytesSync(data!.buffer.asUint8List());
    }

    Future<void> waitFor(
      WidgetTester tester,
      bool Function(Playback playback) isShown,
    ) async {
      for (var i = 0; i < 400; i++) {
        if (isShown(tester.session.playback)) return;
        await tester.pump(const Duration(milliseconds: 50));
      }
      fail('It was never shown');
    }

    testWidgets('a battle at $name', (tester) async {
      tester.useSize(width, height);
      final folder = folderWith([
        'reference-battle.json',
        'action-scripts.json',
      ]);
      final pads = FakePads();
      await tester.startPlayer(
        openPath: '$folder/reference-battle.json',
        pads: pads,
      );
      final mouse = PointerHands(tester, PointerDeviceKind.mouse);
      final touch = PointerHands(tester, PointerDeviceKind.touch);
      final pad = PadHands(tester, pads);

      await look(tester, 'start');
      await touch.button('Test setup');
      await look(tester, 'open-file');
      await touch.button('action-scripts.json');
      await look(tester, 'setups', mayScroll: true);
      await touch.button('Cancel');
      await touch.button('Change seed');
      await look(tester, 'seed');
      for (final digit in ['3', '2', '9']) {
        await touch.button(digit);
      }
      await touch.button('Use seed');
      await touch.button('Start battle');
      await look(tester, 'battle');

      final script = scriptNamed('FULL_win_from_start');
      await mouse.tile(at(4, 4));
      await look(tester, 'enemy-details');
      await mouse.tile(at(1, 6));
      await look(tester, 'reachable');
      await mouse.tile(at(3, 4));
      await look(tester, 'actions');
      await mouse.button('Attack Lancer');
      await look(tester, 'forecast');
      await mouse.button('Back');
      await mouse.button('Undo move');
      await mouse.button('Cancel');

      await pad.tile(at(0, 7));
      await look(tester, 'controller-reachable');
      await pad.tile(at(2, 5));
      await look(tester, 'controller-actions');
      await pad.press(PadButton.cancel);
      await pad.press(PadButton.cancel);
      await pad.openMenu();
      await look(tester, 'menu');
      await pad.button('End turn');
      await look(tester, 'end-turn');
      await pad.press(PadButton.cancel);

      // The first attack and the first enemy phase, watched in full.
      for (final command in script.commands.take(2).cast<UnitCommand>()) {
        await touch.tile(tester.session.battle.livingUnit(command.unit)!.tile);
        await touch.tile(command.to);
        if (command.kind == ActionKind.attack) {
          await touch.button('Attack Lancer');
          await touch.button('Attack');
          await waitFor(tester, (playback) => playback.cue != null);
          await look(tester, 'strike');
        } else {
          await touch.button('Wait');
        }
        await waitFor(tester, (playback) => !playback.isBusy);
        await tester.pumpAndSettle();
      }
      await look(tester, 'one-ready');
      await touch.tile(at(0, 6));
      await touch.tile(at(0, 6));
      await touch.button('Wait');
      await waitFor(tester, (playback) => !playback.isBusy);
      await touch.button('End turn');
      await waitFor(tester, (playback) => playback.banner != null);
      await tester.pump(const Duration(milliseconds: 50));
      await look(tester, 'enemy-phase');
      await waitFor(tester, (playback) => playback.actor != null);
      await look(tester, 'enemy-action');
      await waitFor(tester, (playback) => playback.cue != null);
      await look(tester, 'enemy-strike');
      await waitFor(tester, (playback) => !playback.isBusy);
      await tester.pumpAndSettle();
      await look(tester, 'turn-2');

      await playCommands(
        tester,
        script.commands.skip(4),
        (index) => [touch, mouse, pad][index % 3],
      );
      await look(tester, 'victory');
      await touch.button('Save log');
      await look(tester, 'save');
      await touch.button('Save');
      expect(
        readJson('$folder/reference_battle-seed-329.json'),
        runScript(referencePack(), script),
      );
      await look(tester, 'saved');
      await touch.openMenu();
      await touch.button('Show events');
      await look(tester, 'events');
      await touch.button('Close');
      await touch.button('Leave battle');

      for (final (from, to) in [
        ('skin-default', 'skin-alternate'),
        ('skin-alternate', 'skin-missing-image'),
      ]) {
        await touch.button(from);
        await touch.button(to);
        await tester.waitForImages();
        await touch.button('Start battle');
        await touch.tile(at(1, 6));
        await touch.tile(at(3, 4));
        await look(tester, to);
        await touch.openMenu();
        await touch.button('Leave battle');
      }
    });
  }
}

void _expectReadable(
  WidgetTester tester,
  Size size,
  String where, {
  required bool mayScroll,
}) {
  final screen = (Offset.zero & size).inflate(0.5);
  for (final element in find.byType(Text).hitTestable().evaluate()) {
    final text = element.widget as Text;
    final rect = tester.getRect(find.byElementPredicate((e) => e == element));
    expect(
      screen.contains(rect.topLeft) && screen.contains(rect.bottomRight),
      isTrue,
      reason: '$where: "${text.data}" is cut off at $rect',
    );
    final size =
        text.style?.fontSize ??
        DefaultTextStyle.of(element).style.fontSize ??
        0;
    expect(size, greaterThanOrEqualTo(12), reason: '$where: "${text.data}"');
  }
  if (find.byType(Board).evaluate().isNotEmpty) {
    final tile = tester.rectOf(at(0, 0));
    expect(tile.width, greaterThanOrEqualTo(40), reason: '$where: map size');
    expect(screen.contains(tile.topLeft), isTrue, reason: '$where: map');
    expect(
      screen.contains(tester.rectOf(at(7, 7)).bottomRight),
      isTrue,
      reason: '$where: map',
    );
  }
  if (mayScroll) return;
  for (final element in find.byType(SingleChildScrollView).evaluate()) {
    final state = tester.state<ScrollableState>(
      find
          .descendant(
            of: find.byElementPredicate((e) => e == element),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(
      state.position.maxScrollExtent,
      0,
      reason: '$where: something needed has to be scrolled to',
    );
  }
}
