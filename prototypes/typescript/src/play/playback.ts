import {
  findUnit,
  pathTo,
  sameTile,
  type Battle,
  type BattleEvent,
  type BattleUnit,
  type Pack,
  type Setup,
  type Tile,
} from "../simulation/index.ts";
import { describe, wordFor } from "./words.ts";

export type Tone = "damage" | "critical" | "miss" | "defeat" | "seize";

/** One moment to show while a commit's events play out. */
export interface Frame {
  readonly units: readonly BattleUnit[];
  readonly turn: number;
  readonly faction: string;
  readonly caption: string;
  /** Words over the whole map. */
  readonly banner: string | null;
  /** Words over one tile. */
  readonly effect: { readonly tile: Tile; readonly text: string; readonly tone: Tone } | null;
  readonly acting: Tile | null;
  readonly target: Tile | null;
  /** One step of a walk. Skipping a frame skips the rest of the walk. */
  readonly step: boolean;
  /** How long to stay, in milliseconds. */
  readonly time: number;
  /** How many events of the log have been shown by now. */
  readonly logged: number;
}

const TIME = { banner: 1000, acting: 450, step: 130, order: 650, strike: 1000, defeat: 900, seize: 800 };

/** The units as a battle set them up, before any AI faction listed first has acted. */
export function unitsAtStart(battle: Battle, setup: Setup = {}): readonly BattleUnit[] {
  return battle.units.map((u) => ({
    ...u,
    tile: setup.units?.[u.base.id]?.tile ?? u.base.tile,
    hp: setup.units?.[u.base.id]?.hp ?? u.base.hp,
    acted: false,
  }));
}

/**
 * Turns the events between two states of a battle into frames. It only reads
 * the log, so what a player sees is always what was recorded. A person's own
 * move is left out, because the board already showed it.
 */
export function framesBetween(before: Battle, after: Battle): Frame[] {
  const { pack } = before;
  const frames: Frame[] = [];
  let { units, turn } = before;
  let faction = pack.factions[before.factionIndex]!.id;
  let logged = before.log.length;
  let acting: string | null = null;

  const change = (id: string, values: Partial<BattleUnit>) => {
    units = units.map((u) => (u.base.id === id ? { ...u, ...values } : u));
  };
  const tileOf = (id: string | null) => units.find((u) => u.base.id === id)?.tile ?? null;
  const add = (time: number, caption: string, more: Partial<Frame> = {}) =>
    frames.push({
      units, turn, faction, caption, time, logged,
      banner: null, effect: null, target: null, step: false, acting: tileOf(acting),
      ...more,
    });

  for (const event of after.log.slice(before.log.length)) {
    logged += 1;
    const caption = describe(pack, event);
    switch (event.event) {
      case "phase_start":
        ({ turn, faction } = event);
        acting = null;
        units = units.map((u) => ({ ...u, acted: false }));
        add(TIME.banner, caption, { banner: `${wordFor(faction)} phase` });
        break;
      case "action": {
        acting = event.unit;
        if (isAi(pack, faction)) {
          const now = { ...before, units };
          const name = findUnit(now, event.unit)!.base.name;
          add(TIME.acting, `${name} acts`);
          for (const tile of pathTo(now, findUnit(now, event.unit)!, event.to)) {
            change(event.unit, { tile });
            add(TIME.step, `${name} moves`, { step: true });
          }
          change(event.unit, { tile: event.to });
          add(TIME.order, caption, { target: tileOf(event.target) });
        }
        change(event.unit, { tile: event.to, acted: true });
        break;
      }
      case "strike": {
        change(event.defender, { hp: event.hp_left });
        const tile = tileOf(event.defender)!;
        add(TIME.strike, caption, {
          acting: tileOf(event.attacker),
          target: tile,
          effect: { tile, ...strikeWords(event) },
        });
        break;
      }
      case "defeated":
        add(TIME.defeat, caption, {
          acting: null,
          effect: { tile: tileOf(event.unit)!, text: "Defeated", tone: "defeat" },
        });
        break;
      case "seized":
        add(TIME.seize, caption, { effect: { tile: event.tile, text: "Seized", tone: "seize" } });
        break;
      case "battle_start":
      case "phase_end":
      case "battle_end":
        break;
    }
  }
  return frames;
}

const isAi = (pack: Pack, faction: string): boolean =>
  pack.factions.find((f) => f.id === faction)?.controller === "ai";

function strikeWords(event: Extract<BattleEvent, { event: "strike" }>) {
  if (!event.hit) return { text: "Miss", tone: "miss" as const };
  if (event.crit) return { text: `Critical ${event.damage}`, tone: "critical" as const };
  return { text: String(event.damage), tone: "damage" as const };
}

/** Units to draw. One that has just fallen stays until its defeat has been shown. */
export const unitsShown = ({ units, effect }: Frame): BattleUnit[] =>
  units.filter(
    (u) => u.hp > 0 || (effect !== null && effect.tone !== "seize" && sameTile(u.tile, effect.tile)),
  );
