import assert from "node:assert/strict";
import { test } from "node:test";
import { PadReader, type Pad } from "../src/play/controller.ts";
import {
  advance,
  back,
  choose,
  confirmAttack,
  cycle,
  endTurn,
  forecastOf,
  moveCursor,
  optionsOf,
  ordersOf,
  press,
  readyUnits,
  skip,
  startPlay,
  viewOf,
  type Play,
} from "../src/play/play.ts";
import { parseScripts } from "../src/play/scripts.ts";
import { goals, outcomeFor } from "../src/play/words.ts";
import {
  findUnit,
  livingUnits,
  rejectionOf,
  runScript,
  toBattleLog,
  type Action,
  type Tile,
} from "../src/simulation/index.ts";
import { packWith, readShared, reference } from "./helpers.ts";

const scripts = parseScripts(readShared("action-scripts.json"));
const script = (id: string) => scripts.find((s) => s.id === id)!;
const startFrom = (id: string) =>
  skip(startPlay(reference, script(id).seed, script(id).setup));
const tileOf = (play: Play, id: string) => findUnit(play.battle, id)!.tile;

/** Moves a unit and opens its menu. */
const moveTo = (play: Play, id: string, to: Tile) => press(press(play, tileOf(play, id)), to);

/** Plays an action as a person would, looking at a forecast and cancelling the move first. */
function perform(play: Play, action: Action): Play {
  if (action.do === "end_phase") return skip(endTurn(play));
  const menu = moveTo(play, action.unit, action.to);
  if (action.do !== "attack") return skip(choose(menu, action.do));
  const cancelled = back(back(choose(menu, "attack")));
  assert.equal(cancelled.stage.kind, "move");
  assert.equal(cancelled.battle, play.battle);
  let open = choose(press(cancelled, action.to), "attack");
  for (let i = 0; i < 6 && forecastOf(open)?.target?.base.id !== action.target; i += 1)
    open = cycle(open, 1);
  return skip(confirmAttack(open));
}

test("every script played through the menus gives the runner's log", () => {
  for (const { id, seed, setup, actions } of scripts) {
    const expected = runScript(reference, { id, seed, actions, ...(setup && { setup }) });
    const refused = new Set(expected.rejected.map((r) => r.action));
    let play = startFrom(id);
    for (const [i, action] of actions.entries()) {
      // A person cannot give a refused order, because it is never offered.
      if (!refused.has(i)) play = perform(play, action);
      else if (action.do !== "end_phase") {
        const menu = moveTo(play, action.unit, action.to);
        const offered = optionsOf(menu).some((o) => JSON.stringify(o.action) === JSON.stringify(action));
        assert.equal(offered, false, `${id} ${i}`);
        play = { ...play, stage: { kind: "map" } };
      }
    }
    assert.deepEqual(toBattleLog(play.battle), { ...expected, rejected: [] }, id);
  }
});

test("menus offer every legal order and nothing else", () => {
  let play = skip(startPlay(reference, 5));
  let checked = 0;
  for (let round = 0; round < 12 && !play.battle.result; round += 1) {
    for (const unit of readyUnits(play.battle)) {
      for (let row = 0; row < 8; row += 1)
        for (let column = 0; column < 8; column += 1) {
          const to: Tile = [column, row];
          const menu: Play = { ...play, stage: { kind: "orders", unit: unit.base.id, to } };
          const all: Action[] = [
            ...livingUnits(play.battle).map(
              (u): Action => ({ do: "attack", unit: unit.base.id, to, target: u.base.id }),
            ),
            { do: "seize", unit: unit.base.id, to },
            { do: "wait", unit: unit.base.id, to },
          ];
          const legal = all.filter((action) => rejectionOf(play.battle, action) === null);
          assert.deepEqual(optionsOf(menu).map((o) => o.action), legal);
          checked += legal.length;
        }
    }
    // Push towards the enemy so that attacks and the objective come into play.
    const [unit] = readyUnits(play.battle);
    if (!unit) {
      play = skip(endTurn(play));
      continue;
    }
    const selected = press(play, unit.tile);
    const tiles = viewOf(selected).reachable;
    const goal = [...tiles].sort((a, b) => b[0] - b[1] - (a[0] - a[1]))[0]!;
    const menu = press(selected, goal);
    play = ordersOf(menu).includes("attack")
      ? skip(confirmAttack(choose(menu, "attack")))
      : skip(choose(menu, "wait"));
  }
  assert.ok(checked > 200, String(checked));
});

test("A2: Seize is offered to the Captain on the objective, and never to Blade", () => {
  assert.deepEqual(ordersOf(moveTo(startFrom("A1_seize_wins"), "captain", [6, 1])), ["seize", "wait"]);
  assert.deepEqual(ordersOf(moveTo(startFrom("A1_seize_wins"), "captain", [5, 1])), ["wait"]);
  assert.deepEqual(ordersOf(moveTo(startFrom("A2_ineligible_rejected"), "blade", [6, 1])), ["wait"]);
});

