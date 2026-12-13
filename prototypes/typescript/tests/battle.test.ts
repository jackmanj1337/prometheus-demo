import assert from "node:assert/strict";
import { test } from "node:test";
import {
  commit,
  findUnit,
  reachableTiles,
  sameTile,
  type Action,
  type Battle,
  type Pack,
  type StrikeEvent,
  type Tile,
} from "../src/simulation/index.ts";
import { battleWith, packWith, reference } from "./helpers.ts";

const endPhase: Action = { do: "end_phase" };
const wait = (unit: string, to: Tile): Action => ({ do: "wait", unit, to });
const seize = (unit: string, to: Tile): Action => ({ do: "seize", unit, to });
const attack = (unit: string, to: Tile, target: string | null): Action => ({
  do: "attack", unit, to, target,
});
const reason = (battle: Battle, action: Action) => commit(battle, action).rejected;
const names = (events: readonly { event: string }[]) => events.map((e) => e.event);
const enemies = ["lancer", "archer", "keep_guard"];
const canReach = (battle: Battle, id: string, tile: Tile) =>
  reachableTiles(battle, findUnit(battle, id)!).find((r) => sameTile(r.tile, tile))?.cost;
/** First seed whose battle passes the test, so dice-dependent cases need no fixed answer. */
function seedWhere(test: (seed: number) => boolean): number {
  for (let seed = 0; seed < 5000; seed++) if (test(seed)) return seed;
  throw new Error("No seed found");
}

test("forest costs 2, walls block, and staying put costs 0", () => {
  const battle = battleWith({ units: { captain: { tile: [1, 3] } } });
  assert.equal(canReach(battle, "captain", [1, 3]), 0);
  assert.equal(canReach(battle, "captain", [1, 4]), 2);
  assert.equal(canReach(battle, "captain", [2, 3]), undefined);
});

test("units pass through allies but cannot stop on them, and enemies block", () => {
  // A corridor one tile high leaves no way round.
  const corridor = packWith({}, { grid: ["........"] });
  const units = { captain: { tile: [0, 0] as Tile }, blade: { tile: [1, 0] as Tile } };
  const setup = { remove: ["mage", "archer", "keep_guard"], units: { ...units, lancer: { tile: [3, 0] as Tile } } };
  const battle = battleWith(setup, 1, corridor);
  assert.equal(canReach(battle, "captain", [1, 0]), undefined);
  assert.equal(canReach(battle, "captain", [2, 0]), 2);
  assert.equal(canReach(battle, "captain", [3, 0]), undefined);
  assert.equal(canReach(battle, "captain", [4, 0]), undefined);
});

test("the Captain needs 11 movement to reach the objective", () => {
  const battle = battleWith({ remove: enemies, units: { captain: { mov: 11 } } });
  assert.equal(canReach(battle, "captain", [6, 1]), 11);
});

test("an illegal action changes nothing", () => {
  const battle = battleWith();
  const outcome = commit(battle, wait("captain", [7, 7]));
  assert.equal(outcome.battle, battle);
  assert.deepEqual(outcome.events, []);
});

test("committing leaves the earlier battle untouched", () => {
  const battle = battleWith();
  const before = structuredClone(battle);
  commit(battle, endPhase);
  assert.deepEqual(battle, before);
});

test("rejection reasons, in the order they are checked", () => {
  const battle = battleWith({ units: { captain: { tile: [3, 4] } } });
  assert.equal(reason(battle, wait("lancer", [4, 4])), "not_your_unit");
  assert.equal(reason(battle, wait("nobody", [4, 4])), "not_your_unit");
  assert.equal(reason(battle, attack("captain", [7, 0], "nobody")), "cannot_reach");
  assert.equal(reason(battle, wait("captain", [4, 4])), "cannot_reach");
  assert.equal(reason(battle, attack("captain", [3, 4], "archer")), "invalid_target");
  assert.equal(reason(battle, attack("captain", [3, 4], "blade")), "invalid_target");
  assert.equal(reason(battle, attack("captain", [3, 4], null)), "invalid_target");
  assert.equal(reason(battle, seize("captain", [3, 4])), "cannot_seize");
  const acted = commit(battle, wait("captain", [3, 4])).battle;
  assert.equal(reason(acted, wait("captain", [7, 0])), "already_acted");
});

test("seizing wins for an eligible unit, and nothing is accepted afterwards", () => {
  const setup = { remove: enemies, units: { captain: { tile: [5, 1] as Tile } } };
  const { battle, events } = commit(battleWith(setup), seize("captain", [6, 1]));
  assert.deepEqual(names(events), ["action", "seized", "battle_end"]);
  assert.deepEqual(battle.result, { alliance: "allies", outcome: "victory", reason: "seize" });
  assert.equal(reason(battle, endPhase), "battle_over");
  assert.equal(reason(battle, wait("nobody", [0, 0])), "battle_over");
});

