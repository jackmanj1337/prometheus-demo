import assert from "node:assert/strict";
import { test } from "node:test";
import { diceFor, endPhaseRecord, nextHistory, startHistory, unitRecord } from "../src/simulation/dice.ts";
import { readShared } from "./helpers.ts";

const vectors = readShared("dice-vectors.json") as {
  seed: number;
  history_start: string;
  record: string;
  draws: number[];
  history_after: string;
};

test("the shared dice vectors", () => {
  const history = startHistory(vectors.seed);
  assert.equal(history, vectors.history_start);
  const dice = diceFor(history, vectors.record);
  assert.deepEqual(vectors.draws.map(() => dice()), vectors.draws);
  assert.equal(nextHistory(history, vectors.record), vectors.history_after);
});

test("records name the decision, with - for no target", () => {
  assert.equal(unitRecord("captain", [0, 6], [0, 6], "wait", null), vectors.record);
  assert.equal(
    unitRecord("lancer", [4, 4], [1, 5], "attack", "blade"),
    "lancer|4,4|1,5|attack|blade",
  );
  assert.equal(endPhaseRecord("enemy"), "end_phase|enemy");
});
