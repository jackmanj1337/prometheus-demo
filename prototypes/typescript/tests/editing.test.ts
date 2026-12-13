import assert from "node:assert/strict";
import { test } from "node:test";
import {
  addDefeatRule,
  alliancesWithObjectives,
  applyEdit,
  hasChanges,
  markSaved,
  moveUnit,
  paintTerrain,
  placeObjective,
  placeUnit,
  redo,
  removeRule,
  removeUnit,
  setValue,
  startEditing,
  undo,
} from "../src/editing/index.ts";
import { playProblems, readPack, writePack } from "../src/pack/index.ts";
import { attackable, canCommand, optionsAt } from "../src/play/options.ts";
import { commit, runScript, startBattle, type Pack, type Script } from "../src/simulation/index.ts";
import { battleWith, readShared, reference } from "./helpers.ts";

const edits: [string, (pack: Pack) => Pack, (pack: Pack) => unknown, unknown][] = [
  ["paint terrain", (p) => paintTerrain(p, [[0, 0], [1, 0]], "#"), (p) => p.grid[0], "##......"],
  ["place a unit", (p) => placeUnit(p, [3, 3], "lancer").pack, (p) => p.units[6]?.id, "lancer_2"],
  ["move a unit", (p) => moveUnit(p, "mage", [5, 5]), (p) => p.units[2]!.tile, [5, 5]],
  ["edit a property", (p) => setValue(p, ["units", 0, "hp"], 25), (p) => p.units[0]!.hp, 25],
  ["move the objective", (p) => placeObjective(p, "allies", 0, [7, 7]), (p) => p.objectives["allies"]!.victory, [{ type: "seize", tile: [7, 7] }]],
  ["remove a unit", (p) => removeUnit(p, "archer"), (p) => p.units.length, 5],
  ["add a defeat rule", (p) => addDefeatRule(p, "allies", { type: "turn_limit", turns: 3 }), (p) => p.objectives["allies"]!.defeat.length, 3],
  ["remove a rule", (p) => removeRule(p, "allies", "defeat", 0), (p) => p.objectives["allies"]!.defeat.length, 1],
];

test("each edit can be undone and redone", () => {
  for (const [name, edit, look, value] of edits) {
    const start = startEditing(reference);
    const edited = applyEdit(start, name, edit(reference));
    assert.deepEqual(look(edited.pack), value, name);
    assert.deepEqual(undo(edited).pack, reference, name);
    assert.deepEqual(redo(undo(edited)).pack, edited.pack, name);
  }
});

test("a run of edits undoes in reverse order, and a new edit clears redo", () => {
  let copy = startEditing(reference);
  const seen = [copy.pack];
  for (const [name, edit] of edits) {
    copy = applyEdit(copy, name, edit(copy.pack));
    seen.push(copy.pack);
  }
  for (const pack of seen.slice(0, -1).reverse()) {
    copy = undo(copy);
    assert.deepEqual(copy.pack, pack);
  }
  assert.equal(undo(copy), copy);
  for (const pack of seen.slice(1)) {
    copy = redo(copy);
    assert.deepEqual(copy.pack, pack);
  }
  assert.equal(redo(copy), copy);
  copy = applyEdit(undo(copy), "other", moveUnit(copy.pack, "mage", [7, 7]));
  assert.equal(copy.redo.length, 0);
});

test("an edit that changes nothing adds no step", () => {
  const copy = startEditing(reference);
  for (const pack of [
    paintTerrain(reference, [[0, 0], [99, 0], [0, -1]], "."),
    moveUnit(reference, "mage", [0, 7]),
    setValue(reference, ["units", 0, "hp"], 20),
    placeObjective(reference, "allies", 0, [6, 1]),
  ])
    assert.equal(applyEdit(copy, "nothing", pack), copy);
});

test("an edit that could not be reopened is refused", () => {
  const copy = startEditing(reference);
  assert.throws(() => applyEdit(copy, "bad", setValue(reference, ["units", 0, "hp"], 1.5)), /wrong_type/);
  assert.throws(() => applyEdit(copy, "bad", setValue(reference, ["units", 0, "weapon"], "axe")), /unknown_reference/);
});