test("standing on the objective does not win, and other units cannot seize it", () => {
  const setup = { remove: enemies, units: { captain: { tile: [5, 1] as Tile }, blade: { tile: [6, 0] as Tile } } };
  const battle = battleWith(setup);
  assert.equal(commit(battle, wait("captain", [6, 1])).battle.result, null);
  assert.equal(reason(battle, seize("blade", [6, 1])), "cannot_seize");
});

test("every seize rule must be met", () => {
  const { allies } = reference.objectives;
  const pack = packWith({}, {
    objectives: {
      allies: { ...allies!, victory: [...allies!.victory, { type: "seize", tile: [7, 1] }] },
    },
  });
  let battle = battleWith({ remove: enemies, units: { captain: { tile: [6, 1] } } }, 1, pack);
  battle = commit(battle, seize("captain", [6, 1])).battle;
  assert.equal(battle.result, null);
  battle = commit(battle, endPhase).battle;
  assert.equal(reason(battle, seize("captain", [6, 1])), "cannot_seize");
  assert.equal(commit(battle, seize("captain", [7, 1])).battle.result?.outcome, "victory");
});

test("the turn limit ends on the turn after the last, with no phase start", () => {
  const start = battleWith({ turn: 7, remove: enemies });
  const turn8 = commit(start, endPhase);
  assert.equal(turn8.battle.result, null);
  assert.equal(turn8.battle.turn, 8);
  assert.deepEqual(commit(turn8.battle, endPhase).events, [
    { event: "phase_end", turn: 8, faction: "player" },
    { event: "phase_start", turn: 8, faction: "enemy" },
    { event: "phase_end", turn: 8, faction: "enemy" },
    { event: "battle_end", turn: 9, alliance: "allies", outcome: "defeat", reason: "turn_limit" },
  ]);
});

test("an exchange stops at a death, and losing the Captain ends the battle at once", () => {
  const setup = { units: { captain: { tile: [3, 4] as Tile, hp: 1 } } };
  const seed = seedWhere((s) => battleOutcome(s).result !== null);
  function battleOutcome(s: number) {
    return commit(battleWith(setup, s), attack("captain", [3, 4], "lancer")).battle;
  }
  assert.deepEqual(names(battleOutcome(seed).log.slice(-3)), ["strike", "defeated", "battle_end"]);
  assert.equal(battleOutcome(seed).result?.reason, "protect");
});

test("a fatal first strike prevents the counter, and killing every enemy does not win", () => {
  const setup = { remove: ["archer", "keep_guard"], units: { captain: { tile: [3, 4] as Tile }, lancer: { hp: 1 } } };
  const run = (s: number) => commit(battleWith(setup, s), attack("captain", [3, 4], "lancer"));
  const { battle, events } = run(seedWhere((s) => (run(s).events[1] as StrikeEvent).hit));
  assert.deepEqual(names(events), ["action", "strike", "defeated"]);
  assert.equal(battle.result, null);
  assert.equal(commit(battle, endPhase).battle.result, null);
});

test("damage is logged in full while health stops at 0", () => {
  const setup = { remove: ["archer", "keep_guard"], units: { captain: { tile: [3, 4] as Tile }, lancer: { hp: 1 } } };
  const run = (s: number) =>
    commit(battleWith(setup, s), attack("captain", [3, 4], "lancer")).events[1] as StrikeEvent;
  const strike = run(seedWhere((s) => run(s).hit && !run(s).crit));
  assert.deepEqual([strike.damage, strike.hp_left], [7, 0]);
});

test("units are ready again when the next phase starts", () => {
  let battle = commit(battleWith({ remove: enemies }), wait("captain", [0, 5])).battle;
  battle = commit(battle, endPhase).battle;
  assert.equal(reason(battle, wait("captain", [0, 4])), null);
});

// Enemy decisions. Only the first enemy action after ending the phase is examined.
function enemyMoves(pack: Pack, setup: Parameters<typeof battleWith>[0]): string[] {
  const events = commit(battleWith(setup, 1, pack), endPhase).events;
  return events.flatMap((e) =>
    e.event === "action" ? [`${e.unit} ${e.to.join()} ${e.do} ${e.target ?? "-"}`] : [],
  );
}

test("on turn 1 the Lancer moves to 1,5 and attacks Blade, and each enemy acts once", () => {
  const moves = enemyMoves(reference, {});
  assert.equal(moves[0], "lancer 1,5 attack blade");
  assert.deepEqual(moves.map((m) => m.split(" ")[0]), enemies);
});

