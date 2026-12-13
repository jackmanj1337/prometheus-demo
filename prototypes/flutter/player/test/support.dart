import 'dart:convert';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:prometheus_battle/battle.dart';
import 'package:prometheus_board/board.dart';
import 'package:prometheus_play/play.dart';
import 'package:prometheus_player/src/player_app.dart';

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

Object? readJson(String path) => jsonDecode(File(path).readAsStringSync());

Pack referencePack() =>
    Pack.fromJson(jsonObject(readJson(milestonePath('reference-battle.json'))));

List<BattleScript> scripts() => [
  for (final json in readJson(milestonePath('action-scripts.json'))! as List)
    BattleScript.fromJson(jsonObject(json)),
];

BattleScript scriptNamed(String id) =>
    scripts().singleWhere((script) => script.id == id);

Tile at(int column, int row) => (column: column, row: row);

/// A new folder holding the given frozen files, deleted after the test.
String folderWith(List<String> names) {
  final folder = Directory.systemTemp.createTempSync('prometheus-test-');
  addTearDown(() => folder.deleteSync(recursive: true));
  for (final name in names) {
    final copy = '${folder.path}/${fileNameOf(name)}';
    File(milestonePath(name)).copySync(copy);
  }
  return folder.path;
}

/// A controller whose buttons a test holds.
final class FakePads implements PadSource {
  Set<PadButton> held = {};

  @override
  Set<PadButton> read() => held;

  @override
  void dispose() {}
}

/// Keeps a battle for as long as the test runs.
final class MemorySlot implements SaveSlot {
  String? text;
  bool isFull = false;

  @override
  String? read() => text;

  @override
  void write(String text) =>
      isFull ? throw StateError('no room') : this.text = text;
}

/// One way for a person to use the app. Tests mix them freely.
sealed class Hands {
  const Hands(this.tester);
  final WidgetTester tester;

  /// Chooses a tile on the map.
  Future<void> tile(Tile tile);

  /// Presses the button with this label.
  Future<void> button(String label);

  /// Takes back one step.
  Future<void> back(String label);

  Future<void> openMenu();

  Future<void> endTurn();

  Future<void> skip();
}

final class PointerHands extends Hands {
  const PointerHands(super.tester, this.kind);
  final PointerDeviceKind kind;

  @override
  Future<void> tile(Tile tile) async {
    await tester.tapAt(tester.rectOf(tile).center, kind: kind);
    await tester.pumpAndSettle();
  }

  @override
  Future<void> button(String label) async {
    final target = find.text(label).last;
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target.hitTestable(), kind: kind);
    await tester.pumpAndSettle();
  }

  @override
  Future<void> back(String label) => button(label);

  @override
  Future<void> openMenu() => button('Menu');

  @override
  Future<void> endTurn() async {
    await button('End turn');
    if (tester.shows('End anyway')) await button('End anyway');
  }

  @override
  Future<void> skip() async {
    // In a real window the results may finish on their own in the meantime.
    await tester.tap(find.text('Skip'), kind: kind);
    await tester.pumpAndSettle();
  }
}

final class PadHands extends Hands {
  const PadHands(super.tester, this.pads);
  final FakePads pads;

  Future<void> press(PadButton button) async {
    pads.held = {button};
    await tester.pump(const Duration(milliseconds: 40));
    pads.held = {};
    await tester.pump(const Duration(milliseconds: 40));
    await tester.pumpAndSettle();
  }

  @override
  Future<void> tile(Tile tile) async {
    Tile? cursor() => tester.widget<Board>(find.byType(Board)).cursor;
    if (cursor() == null) await press(PadButton.up);
    for (var moves = 0; cursor() != tile; moves++) {
      if (moves > 40) fail('The cursor never reached $tile');
      final (:column, :row) = cursor()!;
      await press(
        column != tile.column
            ? (column < tile.column ? PadButton.right : PadButton.left)
            : (row < tile.row ? PadButton.down : PadButton.up),
      );
    }
    await press(PadButton.accept);
  }

