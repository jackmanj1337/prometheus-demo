import 'dart:collection';

import 'pack.dart';
import 'tile.dart';

/// The cheapest cost to enter each tile from [start], which costs 0.
///
/// Walls are never entered, nor are tiles where [blocked] is true. Tiles
/// costing more than [limit] are left out. Terrain must not have a negative
/// cost, which `Battle` refuses, or the cheapest route would never end.
Map<Tile, int> movementCosts(
  Pack pack,
  Tile start, {
  int? limit,
  bool Function(Tile tile)? blocked,
}) {
  final costs = {start: 0};
  final open = Queue.of([start]);
  while (open.isNotEmpty) {
    final tile = open.removeFirst();
    for (final next in tile.neighbours) {
      if (!pack.contains(next)) continue;
      final step = pack.terrainAt(next).cost;
      if (step == null || (blocked?.call(next) ?? false)) continue;
      final total = costs[tile]! + step;
      if (limit != null && total > limit) continue;
      final known = costs[next];
      if (known != null && known <= total) continue;
      costs[next] = total;
      open.add(next);
    }
  }
  return costs;
}
