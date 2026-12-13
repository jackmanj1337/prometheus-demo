/**
 * The pack format as data. Validation walks it to find faults, and the editor
 * builds its fields from it, so the two cannot disagree about what is allowed.
 */

export type ValueSpec =
  /** `min` limits what the editor offers. The format itself sets no limits. */
  | { readonly kind: "whole"; readonly min?: number }
  | { readonly kind: "whole_or_null"; readonly min?: number }
  | { readonly kind: "text" }
  | { readonly kind: "flag" }
  | { readonly kind: "choice"; readonly options: readonly string[] }
  | { readonly kind: "reference"; readonly to: "weapons" | "factions" }
  | { readonly kind: "pair"; readonly names: readonly [string, string]; readonly min?: number };

export type Spec =
  | ValueSpec
  | { readonly kind: "list"; readonly of: Spec }
  | { readonly kind: "record"; readonly of: Spec; readonly keys?: "alliances" }
  | ObjectSpec
  | { readonly kind: "rule"; readonly types: Readonly<Record<string, ObjectSpec>> };

export interface ObjectSpec<F extends Fields = Fields> {
  readonly kind: "object";
  readonly fields: F;
}
type Fields = Readonly<Record<string, Spec>>;

const object = <const F extends Fields>(fields: F): ObjectSpec<F> => ({ kind: "object", fields });
const whole = { kind: "whole" } as const;
const atLeast = <N extends number>(min: N) => ({ kind: "whole", min }) as const;
const text = { kind: "text" } as const;
const tile = { kind: "pair", names: ["Column", "Row"] } as const;

export const TERRAIN = object({
  id: text,
  cost: { kind: "whole_or_null", min: 1 },
  defense: whole,
  dodge: whole,
});

export const WEAPON = object({
  name: text,
  might: atLeast(0),
  hit: atLeast(0),
  crit: atLeast(0),
  weight: atLeast(0),
  range: { kind: "pair", names: ["Nearest", "Furthest"], min: 1 },
  attack: { kind: "choice", options: ["str", "mag"] },
  defense: { kind: "choice", options: ["def", "res"] },
});

export const INTERACTION = object({
  weapon: { kind: "reference", to: "weapons" },
  against: { kind: "reference", to: "weapons" },
  hit: whole,
  damage: whole,
});

export const UNIT = object({
  id: text,
  sprite: text,
  name: text,
  faction: { kind: "reference", to: "factions" },
  tile,
  hp: atLeast(1),
  str: atLeast(0),
  mag: atLeast(0),
  def: atLeast(0),
  res: atLeast(0),
  skl: atLeast(0),
  spd: atLeast(0),
  luk: atLeast(0),
  mov: atLeast(0),
  weapon: { kind: "reference", to: "weapons" },
  can_seize: { kind: "flag" },
});

export const SEIZE = object({ type: text, tile });
export const PROTECT = object({ type: text, unit: text });
export const TURN_LIMIT = object({ type: text, turns: atLeast(1) });

export const PACK = object({
  format_version: whole,
  id: text,
  name: text,
  pack_version: text,
  status: text,
  terrain: { kind: "record", of: TERRAIN },
  grid: { kind: "list", of: text },
  weapons: { kind: "record", of: WEAPON },
  interactions: { kind: "list", of: INTERACTION },
  factions: {
    kind: "list",
    of: object({
      id: text,
      alliance: text,
      controller: { kind: "choice", options: ["person", "ai"] },
    }),
  },
  units: { kind: "list", of: UNIT },
  objectives: {
    kind: "record",
    keys: "alliances",
    of: object({
      victory: { kind: "list", of: { kind: "rule", types: { seize: SEIZE } } },
      defeat: {
        kind: "list",
        of: { kind: "rule", types: { protect: PROTECT, turn_limit: TURN_LIMIT } },
      },
    }),
  },
});
