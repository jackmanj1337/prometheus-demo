import {
  canSeizeAt,
  currentFaction,
  findUnit,
  hostilesOf,
  inRange,
  planExchange,
  reachableTiles,
  rejectionOf,
  type Action,
  type Battle,
  type BattleUnit,
  type PlannedStrike,
  type Tile,
} from "../simulation/index.ts";

/** What a person can do. Every choice comes from the simulation, so none is ever refused. */

export function canCommand(battle: Battle, id: string): boolean {
  const unit = findUnit(battle, id);
  return !battle.result && !!unit && !unit.acted && unit.base.faction === currentFaction(battle).id;
}

export interface Option {
  readonly action: Action;
  readonly target?: BattleUnit;
  readonly forecast?: readonly PlannedStrike[];
}

/** The menu for a unit that would end its move on a tile. */
export function optionsAt(battle: Battle, id: string, to: Tile): Option[] {
  const unit = findUnit(battle, id);
  if (!unit || rejectionOf(battle, { do: "wait", unit: id, to })) return [];
  const attacks = hostilesOf(battle, unit)
    .filter((target) => inRange(battle.pack, unit, to, target.tile))
    .map((target): Option => ({
      action: { do: "attack", unit: id, to, target: target.base.id },
      target,
      forecast: planExchange(battle.pack, { unit, tile: to }, { unit: target, tile: target.tile }),
    }));
  const seize: Option[] = canSeizeAt(battle, unit, to) ? [{ action: { do: "seize", unit: id, to } }] : [];
  return [...attacks, ...seize, { action: { do: "wait", unit: id, to } }];
}

/** Hostiles a unit could attack this phase, from one tile or from anywhere it can reach. */
export function attackable(battle: Battle, id: string, from: Tile | null): BattleUnit[] {
  const unit = findUnit(battle, id);
  if (!unit) return [];
  const tiles = from ? [from] : reachableTiles(battle, unit).map((r) => r.tile);
  return hostilesOf(battle, unit).filter((h) => tiles.some((t) => inRange(battle.pack, unit, t, h.tile)));
}
