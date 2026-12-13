import { inRange, planExchange, rollStrike } from "./combat.ts";
import { diceFor, endPhaseRecord, nextHistory, startHistory, unitRecord } from "./dice.ts";
import { chooseEnemyMove } from "./enemy.ts";
import { allianceOf, areHostile, reachableTiles, sameTile } from "./map.ts";
import type {
  Action,
  Battle,
  BattleEvent,
  BattleResult,
  BattleUnit,
  Faction,
  Pack,
  Rejection,
  Setup,
  Tile,
} from "./types.ts";

type UnitAction = Exclude<Action, { do: "end_phase" }>;

/** A private copy that one commit fills in. It is never visible half-finished. */
type Draft = { -readonly [K in keyof Omit<Battle, "log">]: Battle[K] } & { log: BattleEvent[] };

/** A living unit, or undefined. */
export const findUnit = (battle: Battle, id: string): BattleUnit | undefined =>
  battle.units.find((u) => u.base.id === id && u.hp > 0);

export const currentFaction = (battle: Battle): Faction =>
  battle.pack.factions[battle.factionIndex]!;

function updateUnit(draft: Draft, id: string, change: Partial<BattleUnit>): void {
  draft.units = draft.units.map((u) => (u.base.id === id ? { ...u, ...change } : u));
}

export function startBattle(pack: Pack, seed: number, setup: Setup = {}): Battle {
  if (!Number.isSafeInteger(seed)) throw new Error(`The seed must be a whole number: ${seed}`);
  if (!pack.factions.some((f) => f.controller === "person"))
    throw new Error("A battle needs at least one faction controlled by a person.");
  const removed = new Set(setup.remove ?? []);
  const changes = new Map(Object.entries(setup.units ?? {}));
  for (const id of [...removed, ...changes.keys()])
    if (!pack.units.some((u) => u.id === id)) throw new Error(`Setup names an unknown unit: ${id}`);

  const turn = setup.turn ?? 1;
  const draft: Draft = {
    pack,
    seed,
    turn,
    factionIndex: 0,
    units: pack.units
      .filter((base) => !removed.has(base.id))
      .map((base) => ({
        base,
        tile: changes.get(base.id)?.tile ?? base.tile,
        hp: changes.get(base.id)?.hp ?? base.hp,
        mov: changes.get(base.id)?.mov ?? base.mov,
        acted: false,
      })),
    seized: [],
    history: startHistory(seed),
    result: null,
    log: [{ event: "battle_start", seed, turn }],
  };
  startPhase(draft);
  runAiPhases(draft);
  return draft;
}

/** Whether Seize is open to a unit on a tile. Both rejection and menus use this. */
export function canSeizeAt(battle: Battle, unit: BattleUnit, tile: Tile): boolean {
  const alliance = allianceOf(battle.pack, unit);
  const rules = battle.pack.objectives[alliance]?.victory ?? [];
  return (
    unit.base.can_seize &&
    rules.some((r) => sameTile(r.tile, tile)) &&
    !battle.seized.some((s) => s.alliance === alliance && sameTile(s.tile, tile))
  );
}

/** Why an action would be refused, in the order the specification checks, or null. */
export function rejectionOf(battle: Battle, action: Action): Rejection | null {
  if (battle.result) return "battle_over";
  if (action.do === "end_phase") return null;
  const unit = findUnit(battle, action.unit);
  if (!unit || unit.base.faction !== currentFaction(battle).id) return "not_your_unit";
  if (unit.acted) return "already_acted";
  if (!reachableTiles(battle, unit).some((r) => sameTile(r.tile, action.to))) return "cannot_reach";
  if (action.do === "attack") {
    const target = action.target === null ? undefined : findUnit(battle, action.target);
    const legal =
      target &&
      areHostile(battle.pack, unit, target) &&
      inRange(battle.pack, unit, action.to, target.tile);
    if (!legal) return "invalid_target";
  }
  if (action.do === "seize" && !canSeizeAt(battle, unit, action.to)) return "cannot_seize";
  return null;
}

export interface Commit {
  readonly battle: Battle;
  readonly rejected: Rejection | null;
  /** What this commit added to the log, including any AI phases it led to. */
  readonly events: readonly BattleEvent[];
}

/** Commit a person's action. Ending a phase also plays every AI phase that follows. */
export function commit(battle: Battle, action: Action): Commit {
  const rejected = rejectionOf(battle, action);
  if (rejected) return { battle, rejected, events: [] };
  const draft: Draft = { ...battle, log: [...battle.log] };
  if (action.do === "end_phase") {
    endPhase(draft);
    runAiPhases(draft);
  } else {
    act(draft, action);
  }
  return { battle: draft, rejected: null, events: draft.log.slice(battle.log.length) };
}