test("going back costs nothing, from the forecast to the map", () => {
  const start = startFrom("C2_critical");
  const menu = moveTo(start, "mage", [6, 4]);
  assert.deepEqual(viewOf(menu).units.find((u) => u.id === "mage")!.tile, [6, 4]);
  const stages = [choose(press(menu, [6, 3]), "attack")];
  for (let i = 0; i < 4; i += 1) stages.push(back(stages.at(-1)!));
  assert.deepEqual(stages.map((s) => s.stage.kind), ["forecast", "orders", "move", "map", "map"]);
  assert.deepEqual(viewOf(stages[2]!).units.find((u) => u.id === "mage")!.tile, [6, 3]);
  assert.ok(stages.every((s) => s.battle === start.battle));
});

test("pressing a target opens its forecast, and the next one can be chosen", () => {
  const pack = packWith({ archer: { tile: [4, 3] }, captain: { tile: [3, 4] } });
  const menu = moveTo(skip(startPlay(pack, 1)), "captain", [3, 4]);
  const play = press(menu, [4, 4]);
  assert.equal(forecastOf(play)!.target!.base.id, "lancer");
  assert.equal(cycle(play, 1).stage.kind, "forecast");
  const mage = packWith({ archer: { tile: [4, 3] }, mage: { tile: [3, 4] } });
  const open = press(moveTo(skip(startPlay(mage, 1)), "mage", [3, 4]), [4, 4]);
  const names = [open, cycle(open, 1), cycle(open, -1), cycle(cycle(open, 1), 1)];
  assert.deepEqual(names.map((p) => forecastOf(p)!.target!.base.id), ["lancer", "archer", "archer", "lancer"]);
});

test("looking at an enemy keeps the move in hand, and empty ground lets go", () => {
  const moving = press(startFrom("A6_enemy_approach"), [0, 6]);
  const looking = press(moving, [4, 4]);
  assert.deepEqual([looking.stage, looking.cursor], [moving.stage, [4, 4]]);
  assert.equal(press(moving, [7, 7]).stage.kind, "map");
  assert.equal(press(moving, [99, 0]), moving);
  assert.deepEqual(press(moving, [1, 6]).stage, { kind: "move", unit: "blade" });
});

test("the cursor stays on the map and steps through units that can act", () => {
  let play = startFrom("A6_enemy_approach");
  assert.deepEqual(play.cursor, [0, 6]);
  assert.equal(moveCursor(play, [-1, 0]), play);
  assert.deepEqual([cycle(play, 1).cursor, cycle(play, -1).cursor], [[1, 6], [0, 7]]);
  const away = { ...play, cursor: [7, 7] as const };
  assert.deepEqual([cycle(away, 1).cursor, cycle(away, -1).cursor], [[0, 6], [0, 7]]);
  play = perform(play, { do: "wait", unit: "blade", to: [1, 6] });
  assert.deepEqual(cycle({ ...play, cursor: [0, 6] }, 1).cursor, [0, 7]);
});

test("A6: the enemy phase is shown step by step, from the log", () => {
  const before = startFrom("A6_enemy_approach");
  const play = endTurn(before);
  const says = play.frames.map((f) => f.banner ?? f.effect?.text ?? f.caption);
  assert.equal(says[0], "Enemy phase");
  assert.equal(says.at(-1), "Player phase");
  assert.ok(says.includes("Lancer moves to 1,5 and attacks Blade"));
  // It walks one tile at a time from where it stood.
  const walk = play.frames.filter((f) => f.step && f.caption === "Lancer moves");
  const steps = [[4, 4], ...walk.map((f) => f.acting!)];
  assert.deepEqual(steps.at(-1), [1, 5]);
  for (const [i, [c, r]] of steps.slice(1).entries())
    assert.equal(Math.abs(c! - steps[i]![0]!) + Math.abs(r! - steps[i]![1]!), 1);
  assert.equal(play.frames.filter((f) => f.effect).length, 2, "attack and counter");
});

test("a person's own order shows its blows, not the move, and a fallen unit stays until then", () => {
  const menu = moveTo(startFrom("C2_critical"), "mage", [6, 3]);
  const play = confirmAttack(choose(menu, "attack"));
  assert.deepEqual(play.frames.map((f) => f.effect?.text), ["Critical 27", "Defeated"]);
  const guard = (p: Play) => viewOf(p).units.some((u) => u.id === "keep_guard");
  assert.deepEqual([guard(play), guard(advance(play)), guard(skip(play))], [true, true, false]);
  assert.equal(choose(moveTo(startFrom("C2_critical"), "mage", [6, 4]), "wait").frames.length, 0);
});