  /// Moves the focus with the direction pad until it is on [label].
  @override
  Future<void> button(String label) async {
    final target = find.text(label).last;
    for (var moves = 0; ; moves++) {
      final focus = FocusManager.instance.primaryFocus!;
      final isThere = find
          .descendant(
            of: find.byElementPredicate((e) => e == focus.context),
            matching: target,
            matchRoot: true,
          )
          .evaluate()
          .isNotEmpty;
      if (isThere) break;
      if (moves > 40) fail('The focus never reached "$label"');
      final away = tester.getCenter(target) - focus.rect.center;
      final size = focus.rect.size;
      await press(
        away.dy.abs() > size.height / 2
            ? (away.dy > 0 ? PadButton.down : PadButton.up)
            : (away.dx > 0 ? PadButton.right : PadButton.left),
      );
    }
    await press(PadButton.accept);
  }

  @override
  Future<void> back(String label) => press(PadButton.cancel);

  @override
  Future<void> openMenu() => press(PadButton.menu);

  @override
  Future<void> endTurn() async {
    await openMenu();
    await button('End turn');
    if (tester.shows('End anyway')) await button('End anyway');
  }

  @override
  Future<void> skip() => press(PadButton.cancel);
}

extension Player on WidgetTester {
  void useSize(double width, double height) {
    view
      ..physicalSize = Size(width, height)
      ..devicePixelRatio = 1;
    addTearDown(view.reset);
  }

  Future<void> startPlayer({
    String? openPath,
    PadSource? pads,
    SaveSlot? saves,
  }) async {
    await pumpWidget(
      PlayerApp(
        key: UniqueKey(),
        openPath: openPath,
        pads: pads ?? const NoPads(),
        saves: saves ?? const NoSaveSlot(),
      ),
    );
    await waitForImages();
  }

  /// Image decoding needs real time, which widget tests do not give.
  Future<void> waitForImages() async {
    for (var i = 0; i < 20; i++) {
      await runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await pump();
    }
    await pumpAndSettle();
  }

  bool shows(String text) => find.text(text).evaluate().isNotEmpty;

  /// Where a tile of the map is in the window.
  Rect rectOf(Tile tile) {
    final finder = find.byType(Board);
    final board = widget<Board>(finder);
    final geometry = BoardGeometry(
      board.pack,
      board.skin,
      getSize(finder),
      view.devicePixelRatio,
    );
    return geometry.rectOf(tile).shift(getTopLeft(finder));
  }

  BattleSession get session =>
      widget<BattleView>(find.byType(BattleView)).session;
}

/// Plays [commands] with [handsFor] choosing who makes each command. Before each
/// attack it opens the forecast, goes back and undoes the move, as A8 asks.
Future<void> playCommands(
  WidgetTester tester,
  Iterable<Command> commands,
  Hands Function(int command) handsFor,
) async {
  for (final (index, command) in commands.indexed) {
    final hands = handsFor(index);
    Tile tileOf(String? id) => tester.session.battle.livingUnit(id)!.tile;
    switch (command) {
      case EndPhase():
        await hands.endTurn();
      case UnitCommand(:final unit, :final to, :final kind, :final target):
        await hands.tile(tileOf(unit));
        await hands.tile(to);
        if (kind == ActionKind.attack) {
          final name = unitName(tester.session.pack, target!);
          await hands.button('Attack $name');
          expect(find.byKey(const ValueKey('forecast')), findsOneWidget);
          await hands.back('Back');
          await hands.back('Undo move');
          expect(tester.session.stage, Stage.choosingTile);
          await hands.tile(to);
          await hands.button('Attack $name');
        }
        await hands.button(switch (kind) {
          ActionKind.attack => 'Attack',
          ActionKind.wait => 'Wait',
          ActionKind.seize => 'Seize',
        });
    }
    if (tester.shows('Skip')) await hands.skip();
  }
}

/// Saves the log through the interface and reads it back from [path].
Future<String> saveLog(WidgetTester tester, Hands hands, String path) async {
  if (tester.session.stage != Stage.over) await hands.openMenu();
  await hands.button('Save log');
  await hands.button('Save');
  return File(path).readAsStringSync();
}
