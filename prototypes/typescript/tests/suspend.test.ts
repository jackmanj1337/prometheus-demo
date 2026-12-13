import assert from "node:assert/strict";
import { test } from "node:test";
import { parseScripts } from "../src/play/scripts.ts";
import { ordersGiven, resume, suspend } from "../src/play/suspend.ts";
import { commit, startBattle, toBattleLog } from "../src/simulation/index.ts";
import { packWith, readShared, reference } from "./helpers.ts";

test("every script can stop after any order and continue to the same log", () => {
  for (const { id, seed, setup, actions } of parseScripts(readShared("action-scripts.json"))) {
    let battle = startBattle(reference, seed, setup);
    for (const action of actions) {
      battle = commit(battle, action).battle;
      const kept = resume(suspend(battle, setup));
      assert.deepEqual(kept?.play.battle, battle, id);
    }
    assert.deepEqual(toBattleLog(resume(suspend(battle, setup))!.play.battle), toBattleLog(battle), id);
  }
});

test("only the person's own orders are kept", () => {
  const battle = commit(startBattle(reference, 1), { do: "end_phase" }).battle;
  assert.deepEqual(ordersGiven(battle), [{ do: "end_phase" }]);
});

test("a damaged, newer or impossible kept battle is ignored", () => {
  const battle = commit(startBattle(reference, 1), { do: "wait", unit: "captain", to: [0, 5] }).battle;
  const text = suspend(battle);
  assert.ok(resume(text));
  const changed = (change: object) => JSON.stringify({ ...JSON.parse(text), ...change });
  const { script } = JSON.parse(text);
  for (const bad of [
    "",
    "null",
    text.slice(0, -5),
    changed({ format_version: 2 }),
    changed({ pack: {} }),
    changed({ pack: { ...reference, units: [] } }),
    changed({ pack: packWith({ lancer: { tile: [2, 3] } }) }), // On a wall.
    changed({ script: { ...script, actions: [...script.actions, ...script.actions] } }),
  ])
    assert.equal(resume(bad), null);
});