test("misses are called misses, and every unit is ready when a phase is shown", () => {
  let play = startFrom("FULL_win_from_start");
  const texts: string[] = [];
  for (const action of script("FULL_win_from_start").actions) {
    if (action.do !== "end_phase") play = perform(play, action);
    else {
      play = endTurn(play);
      for (const frame of play.frames) {
        if (frame.banner) assert.ok(frame.units.every((u) => !u.acted), frame.caption);
        if (/ misses /.test(frame.caption)) texts.push(frame.effect!.text);
        if (/ hits /.test(frame.caption)) assert.match(frame.effect!.text, /^(Critical )?\d+$/);
      }
      play = skip(play);
    }
  }
  assert.ok(texts.length > 0 && texts.every((text) => text === "Miss"));
});

test("targets are marked from every reachable tile before a move, and from the new tile after", () => {
  const moving = press(startFrom("C2_critical"), [6, 3]);
  assert.deepEqual(viewOf(moving).targets, [[6, 1]]);
  assert.deepEqual(viewOf(press(moving, [6, 4])).targets, []);
  assert.deepEqual(viewOf(press(moving, [6, 2])).targets, [[6, 1]]);
});

test("what is shown always ends as the battle stands, and orders wait for it", () => {
  for (const seed of [1, 2, 3, 329, 9]) {
    let play = startPlay(reference, seed);
    for (let i = 0; i < 8 && !play.battle.result; i += 1) {
      play = endTurn(skip(play));
      const last = play.frames.at(-1)!;
      assert.deepEqual(
        last.units.map(({ base, hp, tile }) => [base.id, hp, tile]),
        play.battle.units.map(({ base, hp, tile }) => [base.id, hp, tile]),
      );
      assert.equal(endTurn(play), play, "a second press cannot end another turn");
      let shown = play;
      while (shown.frames.length > 0) shown = advance(shown);
      assert.equal(shown.battle, play.battle);
    }
  }
});

test("a press while events are shown only moves the show along", () => {
  const play = endTurn(startFrom("A6_enemy_approach"));
  const next = press(press(play, [0, 6]), [0, 6]);
  assert.equal(next.battle, play.battle);
  assert.equal(next.stage.kind, "map");
  assert.equal(next.frames[0]!.step, false);
  assert.equal(back(play).frames.length, 0);
});

test("a pack whose enemies go first shows what they did", () => {
  const pack = packWith({}, { factions: [...reference.factions].reverse() });
  const play = startPlay(pack, 1);
  assert.equal(play.frames[0]!.banner, "Enemy phase");
  assert.deepEqual(play.frames[0]!.units.find((u) => u.base.id === "lancer")!.tile, [4, 4]);
  assert.deepEqual(tileOf(play, "lancer"), [1, 5]);
});

test("goals and results are in plain words", () => {
  assert.deepEqual(goals(reference, "allies"), [
    "Captain must seize 6,1.",
    "Captain must not fall.",
    "Win by the end of turn 8.",
  ]);
  const lost = { alliance: "allies", outcome: "defeat", reason: "protect" } as const;
  assert.deepEqual(outcomeFor(reference, lost, "allies"), { title: "Defeat", reason: "Captain fell." });
});

const pad = (pressed: number[] = [], axes: number[] = [0, 0]): Pad => ({
  buttons: Array.from({ length: 17 }, (_, i) => ({ pressed: pressed.includes(i) })),
  axes,
});

test("a held button presses once, and a held direction repeats", () => {
  const reader = new PadReader();
  const count = (button: number, until: number) => {
    reader.read([pad()], 0);
    let presses = 0;
    for (let now = 0; now <= until; now += 10) presses += reader.read([pad([button])], now).length;
    return presses;
  };
  assert.equal(count(0, 2000), 1);
  assert.equal(count(15, 340), 1);
  assert.equal(count(15, 350), 2);
  assert.equal(count(15, 1000), 7);
});

test("every mapped button, the stick and several controllers are read", () => {
  const press = (p: Pad) => new PadReader().read([pad(), p], 0);
  const buttons = [0, 1, 4, 3, 5, 9, 12, 13, 14, 15].map((b) => press(pad([b])));
  assert.deepEqual(buttons.flat(), [
    "confirm", "back", "previous", "next", "next", "menu", "up", "down", "left", "right",
  ]);
  assert.deepEqual(press(pad([], [0.9, 0.7])), ["right"]);
  assert.deepEqual(press(pad([], [-0.7, -0.9])), ["up"]);
  assert.deepEqual(press(pad([], [0.5, 0])), []);
  const reader = new PadReader();
  assert.deepEqual(reader.read([pad([], [0.7, 0])], 0), ["right"]);
  assert.deepEqual(reader.read([pad([], [0.5, 0])], 10), [], "a wobble is not a second press");
  assert.deepEqual(reader.read([pad([], [0.7, 0])], 20), []);
});
