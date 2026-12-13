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
}) => _search(pack, start, limit, blocked).costs;

/// The tiles entered on one cheapest route from [start] to [end], for showing
/// a move. It is empty when the two are the same or no route exists.
List<Tile> cheapestRoute(
  Pack pack,
  Tile start,
  Tile end, {
  bool Function(Tile tile)? blocked,
}) {
  final previous = _search(pack, start, null, blocked).previous;
  final route = <Tile>[];
  for (Tile? tile = end; tile != null && tile != start; tile = previous[tile]) {
    if (!previous.containsKey(tile)) return const [];
    route.add(tile);
  }
  return route.reversed.toList();
}

({Map<Tile, int> costs, Map<Tile, Tile> previous}) _search(
  Pack pack,
  Tile start,
  int? limit,
  bool Function(Tile tile)? blocked,
) {
  final costs = {start: 0};
  final previous = <Tile, Tile>{};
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
      previous[next] = tile;
      open.add(next);
    }
  }
  return (costs: costs, previous: previous);
}
