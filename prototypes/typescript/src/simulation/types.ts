/** The shared pack format, exactly as milestone-0/reference-battle.json stores it. */

export type Tile = readonly [column: number, row: number];

export interface Terrain {
  readonly id: string;
  /** Movement cost to enter, or null when impassable. */
  readonly cost: number | null;
  readonly defense: number;
  readonly dodge: number;
}

export interface Weapon {
  readonly name: string;
  readonly might: number;
  readonly hit: number;
  readonly crit: number;
  readonly weight: number;
  readonly range: readonly [min: number, max: number];
  readonly attack: "str" | "mag";
  readonly defense: "def" | "res";
}

export interface Interaction {
  readonly weapon: string;
  readonly against: string;
  readonly hit: number;
  readonly damage: number;
}

export interface Faction {
  readonly id: string;
  readonly alliance: string;
  readonly controller: "person" | "ai";
}

export interface PackUnit {
  readonly id: string;
  readonly sprite: string;
  readonly name: string;
  readonly faction: string;
  readonly tile: Tile;
  readonly hp: number;
  readonly str: number;
  readonly mag: number;
  readonly def: number;
  readonly res: number;
  readonly skl: number;
  readonly spd: number;
  readonly luk: number;
  readonly mov: number;
  readonly weapon: string;
  readonly can_seize: boolean;
}

export interface SeizeRule {
  readonly type: "seize";
  readonly tile: Tile;
}

export type DefeatRule =
  | { readonly type: "protect"; readonly unit: string }
  | { readonly type: "turn_limit"; readonly turns: number };

export interface Objectives {
  readonly victory: readonly SeizeRule[];
  readonly defeat: readonly DefeatRule[];
}

export interface Pack {
  readonly format_version: 1;
  readonly id: string;
  readonly name: string;
  readonly pack_version: string;
  readonly status: string;
  readonly terrain: Readonly<Record<string, Terrain>>;
  readonly grid: readonly string[];
  readonly weapons: Readonly<Record<string, Weapon>>;
  readonly interactions: readonly Interaction[];
  readonly factions: readonly Faction[];
  readonly units: readonly PackUnit[];
  readonly objectives: Readonly<Record<string, Objectives>>;
}

/** Changes to the starting state. Only action scripts use this. */
export interface Setup {
  readonly turn?: number;
  readonly remove?: readonly string[];
  readonly units?: Readonly<
    Record<string, { readonly tile?: Tile; readonly hp?: number; readonly mov?: number }>
  >;
}

export type Action =
  | { readonly do: "end_phase" }
  | { readonly do: "wait" | "seize"; readonly unit: string; readonly to: Tile }
  | {
      readonly do: "attack";
      readonly unit: string;
      readonly to: Tile;
      readonly target: string | null;
    };

export type Rejection =
  | "battle_over"
  | "not_your_unit"
  | "already_acted"
  | "cannot_reach"
  | "invalid_target"
  | "cannot_seize";

export interface BattleResult {
  readonly alliance: string;
  readonly outcome: "victory" | "defeat";
  readonly reason: "seize" | "protect" | "turn_limit";
}

export interface StrikeEvent {
  readonly event: "strike";
  readonly attacker: string;
  readonly defender: string;
  readonly hit_chance: number;
  readonly hit_rolls: readonly [number, number];
  readonly hit: boolean;
  readonly crit_chance: number;
  readonly crit_roll: number | null;
  readonly crit: boolean;
  readonly damage: number;
  readonly hp_left: number;
}

export type BattleEvent =
  | { readonly event: "battle_start"; readonly seed: number; readonly turn: number }
  | {
      readonly event: "phase_start" | "phase_end";
      readonly turn: number;
      readonly faction: string;
    }
  | {
      readonly event: "action";
      readonly unit: string;
      readonly from: Tile;
      readonly to: Tile;
      readonly do: "attack" | "wait" | "seize";
      readonly target: string | null;
    }
  | StrikeEvent
  | { readonly event: "defeated"; readonly unit: string }
  | { readonly event: "seized"; readonly unit: string; readonly tile: Tile }
  | ({ readonly event: "battle_end"; readonly turn: number } & BattleResult);

/** A unit as it stands now. `base` is the pack's definition and never changes. */
export interface BattleUnit {
  readonly base: PackUnit;
  readonly tile: Tile;
  readonly hp: number;
  readonly mov: number;
  readonly acted: boolean;
}

/**
 * A battle at one moment. Plain data that is never modified: committing an
 * action returns a new one, so an interface can keep or compare old states.
 */
export interface Battle {
  readonly pack: Pack;
  readonly seed: number;
  readonly turn: number;
  /** Index into pack.factions of the faction whose phase it is. */
  readonly factionIndex: number;
  /** Pack order. A fallen unit stays here with 0 hp. */
  readonly units: readonly BattleUnit[];
  readonly seized: readonly { readonly alliance: string; readonly tile: Tile }[];
  readonly history: string;
  readonly result: BattleResult | null;
  readonly log: readonly BattleEvent[];
}