test("a saved copy has no changes until the next edit, and undo returns to it", () => {
  let copy = applyEdit(startEditing(reference), "move", moveUnit(reference, "mage", [5, 5]));
  assert.equal(hasChanges(copy), true);
  copy = markSaved(copy, copy.pack);
  assert.equal(hasChanges(copy), false);
  assert.equal(hasChanges(undo(copy)), true);
  assert.equal(hasChanges(redo(undo(copy))), false);
});

test("placed units get unused IDs, and a pack with no units can still gain one", () => {
  const first = placeUnit(reference, [3, 0], "blade");
  const second = placeUnit(first.pack, [4, 0], first.id);
  assert.deepEqual([first.id, second.id], ["blade_2", "blade_3"]);
  const alone = placeUnit({ ...reference, units: [] }, [0, 0], null);
  assert.equal(readPack(writePack(alone.pack)).opens, true);
});

test("a missing objective can be added, with or without an entry", () => {
  for (const objectives of [{}, { allies: { victory: [], defeat: [] } }]) {
    const pack = { ...reference, objectives };
    assert.deepEqual(alliancesWithObjectives(pack).map(([name]) => name), ["allies"]);
    assert.equal(playProblems(pack).length, 1);
    assert.deepEqual(playProblems(placeObjective(pack, "allies", 0, [6, 1])), []);
  }
});

test("moving one of two objectives leaves the other alone", () => {
  const two = placeObjective(reference, "allies", 1, [7, 7]);
  const tiles = placeObjective(two, "allies", 0, [0, 0]).objectives["allies"]!.victory.map((r) => r.tile);
  assert.deepEqual(tiles, [[0, 0], [7, 7]]);
});

test("E2: a battle leaves the edited pack as it was", () => {
  const copy = applyEdit(startEditing(reference), "paint", paintTerrain(reference, [[2, 5]], "F"));
  const before = writePack(copy.pack);
  let battle = startBattle(copy.pack, 7);
  for (let i = 0; i < 4; i += 1) battle = commit(battle, { do: "end_phase" }).battle;
  assert.ok(battle.log.some((e) => e.event === "strike"));
  assert.equal(writePack(copy.pack), before);
});

test("the menu offers seize only to a unit that can, and every option is legal", () => {
  const setup = { remove: ["keep_guard"], units: { blade: { tile: [5, 1] as const }, captain: { tile: [5, 0] as const } } };
  const battle = battleWith(setup);
  const kinds = (id: string) => optionsAt(battle, id, [6, 1]).map((o) => o.action.do);
  assert.deepEqual(kinds("captain"), ["seize", "wait"]);
  assert.deepEqual(kinds("blade"), ["wait"]);
  assert.deepEqual(optionsAt(battle, "blade", [0, 0]), []);
  assert.deepEqual(optionsAt(battle, "lancer", [4, 4]), []);
  for (const option of optionsAt(battle, "captain", [6, 1]))
    assert.equal(commit(battle, option.action).rejected, null);
});

test("every accepted action in the shared scripts is one the menu offers", () => {
  let checked = 0;
  for (const script of readShared("action-scripts.json") as Script[]) {
    const { rejected } = runScript(reference, script);
    let battle = startBattle(reference, script.seed, script.setup);
    for (const [i, action] of script.actions.entries()) {
      if (action.do !== "end_phase") {
        const offered = optionsAt(battle, action.unit, action.to).some(
          (o) => JSON.stringify(Object.entries(o.action).sort()) === JSON.stringify(Object.entries(action).sort()),
        );
        assert.equal(offered, !rejected.some((r) => r.action === i), `${script.id} action ${i}`);
        checked += 1;
      }
      battle = commit(battle, action).battle;
    }
  }
  assert.ok(checked > 20);
});

test("attackable targets depend on the chosen tile", () => {
  const battle = battleWith({ units: { captain: { tile: [3, 5] } } });
  const ids = (from: readonly [number, number] | null) => attackable(battle, "captain", from).map((u) => u.base.id);
  assert.deepEqual(ids([3, 5]), []);
  assert.ok(ids(null).includes("lancer"));
  assert.deepEqual(ids([3, 4]), ["lancer"]);
  assert.equal(canCommand(battle, "captain"), true);
  assert.equal(canCommand(battle, "lancer"), false);
  const waited = commit(battle, { do: "wait", unit: "captain", to: [3, 5] }).battle;
  assert.equal(canCommand(waited, "captain"), false);
  assert.equal(canCommand(waited, "blade"), true);
});
