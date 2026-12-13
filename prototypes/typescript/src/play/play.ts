import {
  allianceOf,
  commit,
  currentFaction,
  findUnit,
  livingUnits,
  reachableTiles,
  sameTile,
  startBattle,
  terrainAt,
  type Action,
  type Battle,
  type BattleUnit,
  type Pack,
  type Setup,
  type Tile,
} from "../simulation/index.ts";
import { attackable, canCommand, optionsAt, type Option } from "./options.ts";
import { framesBetween, unitsAtStart, unitsShown, type Frame } from "./playback.ts";

/** What the person is deciding. Nothing is committed until an order is confirmed. */
export type Stage =
  | { readonly kind: "map" }
  | { readonly kind: "move"; readonly unit: string }
  | { readonly kind: "orders"; readonly unit: string; readonly to: Tile }
  | { readonly kind: "forecast"; readonly unit: string; readonly to: Tile; readonly target: string };

/**
 * One battle in front of a person, as plain data. Mouse, touch, controller and
 * keyboard all end in the functions below, so they cannot behave differently.
 */
export interface Play {
  readonly battle: Battle;
  readonly stage: Stage;
  readonly cursor: Tile;
  /** What is still to be shown of the last commit. Orders wait until it is empty. */
  readonly frames: readonly Frame[];
}

const MAP: Stage = { kind: "map" };

export type Order = "attack" | "seize" | "wait";

export function startPlay(pack: Pack, seed: number, setup: Setup = {}): Play {
  const battle = startBattle(pack, seed, setup);
  const before: Battle = {
    ...battle,
    turn: setup.turn ?? 1,
    factionIndex: 0,
    units: unitsAtStart(battle, setup),
    log: [],
  };
  return {
    battle,
    stage: MAP,
    cursor: firstReady(battle) ?? [0, 0],
    frames: framesBetween(before, battle),
  };
}

/** A battle already under way, with nothing left to show. */
export const resumePlay = (battle: Battle): Play => ({
  battle,
  stage: MAP,
  cursor: firstReady(battle) ?? [0, 0],
  frames: [],
});

const firstReady = (battle: Battle): Tile | undefined => readyUnits(battle)[0]?.tile;

/** Units the person can still give an order to this phase. */
export const readyUnits = (battle: Battle): BattleUnit[] =>
  livingUnits(battle).filter((u) => canCommand(battle, u.base.id));

/** The alliance of the first person's faction, whose goals the player sees. */
export const ownAlliance = (pack: Pack): string =>
  pack.factions.find((f) => f.controller === "person")!.alliance;

/** Every legal order where the unit stands now, or none before it has moved. */
export function optionsOf({ battle, stage }: Play): Option[] {
  return stage.kind === "orders" || stage.kind === "forecast"
    ? optionsAt(battle, stage.unit, stage.to)
    : [];
}

/** The legal orders by name, in menu order. */
export const ordersOf = (play: Play): Order[] => {
  const found = new Set(optionsOf(play).map((o) => o.action.do));
  return (["attack", "seize", "wait"] as const).filter((order) => found.has(order));
};

function perform(play: Play, action: Action): Play {
  const { battle, rejected } = commit(play.battle, action);
  if (rejected) return play;
  const cursor = action.do === "end_phase" ? (firstReady(battle) ?? play.cursor) : action.to;
  return { battle, stage: MAP, cursor, frames: framesBetween(play.battle, battle) };
}

/** Click, tap, or confirm on a tile. */
export function press(play: Play, tile: Tile): Play {
  if (play.frames.length > 0) return nextFrame(play);
  const { battle, stage } = play;
  if (battle.result || !terrainAt(battle.pack, tile)) return play;
  const here = { ...play, cursor: tile };
  const unit = livingUnits(battle).find((u) => sameTile(u.tile, tile));
  const ready = unit !== undefined && canCommand(battle, unit.base.id);

  if (stage.kind === "orders" || stage.kind === "forecast") {
    const option = optionsOf(play).find((o) => o.target && sameTile(o.target.tile, tile));
    if (option) return { ...here, stage: { ...stage, kind: "forecast", target: option.target!.base.id } };
    if (sameTile(tile, stage.to)) return here;
  }
  if (stage.kind !== "map") {
    const mover = findUnit(battle, stage.unit)!;
    if (reachableTiles(battle, mover).some((r) => sameTile(r.tile, tile)))
      return { ...here, stage: { kind: "orders", unit: stage.unit, to: tile } };
    // Looking at an enemy keeps the move in hand.
    if (unit && !ready) return here;
  }
  return { ...here, stage: ready ? { kind: "move", unit: unit.base.id } : MAP };
}

