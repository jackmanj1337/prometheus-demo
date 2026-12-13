/** Keeps a battle so that it can continue after the app closes. */
import { playProblems, readPack } from "../pack/index.ts";
import { commit, startBattle, type Action, type Battle, type Pack, type Setup } from "../simulation/index.ts";
import { resumePlay, type Play } from "./play.ts";
import { parseScripts } from "./scripts.ts";

/**
 * Only how the battle started and what the person ordered. The same start,
 * orders and seed always give the same battle, so nothing else needs keeping.
 */
export interface Suspended {
  readonly pack: Pack;
  readonly seed: number;
  readonly setup?: Setup | undefined;
  readonly play: Play;
}

const VERSION = 1;

/** The orders a person gave, read back from the event log. */
export function ordersGiven({ pack, log }: Battle): Action[] {
  const own = new Set(pack.factions.filter((f) => f.controller === "person").map((f) => f.id));
  const factionOf = new Map(pack.units.map((u) => [u.id, u.faction]));
  return log.flatMap((event): Action[] => {
    if (event.event === "phase_end" && own.has(event.faction)) return [{ do: "end_phase" }];
    if (event.event !== "action" || !own.has(factionOf.get(event.unit)!)) return [];
    const { unit, to, target } = event;
    return [event.do === "attack" ? { do: "attack", unit, to, target } : { do: event.do, unit, to }];
  });
}

export const suspend = (battle: Battle, setup?: Setup): string =>
  JSON.stringify({
    format_version: VERSION,
    pack: battle.pack,
    script: { id: "suspended", seed: battle.seed, setup, actions: ordersGiven(battle) },
  });

/** Plays the orders again. Null if the text is damaged or this version cannot follow it. */
export function resume(text: string): Suspended | null {
  try {
    const { format_version, pack: kept, script: orders } = JSON.parse(text);
    const read = readPack(JSON.stringify(kept));
    const [script] = parseScripts([orders]);
    if (format_version !== VERSION || !read.opens || !script || playProblems(read.pack).length > 0)
      return null;
    const { pack } = read;
    const { seed, setup, actions } = script;
    let battle = startBattle(pack, seed, setup);
    for (const action of actions) {
      const next = commit(battle, action);
      if (next.rejected) return null;
      battle = next.battle;
    }
    return { pack, seed, setup, play: resumePlay(battle) };
  } catch {
    return null;
  }
}