/** Carry out an action already known to be legal. */
function act(draft: Draft, action: UnitAction): void {
  const { unit: id, to } = action;
  const unit = findUnit(draft, id)!;
  const target = action.do === "attack" ? action.target : null;
  const record = unitRecord(id, unit.tile, to, action.do, target);

  updateUnit(draft, id, { tile: to, acted: true });
  draft.log.push({ event: "action", unit: id, from: unit.tile, to, do: action.do, target });
  if (target !== null) fight(draft, id, target, record);
  if (action.do === "seize") {
    draft.seized = [...draft.seized, { alliance: allianceOf(draft.pack, unit), tile: to }];
    draft.log.push({ event: "seized", unit: id, tile: to });
  }
  draft.history = nextHistory(draft.history, record);
  if (action.do !== "wait") checkObjectives(draft);
}

function fight(draft: Draft, attackerId: string, defenderId: string, record: string): void {
  const dice = diceFor(draft.history, record);
  const attacker = findUnit(draft, attackerId)!;
  const defender = findUnit(draft, defenderId)!;
  const plan = planExchange(
    draft.pack,
    { unit: attacker, tile: attacker.tile },
    { unit: defender, tile: defender.tile },
  );
  for (const strike of plan) {
    const roll = rollStrike(strike, dice);
    const hpLeft = Math.max(0, findUnit(draft, strike.struck)!.hp - roll.damage);
    updateUnit(draft, strike.struck, { hp: hpLeft });
    draft.log.push({
      event: "strike",
      attacker: strike.striker,
      defender: strike.struck,
      hit_chance: strike.hitChance,
      hit_rolls: roll.hitRolls,
      hit: roll.hit,
      crit_chance: strike.critChance,
      crit_roll: roll.critRoll,
      crit: roll.crit,
      damage: roll.damage,
      hp_left: hpLeft,
    });
    if (hpLeft === 0) {
      draft.log.push({ event: "defeated", unit: strike.struck });
      return;
    }
  }
}

function startPhase(draft: Draft): void {
  draft.units = draft.units.map((u) => ({ ...u, acted: false }));
  draft.log.push({ event: "phase_start", turn: draft.turn, faction: currentFaction(draft).id });
}

function endPhase(draft: Draft): void {
  const faction = currentFaction(draft).id;
  draft.log.push({ event: "phase_end", turn: draft.turn, faction });
  draft.history = nextHistory(draft.history, endPhaseRecord(faction));
  draft.factionIndex = (draft.factionIndex + 1) % draft.pack.factions.length;
  if (draft.factionIndex === 0) draft.turn += 1;
  checkObjectives(draft);
  if (!draft.result) startPhase(draft);
}

function runAiPhases(draft: Draft): void {
  while (!draft.result && currentFaction(draft).controller === "ai") {
    const faction = currentFaction(draft).id;
    for (const { base } of draft.units.filter((u) => u.base.faction === faction)) {
      const unit = findUnit(draft, base.id);
      if (!unit) continue;
      const { to, victim } = chooseEnemyMove(draft, unit);
      act(
        draft,
        victim === null
          ? { do: "wait", unit: base.id, to }
          : { do: "attack", unit: base.id, to, target: victim },
      );
      if (draft.result) return;
    }
    endPhase(draft);
  }
}

function checkObjectives(draft: Draft): void {
  draft.result = resultOf(draft);
  if (draft.result) draft.log.push({ event: "battle_end", turn: draft.turn, ...draft.result });
}

/** Every alliance's defeat rules are checked before any alliance's victory rules. */
function resultOf(battle: Battle): BattleResult | null {
  const alliances = [...new Set(battle.pack.factions.map((f) => f.alliance))];
  for (const alliance of alliances) {
    for (const rule of battle.pack.objectives[alliance]?.defeat ?? []) {
      const met = rule.type === "protect" ? !findUnit(battle, rule.unit) : battle.turn > rule.turns;
      if (met) return { alliance, outcome: "defeat", reason: rule.type };
    }
  }
  for (const alliance of alliances) {
    const rules = battle.pack.objectives[alliance]?.victory ?? [];
    const taken = battle.seized.filter((s) => s.alliance === alliance);
    if (rules.length > 0 && rules.every((r) => taken.some((s) => sameTile(s.tile, r.tile))))
      return { alliance, outcome: "victory", reason: "seize" };
  }
  return null;
}