/** One step back. From the orders it cancels the move, and the unit returns. */
export function back(play: Play): Play {
  if (play.frames.length > 0) return skip(play);
  const { battle, stage } = play;
  switch (stage.kind) {
    case "forecast":
      return { ...play, cursor: stage.to, stage: { kind: "orders", unit: stage.unit, to: stage.to } };
    case "orders":
      return {
        ...play,
        cursor: findUnit(battle, stage.unit)!.tile,
        stage: { kind: "move", unit: stage.unit },
      };
    case "move":
      return { ...play, cursor: findUnit(battle, stage.unit)!.tile, stage: MAP };
    case "map":
      return play;
  }
}

/** Chooses from the menu. Attack opens a forecast; the others act at once. */
export function choose(play: Play, order: Order): Play {
  if (play.stage.kind !== "orders") return play;
  const option = optionsOf(play).find((o) => o.action.do === order);
  if (!option) return play;
  if (!option.target) return perform(play, option.action);
  const { id } = option.target.base;
  return { ...play, cursor: option.target.tile, stage: { ...play.stage, kind: "forecast", target: id } };
}

/** The attack whose forecast is open. */
export function forecastOf(play: Play): Option | undefined {
  const { stage } = play;
  return stage.kind === "forecast"
    ? optionsOf(play).find((o) => o.target?.base.id === stage.target)
    : undefined;
}

export function confirmAttack(play: Play): Play {
  const option = forecastOf(play);
  return option ? perform(play, option.action) : play;
}

export function endTurn(play: Play): Play {
  return play.frames.length > 0 ? play : perform(play, { do: "end_phase" });
}

/** Moves the cursor, staying on the map. */
export function moveCursor(play: Play, [across, down]: Tile): Play {
  const cursor: Tile = [play.cursor[0] + across, play.cursor[1] + down];
  return terrainAt(play.battle.pack, cursor) ? { ...play, cursor } : play;
}

export const pointAt = (play: Play, tile: Tile): Play =>
  sameTile(play.cursor, tile) || !terrainAt(play.battle.pack, tile) ? play : { ...play, cursor: tile };

/** The next target while a forecast is open, or else the next unit that can act. */
export function cycle(play: Play, by: 1 | -1): Play {
  const { stage, battle } = play;
  if (play.frames.length > 0 || stage.kind === "orders") return play;
  const next = <T>(items: readonly T[], at: number): T | undefined =>
    items[(Math.max(at, by === 1 ? -1 : 0) + by + items.length) % items.length];
  if (stage.kind === "forecast") {
    const targets = optionsOf(play).flatMap((o) => o.target ?? []);
    const target = next(targets, targets.findIndex((t) => t.base.id === stage.target))!;
    return { ...play, cursor: target.tile, stage: { ...stage, target: target.base.id } };
  }
  const units = readyUnits(battle);
  const unit = next(units, units.findIndex((u) => sameTile(u.tile, play.cursor)));
  if (!unit) return play;
  return {
    ...play,
    cursor: unit.tile,
    stage: stage.kind === "move" ? { kind: "move", unit: unit.base.id } : stage,
  };
}

/** The current frame has had its time. */
export const advance = (play: Play): Play => ({ ...play, frames: play.frames.slice(1) });

/** A person's nudge. It jumps to the next frame that says something new. */
function nextFrame(play: Play): Play {
  const next = play.frames.findIndex((frame, i) => i > 0 && !frame.step);
  return { ...play, frames: next === -1 ? [] : play.frames.slice(next) };
}

export const skip = (play: Play): Play => ({ ...play, frames: [] });

/** What the board should show at this moment. */
export function viewOf(play: Play) {
  const { battle, stage, cursor, frames: [frame] } = play;
  const { pack } = battle;
  const mover = stage.kind === "map" ? undefined : findUnit(battle, stage.unit);
  const to = stage.kind === "orders" || stage.kind === "forecast" ? stage.to : null;
  const units = frame ? unitsShown(frame) : livingUnits(battle);
  const aimed = frame ? frame.target : (forecastOf(play)?.target?.tile ?? null);
  return {
    pack,
    units: units.map((u) => ({
      id: u.base.id,
      sprite: u.base.sprite,
      faction: u.base.faction,
      tile: to && u.base.id === mover?.base.id ? to : u.tile,
      hp: u.hp,
      maxHp: u.base.hp,
      acted: u.acted,
    })),
    objectives: Object.values(pack.objectives).flatMap((o) => o.victory.map((r) => r.tile)),
    selected: frame ? frame.acting : (to ?? mover?.tile ?? null),
    cursor: frame || to || battle.result ? null : cursor,
    aimed,
    reachable: !frame && mover ? reachableTiles(battle, mover).map((r) => r.tile) : [],
    targets: !frame && mover ? attackable(battle, mover.base.id, to).map((h) => h.tile) : [],
  };
}

export const isOwn = (pack: Pack, unit: BattleUnit): boolean => allianceOf(pack, unit) === ownAlliance(pack);
export const factionShown = ({ battle, frames: [frame] }: Play): string =>
  frame?.faction ?? currentFaction(battle).id;
