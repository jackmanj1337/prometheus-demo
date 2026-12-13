import assert from "node:assert/strict";
import { writeFileSync } from "node:fs";
import { join } from "node:path";
import { test } from "node:test";
import { parseScripts } from "../../src/play/scripts.ts";
import type { BattleLog } from "../../src/simulation/index.ts";
import { readShared, reference } from "../helpers.ts";
import { launch, milestone, type AppUnderTest } from "./driver.ts";
import { controller, mouse, playScript, savedLog, settle, touch, type Hands } from "./hands.ts";

const scripts = parseScripts(readShared("action-scripts.json"));
const scriptOf = (id: string) => scripts.find((s) => s.id === id)!;
const full = scriptOf("FULL_win_from_start");
const expectedLog = (id: string) => readShared(`expected/${id}.json`) as BattleLog;
const PHONE = "--size=844x390";

async function begin(app: AppUnderTest, start: string): Promise<void> {
  await app.page.getByLabel("Start from").selectOption(start);
  await app.button("Play").click();
  await app.page.locator(".board canvas").waitFor();
}

/** U1: everything needed is inside the window, whole, without zooming or scrolling. */
async function assertFits({ page }: AppUnderTest, state: string): Promise<void> {
  const cut = await page.evaluate(() => {
    const problems: string[] = [];
    const areas = document.querySelectorAll<HTMLElement>(".board, .side, .decide, .choices, .dialog, .start");
    for (const area of areas)
      if (area.scrollHeight > area.clientHeight + 1 || area.scrollWidth > area.clientWidth + 1)
        problems.push(`${area.className} needs ${area.scrollWidth}x${area.scrollHeight}`);
    for (const item of document.querySelectorAll("button, select, input, .board canvas, .effect, p, h1, h2, td, th, dd")) {
      const box = item.getBoundingClientRect();
      if (box.width === 0 || item.closest(".events")) continue;
      if (box.left < 0 || box.top < 0 || box.right > innerWidth + 0.5 || box.bottom > innerHeight + 0.5)
        problems.push(`${item.tagName} ${item.textContent} is outside`);
      if (parseFloat(getComputedStyle(item).fontSize) < 12) problems.push(`${item.textContent} is small`);
    }
    return problems;
  });
  assert.deepEqual(cut, [], state);
}

const ways: [string, string[], (app: AppUnderTest) => Promise<(i: number) => Hands>][] = [
  ["the mouse", [], async (app) => {
    const hands = mouse(app);
    return () => hands;
  }],
  ["touch", [PHONE], async (app) => {
    const hands = await touch(app);
    return () => hands;
  }],
  ["a controller", [PHONE], async (app) => {
    const hands = await controller(app);
    return () => hands;
  }],
  ["all three in turn", [], async (app) => {
    const hands = [await controller(app), mouse(app), await touch(app)];
    return (i) => hands[i % 3]!;
  }],
];

for (const [name, args, handsFor] of ways)
  test(`A7, A8, U2: FULL_win_from_start is won with ${name}, with the expected log`, async (t) => {
    const app = await launch(t, "player", ...args);
    await app.page.getByLabel("Seed").fill(String(full.seed));
    const hands = await handsFor(app);
    await hands(0).button("Play");
    await app.page.getByTestId("turn").waitFor();
    await playScript(app, reference, full, hands, { careful: true });
    await app.page.getByTestId("result").getByText("Victory").waitFor();
    await assertFits(app, "result");
    await app.screenshot(`player-victory-${name.replaceAll(" ", "-")}`);
    const log = await savedLog(app, "full.json", () => hands(0).button("Save log"));
    assert.deepEqual(log, expectedLog(full.id));
  });

test("A1 to A7: every script played through the interface gives its expected log", async (t) => {
  const app = await launch(t, "player");
  for (const script of scripts) {
    const expected = expectedLog(script.id);
    await begin(app, script.id);
    await playScript(app, reference, script, () => mouse(app), {
      refused: new Set(expected.rejected.map((r) => r.action)),
    });
    await app.button("Menu").click();
    const log = await savedLog(app, `${script.id}.json`);
    // A person cannot give a refused order, so there is none to record.
    assert.deepEqual(log, { ...expected, rejected: [] }, script.id);
    await mouse(app).button("Leave battle");
  }
});

