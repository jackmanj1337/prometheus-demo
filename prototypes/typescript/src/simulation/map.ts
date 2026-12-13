import type { Battle, BattleUnit, Pack, Terrain, Tile } from "./types.ts";

export const sameTile = (a: Tile, b: Tile): boolean => a[0] === b[0] && a[1] === b[1];

export const gridDistance = (a: Tile, b: Tile): number =>
  Math.abs(a[0] - b[0]) + Math.abs(a[1] - b[1]);

/** Null when the tile is off the map. */
export function terrainAt(pack: Pack, tile: Tile): Terrain | null {
  const symbol = pack.grid[tile[1]]?.[tile[0]];
  return symbol === undefined ? null : (pack.terrain[symbol] ?? null);
}

export function allianceOf(pack: Pack, unit: BattleUnit): string {
  const faction = pack.factions.find((f) => f.id === unit.base.faction);
  if (!faction) throw new Error(`Unknown faction: ${unit.base.faction}`);
  return faction.alliance;
}

export const areHostile = (pack: Pack, a: BattleUnit, b: BattleUnit): boolean =>
  allianceOf(pack, a) !== allianceOf(pack, b);

export const livingUnits = (battle: Battle): BattleUnit[] => battle.units.filter((u) => u.hp > 0);

/** Living enemies of a unit, in pack order. */
export const hostilesOf = (battle: Battle, unit: BattleUnit): BattleUnit[] =>
  livingUnits(battle).filter((other) => areHostile(battle.pack, unit, other));

export interface TileCost {
  readonly tile: Tile;
  readonly cost: number;
  /** The step before this one on the cheapest way, or null at the start. */
  readonly previous: TileCost | null;
}

/** Cheapest cost from `start` to every tile that can be entered, including `start` at 0. */
function costsFrom(
  pack: Pack,
  start: Tile,
  canEnter: (tile: Tile) => boolean,
  limit: number,
): TileCost[] {
  const settled = new Map<string, TileCost>();
  const open: TileCost[] = [{ tile: start, cost: 0, previous: null }];
  while (open.length > 0) {
    const cheapest = open.reduce((best, entry, i) => (entry.cost < open[best]!.cost ? i : best), 0);
    const [current] = open.splice(cheapest, 1) as [TileCost];
    if (settled.has(current.tile.join())) continue;
    settled.set(current.tile.join(), current);
    const [column, row] = current.tile;
    const neighbours: Tile[] = [
      [column, row - 1],
      [column - 1, row],
      [column + 1, row],
      [column, row + 1],
    ];
    for (const tile of neighbours) {
      const step = terrainAt(pack, tile)?.cost ?? null;
      if (step === null || settled.has(tile.join()) || !canEnter(tile)) continue;
      const cost = current.cost + step;
      if (cost <= limit) open.push({ tile, cost, previous: current });
    }
  }
  return [...settled.values()];
}

/**
 * Tiles where a unit may end its move. It passes through allies but not
 * enemies, cannot stop on an occupied tile, and may always stay put.
 */
export function reachableTiles(battle: Battle, unit: BattleUnit): TileCost[] {
  const others = livingUnits(battle).filter((u) => u.base.id !== unit.base.id);
  const on = (tile: Tile) => others.filter((u) => sameTile(u.tile, tile));
  const free = (tile: Tile) => !on(tile).some((u) => areHostile(battle.pack, unit, u));
  return costsFrom(battle.pack, unit.tile, free, unit.mov).filter(
    ({ tile }) => sameTile(tile, unit.tile) || on(tile).length === 0,
  );
}

/** The tiles a unit crosses to a tile it can reach, without the one it starts on. */
export function pathTo(battle: Battle, unit: BattleUnit, to: Tile): Tile[] {
  const path: Tile[] = [];
  let step = reachableTiles(battle, unit).find((r) => sameTile(r.tile, to)) ?? null;
  for (; step?.previous; step = step.previous) path.unshift(step.tile);
  return path;
}

/** Movement cost to every tile as if no unit stood on the map. */
export const costsIgnoringUnits = (pack: Pack, start: Tile): TileCost[] =>
  costsFrom(pack, start, () => true, Infinity);
