import 'battle.dart';
import 'events.dart';
import 'movement.dart';
import 'tile.dart';

/// Chooses the one action an AI unit commits this phase.
UnitCommand chooseAiAction(Battle battle, BattleUnit unit) {
  final hostiles = battle.hostilesOf(unit);
  if (hostiles.isEmpty) {
    return UnitCommand(unit.id, unit.tile, ActionKind.wait);
  }
  final to = _chooseDestination(
    battle,
    unit,
    _chooseTarget(battle, unit, hostiles),
  );
  final inRange = battle.targetsFrom(unit, to);
  if (inRange.isEmpty) return UnitCommand(unit.id, to, ActionKind.wait);
  final victim = _firstLowest(
    inRange,
    (hostile) => to.distanceTo(hostile.tile),
  );
  return UnitCommand(unit.id, to, ActionKind.attack, target: victim.id);
}

BattleUnit _chooseTarget(
  Battle battle,
  BattleUnit unit,
  List<BattleUnit> hostiles,
) {
  // Units in the way are deliberately ignored here, but not when moving.
  final costs = movementCosts(battle.pack, unit.tile);
  final connected = hostiles.where((h) => costs.containsKey(h.tile));
  return connected.isEmpty
      ? _firstLowest(hostiles, (h) => unit.tile.distanceTo(h.tile))
      : _firstLowest(connected, (h) => costs[h.tile]!);
}

Tile _chooseDestination(Battle battle, BattleUnit unit, BattleUnit target) {
  final reachable = battle.reachableTiles(unit);
  final attacking = reachable.where(
    (tile) => battle.targetsFrom(unit, tile).isNotEmpty,
  );
  final options = [...attacking.isEmpty ? reachable : attacking]
    ..sort((a, b) {
      final byDistance = a
          .distanceTo(target.tile)
          .compareTo(b.distanceTo(target.tile));
      if (byDistance != 0) return byDistance;
      final byRow = a.row.compareTo(b.row);
      return byRow != 0 ? byRow : a.column.compareTo(b.column);
    });
  return options.first;
}

/// The item with the lowest score. Ties go to the first listed.
T _firstLowest<T>(Iterable<T> items, int Function(T item) score) =>
    items.reduce((best, item) => score(item) < score(best) ? item : best);
