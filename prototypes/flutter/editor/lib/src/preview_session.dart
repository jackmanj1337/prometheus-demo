import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:prometheus_battle/battle.dart';

/// One playtest: a battle plus what the person has selected but not committed.
///
/// It reads the pack and never changes it, so nothing here can reach the
/// working copy.
final class PreviewSession extends ChangeNotifier {
  PreviewSession(this.pack, {int seed = 1}) : _seed = seed {
    _battle = Battle(pack, seed: seed);
  }

  final Pack pack;
  int _seed;
  late Battle _battle;
  BattleUnit? _selected;
  Tile? _destination;

  int get seed => _seed;
  Battle get battle => _battle;
  BattleUnit? get selected => _selected;

  /// Where the selected unit would act, once chosen.
  Tile? get destination => _destination;

  bool get isOver => _battle.result != null;

  Set<Tile> get reachable => switch (_selected) {
    final unit? => _battle.reachableTiles(unit),
    null => const {},
  };

  /// Units the selected unit could attack from its destination.
  List<BattleUnit> get targets => switch ((_selected, _destination)) {
    (final unit?, final tile?) => _battle.targetsFrom(unit, tile),
    _ => const [],
  };

  bool get canSeize => switch ((_selected, _destination)) {
    (final unit?, final tile?) => _battle.canSeizeAt(unit, tile),
    _ => false,
  };

  List<StrikeForecast> forecast(BattleUnit target) =>
      _battle.forecast(_selected!, _destination!, target);

  /// Selects a unit, then a tile to act from, then a target.
  void press(Tile tile) {
    if (isOver) return;
    final unit = _unitAt(tile);
    if (unit != null && targets.contains(unit)) {
      act(ActionKind.attack, target: unit);
      return;
    }
    if (reachable.contains(tile)) {
      _destination = tile;
    } else if (unit != null &&
        !unit.hasActed &&
        unit.definition.faction == _battle.currentFaction.id) {
      _selected = unit;
      _destination = null;
    } else {
      _clear();
    }
    notifyListeners();
  }

  void cancel() {
    _clear();
    notifyListeners();
  }

  void act(ActionKind kind, {BattleUnit? target}) {
    _battle.apply(
      UnitCommand(_selected!.id, _destination!, kind, target: target?.id),
    );
    cancel();
  }

  void endTurn() {
    _battle.apply(const EndPhase());
    cancel();
  }

  /// Starts again from the beginning.
  void reset(int seed) {
    _seed = seed;
    _battle = Battle(pack, seed: seed);
    cancel();
  }

  /// The log in the form the headless runner writes.
  String get logText =>
      '${const JsonEncoder.withIndent('  ').convert(battleLog(_battle))}\n';

  void _clear() {
    _selected = null;
    _destination = null;
  }

  BattleUnit? _unitAt(Tile tile) {
    for (final unit in _battle.units) {
      if (unit.isAlive && unit.tile == tile) return unit;
    }
    return null;
  }
}
