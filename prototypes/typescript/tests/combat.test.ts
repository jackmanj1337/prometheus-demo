import assert from "node:assert/strict";
import { test } from "node:test";
import { planExchange, rollStrike, type Odds } from "../src/simulation/combat.ts";
import { findUnit, type Pack, type Tile } from "../src/simulation/index.ts";
import { battleWith, packWith, reference } from "./helpers.ts";

/** "kind striker hit/damage/crit" for each planned strike. */
function forecast(
  attacker: string,
  from: Tile,
  defender: string,
  at: Tile,
  pack: Pack = reference,
): string[] {
  const battle = battleWith({}, 1, pack);
  return planExchange(
    pack,
    { unit: findUnit(battle, attacker)!, tile: from },
    { unit: findUnit(battle, defender)!, tile: at },
  ).map((s) => `${s.kind} ${s.striker} ${s.hitChance}/${s.damage}/${s.critChance}`);
}

const roll = (odds: Odds, ...values: number[]) => {
  const result = rollStrike(odds, () => values.shift()!);
  return { ...result, unused: values.length };
};

// The specification's worked checks. Where it leaves a value out, it is worked by hand here.
test("Captain attacks Lancer", () => {
  assert.deepEqual(forecast("captain", [0, 0], "lancer", [1, 0]), [
    "attack captain 86/7/2",
    "counter lancer 72/6/0",
  ]);
});

test("Captain attacks Keep Guard and follows up at a lead of exactly 5", () => {
  assert.deepEqual(forecast("captain", [0, 0], "keep_guard", [1, 0]), [
    "attack captain 93/4/3",
    "counter keep_guard 69/7/0",
    "follow_up captain 93/4/3",
  ]);
});

test("a defender in forest is harder to hit and hurt, but its own strike is unchanged", () => {
  assert.deepEqual(forecast("captain", [0, 1], "keep_guard", [1, 1]), [
    "attack captain 78/3/3",
    "counter keep_guard 69/7/0",
    "follow_up captain 78/3/3",
  ]);
});

test("an attacker in forest is protected from the counter", () => {
  assert.deepEqual(forecast("captain", [1, 1], "lancer", [0, 1]), [
    "attack captain 86/7/2",
    "counter lancer 57/5/0",
  ]);
});

test("Mage attacks Keep Guard at range 2 without a counter", () => {
  assert.deepEqual(forecast("mage", [0, 0], "keep_guard", [2, 0]), ["attack mage 97/9/3"]);
});

test("forest reduces magic damage too", () => {
  assert.deepEqual(forecast("mage", [1, 3], "keep_guard", [1, 1]), ["attack mage 82/8/3"]);
});

test("Lancer attacks Blade with the lance and sword relationship", () => {
  assert.deepEqual(forecast("lancer", [0, 0], "blade", [1, 0]), [
    "attack lancer 82/9/0",
    "counter blade 86/4/7",
  ]);
});

test("a bow cannot counter next to it", () => {
  assert.deepEqual(forecast("captain", [0, 0], "archer", [1, 0]), ["attack captain 86/8/2"]);
});

test("a lead of 4 earns no follow-up", () => {
  const pack = packWith({ captain: { spd: 6 } });
  assert.equal(forecast("captain", [0, 0], "keep_guard", [1, 0], pack).length, 2);
});

test("a faster defender earns the follow-up only if its weapon reaches", () => {
  const pack = packWith({ lancer: { spd: 12 } });
  assert.deepEqual(
    forecast("captain", [0, 0], "lancer", [1, 0], pack).map((s) => s.split(" ", 2).join(" ")),
    ["attack captain", "counter lancer", "follow_up lancer"],
  );
  assert.equal(forecast("mage", [0, 0], "lancer", [2, 0], pack).length, 1);
});

test("a weapon heavier than its user's strength slows it, even for magic", () => {
  // The Mage has 1 STR and a weight 2 tome, so Battle Speed is 5 and not 6.
  // Lancer against Mage: 2 x 5 + 1 + 80 - (2 x 5 + 4) = 77.
  assert.equal(forecast("lancer", [0, 0], "mage", [1, 0])[0], "attack lancer 77/9/0");
});

test("chances stay within 0 to 100 and damage never drops below 0", () => {
  const strong = packWith({ captain: { skl: 99 }, lancer: { def: 99, luk: 0 } });
  assert.equal(forecast("captain", [0, 0], "lancer", [1, 0], strong)[0], "attack captain 100/0/49");
  const lucky = packWith({ lancer: { luk: 200 } });
  assert.equal(forecast("captain", [0, 0], "lancer", [1, 0], lucky)[0], "attack captain 0/7/0");
});

test("hit chance 72: rolls 71 and 72 hit, 71 and 73 miss", () => {
  const odds = { hitChance: 72, critChance: 0, damage: 6 };
  assert.equal(roll(odds, 71, 72, 50).hit, true);
  const miss = roll(odds, 71, 73, 0);
  assert.deepEqual(miss, {
    hitRolls: [71, 73], hit: false, critRoll: null, crit: false, damage: 0,
    unused: 1, // no crit value is drawn after a miss
  });
});

test("a crit roll equal to the chance is not critical, and one below it triples", () => {
  const odds = { hitChance: 97, critChance: 3, damage: 9 };
  assert.equal(roll(odds, 0, 0, 3).damage, 9);
  assert.equal(roll(odds, 0, 0, 2).damage, 27);
});

test("a hit for 0 damage is still a hit", () => {
  const result = roll({ hitChance: 50, critChance: 50, damage: 0 }, 0, 0, 0);
  assert.deepEqual([result.hit, result.crit, result.damage], [true, true, 0]);
});
