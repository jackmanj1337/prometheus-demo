import 'dart:convert';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:prometheus_battle/battle.dart';
import 'package:prometheus_board/board.dart';
import 'package:prometheus_editor/src/editor_page.dart';
import 'package:prometheus_play/play.dart';

/// A frozen input, wherever the tests were started from.
String milestonePath(String name) {
  for (var folder = Directory.current; ; folder = folder.parent) {
    final file = File('${folder.path}/milestone-0/$name');
    if (file.existsSync()) return file.path;
    if (folder.path == folder.parent.path) {
      throw StateError('milestone-0/$name was not found above the tests');
    }
  }
}

Json readJson(String path) =>
    jsonObject(jsonDecode(File(path).readAsStringSync()));

Json referenceJson() => readJson(milestonePath('reference-battle.json'));

Tile at(int column, int row) => (column: column, row: row);

/// Copies a frozen pack to a new folder that is deleted after the test, and
/// returns the copy's path.
String copyOf(String name) {
  final folder = Directory.systemTemp.createTempSync('prometheus-test-');
  addTearDown(() => folder.deleteSync(recursive: true));
  final path = '${folder.path}${Platform.pathSeparator}pack.json';
  File(milestonePath(name)).copySync(path);
  return path;
}

/// Presses and reads the app the way an author would.
extension Author on WidgetTester {
  /// Starts the editor with the pack at [path] and waits for its images.
  Future<void> startEditor(String path) async {
    await pumpWidget(EditorApp(key: UniqueKey(), openPath: path));
    await waitForSkin();
  }

  /// Image decoding needs real time, which widget tests do not give.
  Future<void> waitForSkin() async {
    for (var i = 0; i < 20; i++) {
      await runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await pump();
    }
    await pumpAndSettle();
  }

  /// The middle of a tile on the board now showing.
  Offset tile(int column, int row) {
    final finder = find.byType(Board);
    final board = widget<Board>(finder);
    final geometry = BoardGeometry(
      board.pack,
      board.skin,
      getSize(finder),
      view.devicePixelRatio,
    );
    return getTopLeft(finder) + geometry.rectOf(at(column, row)).center;
  }

  Future<void> clickTile(int column, int row) async {
    await tapAt(tile(column, row), kind: PointerDeviceKind.mouse);
    await pumpAndSettle();
  }

  Future<void> dragTiles(List<(int, int)> tiles) async {
    final gesture = await startGesture(
      tile(tiles.first.$1, tiles.first.$2),
      kind: PointerDeviceKind.mouse,
    );
    for (final (column, row) in tiles.skip(1)) {
      await gesture.moveTo(tile(column, row));
      await pump();
    }
    await gesture.up();
    await pumpAndSettle();
  }

  Future<void> click(String text) async {
    final target = find.text(text).hitTestable();
    await tap(target.last, kind: PointerDeviceKind.mouse);
    await pumpAndSettle();
  }

  /// Ends the turn in the preview and waits for the enemy without watching.
  Future<void> endTurn() async {
    await click('End turn');
    if (find.text('End anyway').evaluate().isNotEmpty) {
      await click('End anyway');
    }
    await skip();
  }

  /// Shows the results still to come at once.
  Future<void> skip() async {
    if (find.text('Skip').evaluate().isNotEmpty) await click('Skip');
  }

  /// Gives [commands] in the preview by pressing tiles and buttons.
  Future<void> play(List<Command> commands) async {
    for (final command in commands) {
      final battle = widget<BattleView>(find.byType(BattleView)).session.battle;
      switch (command) {
        case EndPhase():
          await endTurn();
        case UnitCommand(:final unit, :final to, :final kind, :final target):
          final from = battle.livingUnit(unit)!.tile;
          await clickTile(from.column, from.row);
          await clickTile(to.column, to.row);
          if (battle.livingUnit(target) case final target?) {
            await click('Attack ${target.definition.name}');
          }
          await click(switch (kind) {
            ActionKind.attack => 'Attack',
            ActionKind.wait => 'Wait',
            ActionKind.seize => 'Seize',
          });
          await skip();
      }
    }
  }

  /// Starts the preview's battle again.
  Future<void> restart(int seed) async {
    await click('Menu');
    await click('Restart');
    await enterText(find.byKey(const ValueKey('seed')), '$seed');
    await click('Restart battle');
  }

  Finder field(String label) => find.widgetWithText(TextField, label);

  Future<void> type(String label, String text) async {
    await ensureVisible(field(label));
    await enterText(field(label), text);
    await pumpAndSettle();
  }

  /// Chooses from a dropdown found by its label or current text.
  Future<void> choose(String dropdown, String option) async {
    await ensureVisible(find.text(dropdown).last);
    await pumpAndSettle();
    await click(dropdown);
    await click(option);
  }

  /// Whether the button with this label can be pressed.
  bool isEnabled(String label) => widget<ButtonStyleButton>(
    find.ancestor(
      of: find.text(label),
      matching: find.bySubtype<ButtonStyleButton>(),
    ),
  ).enabled;

  /// The pack as the board shows it now.
  Pack get shownPack => widget<Board>(find.byType(Board)).pack;
}
