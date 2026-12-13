import { inRange } from "./combat.ts";
import { costsIgnoringUnits, gridDistance, hostilesOf, reachableTiles, sameTile } from "./map.ts";
import type { Battle, BattleUnit, Tile } from "./types.ts";

/** The item with the lowest score. Ties go to the first listed. */
const nearest = <T>(items: readonly T[], score: (item: T) => number): T | undefined =>
  items.reduce<T | undefined>(
    (best, item) => (best === undefined || score(item) < score(best) ? item : best),
    undefined,
  );

function chooseTarget(battle: Battle, unit: BattleUnit): BattleUnit | undefined {
  const costs = costsIgnoringUnits(battle.pack, unit.tile);
  const costTo = (hostile: BattleUnit) =>
    costs.find((c) => sameTile(c.tile, hostile.tile))?.cost ?? Infinity;
  const hostiles = hostilesOf(battle, unit);
  const connected = hostiles.filter((h) => costTo(h) < Infinity);
  return connected.length > 0
    ? nearest(connected, costTo)
    : nearest(hostiles, (h) => gridDistance(unit.tile, h.tile));
}

/** Where an AI unit moves and whom it attacks. No victim means it waits there. */
export function chooseEnemyMove(
  battle: Battle,
  unit: BattleUnit,
): { readonly to: Tile; readonly victim: string | null } {
  const target = chooseTarget(battle, unit);
  if (!target) return { to: unit.tile, victim: null };

  const attackableFrom = (tile: Tile) =>
    hostilesOf(battle, unit).filter((h) => inRange(battle.pack, unit, tile, h.tile));
  const reachable = reachableTiles(battle, unit)
    .map((r) => r.tile)
    .sort((a, b) => a[1] - b[1] || a[0] - b[0]);
  const attacking = reachable.filter((tile) => attackableFrom(tile).length > 0);
  const to =
    nearest(attacking.length > 0 ? attacking : reachable, (t) => gridDistance(t, target.tile)) ??
    unit.tile;
  const victim = nearest(attackableFrom(to), (h) => gridDistance(to, h.tile));
  return { to, victim: victim?.base.id ?? null };
}