test("the target is the cheapest to reach, not the closest on the grid", () => {
  // Captain: 2 tiles away through two forests, cost 4. Blade: 3 plain tiles, cost 3.
  const pack = packWith({}, { grid: [".FF......."] });
  const setup = {
    remove: ["mage", "archer", "keep_guard"],
    units: {
      captain: { tile: [1, 0] as Tile },
      lancer: { tile: [3, 0] as Tile, mov: 1 },
      blade: { tile: [6, 0] as Tile },
    },
  };
  assert.deepEqual(enemyMoves(pack, setup), ["lancer 4,0 wait -"]);
});

test("a walled-off hostile is ignored unless every hostile is walled off", () => {
  const pack = packWith({}, { grid: ["..#......."] });
  const units = { captain: { tile: [1, 0] as Tile }, lancer: { tile: [3, 0] as Tile, mov: 1 }, blade: { tile: [9, 0] as Tile } };
  const remove = ["mage", "archer", "keep_guard"];
  assert.deepEqual(enemyMoves(pack, { remove, units }), ["lancer 4,0 wait -"]);
  assert.deepEqual(enemyMoves(pack, { remove: [...remove, "blade"], units: { captain: units.captain, lancer: units.lancer } }),
    ["lancer 3,0 wait -"]);
});

test("destination ties go to the lowest row, then the lowest column", () => {
  const pack = packWith({}, { grid: Array(5).fill(".....") });
  const setup = (lancer: Tile) => ({
    remove: ["blade", "mage", "archer", "keep_guard"],
    units: { captain: { tile: [2, 2] as Tile }, lancer: { tile: lancer } },
  });
  assert.deepEqual(enemyMoves(pack, setup([3, 3])), ["lancer 2,1 attack captain"]);
  const shortStep = setup([4, 4]);
  assert.deepEqual(
    enemyMoves(pack, { ...shortStep, units: { ...shortStep.units, lancer: { tile: [4, 4], mov: 1 } } }),
    ["lancer 4,3 wait -"],
  );
});

test("a target tie goes to the unit listed first", () => {
  const pack = packWith({}, { grid: ["........."] });
  const setup = {
    remove: ["mage", "archer", "keep_guard"],
    units: { captain: { tile: [8, 0] as Tile }, blade: { tile: [0, 0] as Tile }, lancer: { tile: [4, 0] as Tile, mov: 1 } },
  };
  assert.deepEqual(enemyMoves(pack, setup), ["lancer 5,0 wait -"]);
});

test("the attack goes to the nearest hostile in range, even if it is not the target", () => {
  // The bow is given range 1 to 2. The Captain, 2 plain tiles away, is the target at cost 2.
  // Blade is next to the Archer, but entering its forest costs 3 here.
  const pack = packWith({}, {
    grid: [".....F..."],
    terrain: { ...reference.terrain, F: { id: "forest", cost: 3, defense: 1, dodge: 15 } },
    weapons: { ...reference.weapons, bow: { ...reference.weapons["bow"]!, range: [1, 2] } },
  });
  const setup = {
    remove: ["mage", "lancer", "keep_guard"],
    units: {
      captain: { tile: [2, 0] as Tile },
      blade: { tile: [5, 0] as Tile },
      archer: { tile: [4, 0] as Tile, mov: 0 },
    },
  };
  assert.deepEqual(enemyMoves(pack, setup), ["archer 4,0 attack blade"]);
});

test("a tile that allows an attack beats a closer one that does not", () => {
  const pack = packWith({}, { grid: ["........"] });
  const setup = {
    remove: ["blade", "mage", "lancer", "keep_guard"],
    units: { captain: { tile: [0, 0] as Tile }, archer: { tile: [4, 0] as Tile } },
  };
  assert.deepEqual(enemyMoves(pack, setup), ["archer 2,0 attack captain"]);
});

test("an enemy with nobody left to fight waits where it is", () => {
  const pack = packWith({}, { objectives: {} });
  assert.deepEqual(enemyMoves(pack, { remove: ["captain", "blade", "mage", "archer", "keep_guard"] }),
    ["lancer 4,4 wait -"]);
});

test("setup mistakes and battles nobody can play are refused", () => {
  assert.throws(() => battleWith({ remove: ["nobody"] }), /unknown unit/);
  assert.throws(() => battleWith({}, 1.5), /whole number/);
  const aiOnly = packWith({}, { factions: reference.factions.map((f) => ({ ...f, controller: "ai" as const })) });
  assert.throws(() => battleWith({}, 1, aiOnly), /controlled by a person/);
});