test("A2: the menu has no Seize for Blade, and standing there does not win", async (t) => {
  const app = await launch(t, "player");
  const orders = () => app.page.locator(".decide .choices > button").allInnerTexts();
  await begin(app, "A2_ineligible_rejected");
  await settle(app);
  await app.clickTile([5, 1]);
  await app.clickTile([6, 1]);
  assert.deepEqual(await orders(), ["Wait"]);
  await app.screenshot("player-no-seize");
  await app.button("Wait").click();
  assert.equal(await app.page.getByTestId("result").count(), 0);
  await app.button("Menu").click();
  await app.button("Leave battle").click();
  await begin(app, "A1_seize_wins");
  await settle(app);
  await app.clickTile([5, 1]);
  await app.clickTile([6, 1]);
  assert.deepEqual(await orders(), ["Seize", "Wait"]);
});

test("A6: an idle player can follow the Lancer to (1,5) and its attack on Blade", async (t) => {
  const app = await launch(t, "player", PHONE);
  const { page } = app;
  await begin(app, "A6_enemy_approach");
  // Without skipping, the first phase announces itself and then hands over.
  await page.getByTestId("banner").getByText("Player phase").waitFor();
  await app.button("End turn").click();
  await page.getByRole("dialog").getByRole("button", { name: "End turn", exact: true }).click();
  for (const words of ["Lancer acts", "Lancer moves to 1,5 and attacks Blade"]) {
    await page.getByTestId("caption").getByText(words).waitFor();
    await assertFits(app, words);
    await app.screenshot(`player-enemy-${words.split(" ")[1]}`);
  }
  await page.getByTestId("effect").waitFor();
  await app.screenshot("player-enemy-strike");
  await page.getByTestId("banner").getByText("Player phase").waitFor({ timeout: 30_000 });
  await app.button("End turn").waitFor();
  assert.match(await page.getByTestId("turn").innerText(), /^Turn 2 of 8$/);
});

test("L1: skins change during a battle, play continues, and the log is the same", async (t) => {
  const app = await launch(t, "player");
  const { page } = app;
  await page.getByLabel("Seed").fill(String(full.seed));
  await app.button("Play").click();
  await settle(app);
  const ground = await app.colourAt([7, 7]);
  for (const skin of ["skin-alternate.json", "skin-missing-image.json"]) {
    await app.button("Menu").click();
    await page.getByLabel("Skin").selectOption(skin);
    await page.waitForFunction(
      (file) => [...document.querySelectorAll("select")].some((s) => s.value === file), skin);
    if (skin === "skin-missing-image.json") {
      await page.getByTestId("art-warning").getByText("units/does_not_exist.png").waitFor();
      await assertFits(app, "menu with a warning");
    }
    await app.button("Restart battle").click();
    await playScript(app, reference, full, () => mouse(app));
    const name = `player-${skin.replace(".json", "")}`;
    if (skin === "skin-alternate.json") assert.notEqual(await app.colourAt([7, 7]), ground);
    await app.screenshot(name);
    assert.deepEqual(await savedLog(app, `${name}.json`), expectedLog(full.id), skin);
    await app.button("Play again").click();
    await settle(app);
  }
  assert.equal(await app.colourAt([0, 7], 0.3, 0.2), "ff2bd6", "a placeholder");
});

for (const [label, args] of [["1280 by 800", []], ["844 by 390", [PHONE]]] as const)
  test(`U1: nothing needed is cut off at ${label}`, async (t) => {
    const app = await launch(t, "player", ...args);
    const { button, page } = app;
    const look = async (state: string) => {
      await page.mouse.move(1, 1);
      await assertFits(app, state);
      await app.screenshot(`${label.split(" ")[0]}-${state}`);
    };
    await page.locator(".start").waitFor();
    await look("1-start");
    // Two targets at once, one on the edge, is the fullest the panel gets.
    await begin(app, "C2_critical");
    await settle(app);
    await look("2-map");
    await app.clickTile([6, 3]);
    await look("3-move");
    await app.clickTile([6, 3]);
    await look("4-orders");
    await button("Attack").click();
    await look("5-forecast");
    await button("Attack Keep Guard").click();
    await page.getByTestId("effect").getByText("Critical 27").waitFor();
    await look("6-critical");
    await settle(app);
    await button("Menu").click();
    await look("7-menu");
    await button("Leave battle").click();

    await begin(app, "FULL_win_from_start");
    await settle(app);
    await button("End turn").click();
    await look("8-end-turn");
    await page.getByRole("dialog").getByRole("button", { name: "End turn", exact: true }).click();
    await page.getByTestId("banner").getByText("Enemy phase").waitFor();
    await look("9-banner");
  });

