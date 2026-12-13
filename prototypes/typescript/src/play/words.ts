import type { BattleEvent, BattleResult, Pack } from "../simulation/index.ts";

const WORDS: Readonly<Record<string, string>> = {
  hp: "HP",
  str: "Strength",
  mag: "Magic",
  def: "Defence",
  res: "Resistance",
  skl: "Skill",
  spd: "Speed",
  luk: "Luck",
  mov: "Movement",
  id: "Type",
  cost: "Move cost",
  defense: "Defence",
  ai: "AI",
};

/** Readable wording for a name used in a pack, such as "can_seize" or "enemy". */
export const wordFor = (name: string): string =>
  Object.hasOwn(WORDS, name)
    ? WORDS[name]!
    : (name.charAt(0).toUpperCase() + name.slice(1)).replaceAll("_", " ");

const nameIn = (pack: Pack, id: string): string => pack.units.find((u) => u.id === id)?.name ?? id;

/** One event as a sentence. */
export function describe(pack: Pack, event: BattleEvent): string {
  const name = (id: string) => nameIn(pack, id);
  switch (event.event) {
    case "battle_start":
      return `Battle starts with seed ${event.seed}`;
    case "phase_start":
      return `Turn ${event.turn}: ${wordFor(event.faction)} phase`;
    case "phase_end":
      return `${wordFor(event.faction)} phase ends`;
    case "action": {
      const act = event.do === "seize" ? "seizes" : "waits";
      const what = event.target === null ? act : `attacks ${name(event.target)}`;
      const move = event.from.join() === event.to.join() ? "" : `moves to ${event.to.join()} and `;
      return `${name(event.unit)} ${move}${what}`;
    }
    case "strike": {
      const pair = `${name(event.attacker)} ${event.hit ? "hits" : "misses"} ${name(event.defender)}`;
      if (!event.hit) return pair;
      const critical = event.crit ? ", a critical" : "";
      return `${pair} for ${event.damage}${critical}. ${event.hp_left} HP left`;
    }
    case "defeated":
      return `${name(event.unit)} falls`;
    case "seized":
      return `${name(event.unit)} seizes ${event.tile.join()}`;
    case "battle_end":
      return `${wordFor(event.alliance)}: ${event.outcome}`;
  }
}

/** What an alliance must do, and what loses the battle, as short sentences. */
export function goals(pack: Pack, alliance: string): string[] {
  const rules = pack.objectives[alliance];
  const able = pack.units
    .filter((u) => u.can_seize && pack.factions.some((f) => f.id === u.faction && f.alliance === alliance))
    .map((u) => u.name)
    .join(" or ");
  return [
    ...(rules?.victory ?? []).map(({ tile }) => `${able} must seize ${tile.join()}.`),
    ...(rules?.defeat ?? []).map((rule) =>
      rule.type === "protect"
        ? `${nameIn(pack, rule.unit)} must not fall.`
        : `Win by the end of turn ${rule.turns}.`,
    ),
  ];
}

/** The headline and reason when a battle ends, from one alliance's side. */
export function outcomeFor(pack: Pack, { alliance, outcome, reason }: BattleResult, own: string) {
  const protectedUnits = (pack.objectives[alliance]?.defeat ?? [])
    .flatMap((rule) => (rule.type === "protect" ? [nameIn(pack, rule.unit)] : []))
    .join(" or ");
  return {
    title: alliance === own ? wordFor(outcome) : `${wordFor(alliance)}: ${outcome}`,
    reason: {
      seize: "The objective was seized.",
      protect: `${protectedUnits} fell.`,
      turn_limit: "The turn limit passed.",
    }[reason],
  };
}