test("a controller can do everything on the start screen except open files", async (t) => {
  const app = await launch(t, "player", PHONE);
  const { page } = app;
  const pad = await controller(app);
  await app.button("Play").waitFor();
  const [A, RB, DOWN, LEFT, RIGHT] = [0, 5, 13, 14, 15] as const;
  await pad.press(DOWN); // Shows the highlight on Play.
  await pad.press(DOWN);
  for (const button of [RB, RB, RB, RIGHT, RIGHT, LEFT]) await pad.press(button);
  assert.equal(await page.getByLabel("Seed").inputValue(), "302");
  await pad.stick(1, 0, 900);
  assert.ok(Number(await page.getByLabel("Seed").inputValue()) >= 305, "holding repeats");
  await pad.press(DOWN);
  await pad.press(DOWN);
  await pad.press(LEFT); // Skins are in name order.
  await page.waitForFunction(() => document.querySelector("select")!.value === "skin-alternate.json");
  await pad.press(DOWN);
  await pad.press(RIGHT);
  assert.equal(await page.getByLabel("Start from").inputValue(), "A1_seize_wins");
  await assertFits(app, "start with key help");
  await app.screenshot("player-start-controller");
  await pad.button("Play");
  await page.getByTestId("turn").waitFor();
  // The button that chose Play is one press. It must not also act in the battle.
  assert.equal(await page.getByRole("dialog").count(), 0);
  await pad.press(A);
});

test("a pack that cannot open or play says why and loses nothing", async (t) => {
  const app = await launch(t, "player");
  const { button, page } = app;
  await app.answerOpen(join(milestone, "broken-packs", "unknown_field.json"));
  await button("Open a pack").click();
  await page.getByRole("alert").getByText("Reference battle (built in) is still open.").waitFor();
  assert.equal(await button("Play").isEnabled(), true);
  await app.answerOpen(join(milestone, "broken-packs", "unit_on_wall.json"));
  await button("Open a pack").click();
  await page.getByRole("alert").getByText("unit_on_wall at /units/").waitFor();
  assert.equal(await button("Play").isDisabled(), true);
  await button("Reference battle").click();
  assert.equal(await button("Play").isEnabled(), true);
  await page.getByLabel("Seed").fill("");
  assert.equal(await button("Play").isDisabled(), true);

  // Test starts from a file, including one for units this pack lacks.
  const starts = join(app.folder, "starts.json");
  writeFileSync(starts, JSON.stringify([{ id: "other", seed: 5, setup: { remove: ["nobody"] }, actions: [] }]));
  await app.answerOpen(starts);
  await button("Open test starts").click();
  await page.getByLabel("Start from").selectOption("other");
  await button("Play").click();
  await page.getByRole("alert").getByText("Setup names an unknown unit: nobody").waitFor();
});

test("keys alone can play, and large maps follow the cursor and scroll by touch", async (t) => {
  const app = await launch(t, "player", PHONE);
  const { page } = app;
  const path = join(app.folder, "large.json");
  const grid = Array.from({ length: 30 }, () => ".".repeat(40));
  writeFileSync(path, JSON.stringify({ ...reference, grid }));
  await app.answerOpen(path);
  await app.button("Open a pack").click();
  await page.keyboard.press("ArrowDown");
  await page.keyboard.press("ArrowUp");
  await app.button("Play").press("Enter");
  await page.keyboard.press("Escape");
  await page.locator(".decide > .ground").waitFor();
  for (let i = 0; i < 25; i += 1) await page.keyboard.press("ArrowRight");
  await page.locator(".ground").getByText("at 25,6").waitFor();
  const board = page.locator(".board");
  const { x, width } = (await board.boundingBox())!;
  const cursor = await app.point([25, 6]);
  assert.ok(cursor.x > x && cursor.x < x + width, "the cursor stays in sight");

  // A drag scrolls the map, and is not taken for a tap.
  const session = await page.context().newCDPSession(page);
  await session.send("Emulation.setTouchEmulationEnabled", { enabled: true });
  const before = await board.evaluate((b) => b.scrollLeft);
  await session.send("Input.synthesizeScrollGesture", { x: 250, y: 200, xDistance: 200, yDistance: 0 });
  assert.ok((await board.evaluate((b) => b.scrollLeft)) < before - 100);
  assert.equal(await page.locator(".ground").getByText("at 25,6").count(), 1);
});
