import assert from "node:assert/strict";
import { existsSync, mkdirSync, readdirSync, readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { test } from "node:test";
import { readPack } from "../../src/pack/index.ts";
import { runScript, type BattleLog, type Pack, type Script } from "../../src/simulation/index.ts";
import { parseScripts } from "../../src/play/scripts.ts";
import { readShared, reference } from "../helpers.ts";
import { launch, milestone, type DesktopApp as Editor } from "./driver.ts";
import { mouse, playScript, savedLog, settle } from "./hands.ts";

const readJson = (path: string): unknown => JSON.parse(readFileSync(path, "utf8"));
const referenceFile = `--pack=${join(milestone, "reference-battle.json")}`;

/** Saves under a new name and returns what reached the disk. */
async function saveAs(editor: Editor, name: string): Promise<{ path: string; text: string; pack: Pack }> {
  const path = join(editor.folder, name);
  await editor.answerSave(path);
  await editor.button("Save as").click();
  await editor.page.getByText(`Saved ${name}.`).waitFor();
  const text = readFileSync(path, "utf8");
  return { path, text, pack: JSON.parse(text) as Pack };
}

const field = (editor: Editor, label: string) => editor.page.getByLabel(label, { exact: true });

async function setField(editor: Editor, label: string, value: string): Promise<void> {
  await field(editor, label).fill(value);
  await field(editor, label).press("Enter");
}

test("E1: each edit works with real clicks, and undoes and redoes", async (t) => {
  const editor = await launch(t, "editor");
  const { button, page } = editor;
  await editor.screenshot("welcome");
  await button("Start from the reference battle").click();

  const edits: [string, () => Promise<void>, (pack: Pack) => unknown, unknown][] = [
    [
      "paint",
      async () => {
        await button("Paint wall").click();
        await editor.dragTile([0, 0], [3, 0]);
      },
      (p) => p.grid[0],
      "####....",
    ],
    [
      "place",
      async () => {
        await button("Place unit").click();
        await page.getByLabel("Copy of").selectOption("archer");
        await editor.clickTile([7, 7]);
      },
      (p) => p.units.slice(6).map((u) => [u.id, u.faction, u.tile]),
      [["archer_2", "enemy", [7, 7]]],
    ],
    [
      "move",
      async () => {
        await button("Select and move").click();
        await editor.dragTile([0, 7], [2, 5]);
      },
      (p) => p.units[2]!.tile,
      [2, 5],
    ],
    [
      "property",
      async () => {
        await editor.clickTile([1, 6]);
        await setField(editor, "HP", "31");
      },
      (p) => [p.units[1]!.id, p.units[1]!.hp],
      ["blade", 31],
    ],
    [
      "objective",
      async () => {
        await button("Move objective").click();
        await editor.clickTile([7, 1]);
      },
      (p) => p.objectives["allies"]!.victory,
      [{ type: "seize", tile: [7, 1] }],
    ],
  ];
  let before: Pack = reference;
  for (const [name, edit, look, value] of edits) {
    await edit();
    const after = (await saveAs(editor, `${name}.json`)).pack;
    assert.deepEqual(look(after), value, name);
    assert.notDeepEqual(look(before), value, name);
    await button("Undo").click();
    assert.deepEqual((await saveAs(editor, `${name}-undone.json`)).pack, before, `${name} undone`);
    await button("Redo").click();
    assert.deepEqual((await saveAs(editor, `${name}-redone.json`)).pack, after, `${name} redone`);
    before = after;
  }
  await editor.screenshot("edited");

  // The same history through the keyboard, with focus on the map and in a field.
  for (let i = 0; i < edits.length; i += 1) await page.keyboard.press("Control+z");
  assert.equal(await button("Undo").isDisabled(), true);
  assert.deepEqual((await saveAs(editor, "all-undone.json")).pack, reference);
  for (let i = 0; i < edits.length; i += 1)
    await page.keyboard.press(i % 2 ? "Control+y" : "Control+Shift+Z");
  assert.deepEqual((await saveAs(editor, "all-redone.json")).pack, before);
});

test("typed values are checked, and a half-typed one is kept by Ctrl+S", async (t) => {
  const editor = await launch(t, "editor");
  await editor.button("Start from the reference battle").click();
  for (const bad of ["6.5", "", "x", "0"]) {
    await setField(editor, "HP", bad);
    await editor.page.getByText("Enter a whole number of at least 1.").waitFor();
    assert.equal(await field(editor, "HP").inputValue(), "20");
  }
  assert.equal(await editor.button("Undo").isDisabled(), true);
  const path = join(editor.folder, "typed.json");
  await editor.answerSave(path);
  await field(editor, "HP").fill("27");
  await editor.page.keyboard.press("Control+s");
  await editor.page.getByText("Saved typed.json.").waitFor();
  assert.equal((readJson(path) as Pack).units[0]!.hp, 27);
  await editor.page.getByRole("tab", { name: "Pack and rules" }).click();
  await editor.page.getByText("Wall #").click();
  await editor.page.locator("summary", { hasText: /^Lance$/ }).click();
  const might = editor.page.locator("details[open]").getByLabel("Might");
  await might.fill("9");
  await might.press("Enter");
  await editor.screenshot("rules");
  await editor.page.keyboard.press("Control+s");
  await editor.page.waitForFunction(() => !document.title.startsWith("•"));
  assert.equal((readJson(path) as Pack).weapons["lance"]!.might, 9);
});

test("E2: edit, launch, fight, reset and return leaves the pack the same", async (t) => {
  const editor = await launch(t, "editor");
  const { button, page } = editor;
  await button("Start from the reference battle").click();
  await button("Paint forest").click();
  await editor.clickTile([1, 7]);
  const before = await saveAs(editor, "before.json");

  await page.getByLabel("Seed").fill("7");
  await button("Play").click();
  await page.keyboard.press("Escape"); // Skips what is being shown.
  await button("End turn").click();
  await page.getByRole("dialog").getByRole("button", { name: "End turn", exact: true }).click();
  await page.getByTestId("caption").getByText("Lancer moves to 1,5 and attacks Blade").waitFor();
  await settle(editor);
  await editor.clickTile([1, 6]);
  await editor.clickTile([1, 6]);
  await editor.screenshot("play-menu");
  await button("Attack").click();
  await button("Attack Lancer").click();
  await page.getByText("Blade attacks Lancer").waitFor();
  await button("Menu").click();
  await button("Restart battle").click();
  await settle(editor);
  assert.equal(await page.getByTestId("turn").innerText(), "Turn 1 of 8");
  assert.equal(await page.locator(".history li").count(), 2);
  await button("Menu").click();
  await button("Return to editing").click();

  assert.equal((await saveAs(editor, "after.json")).text, before.text);
  assert.equal(await button("Undo").isEnabled(), true);
});

test("E3: a saved pack reopens with the same meaning", async (t) => {
  const first = await launch(t, "editor", [referenceFile]);
  await first.page.locator(".board canvas").waitFor();
  const saved = await saveAs(first, "copy.json");
  assert.deepEqual(saved.pack, reference);
  await first.clickTile([4, 4]);
  await setField(first, "Name", "Lancer é “二”");
  const { path, pack } = await saveAs(first, "renamed.json");
  assert.equal(pack.units[3]!.name, "Lancer é “二”");
  await first.app.close();

  const second = await launch(t, "editor", [`--pack=${path}`]);
  await second.page.getByTestId("title").getByText("renamed.json").waitFor();
  await second.clickTile([4, 4]);
  assert.equal(await field(second, "Name").inputValue(), "Lancer é “二”");
  assert.deepEqual((await saveAs(second, "again.json")).pack, pack);
  await second.answerOpen(saved.path);
  await second.button("Open").click();
  await second.page.getByTestId("title").getByText("copy.json").waitFor();
  assert.equal(await second.button("Undo").isDisabled(), true);
});

interface Expected {
  readonly opens_for_editing: boolean;
  readonly problems: readonly { readonly code: string; readonly at: string }[];
}

test("E4: broken packs are refused, or shown where they can be fixed", async (t) => {
  const editor = await launch(t, "editor");
  const { button, page } = editor;
  await button("Start from the reference battle").click();
  await setField(editor, "HP", "33");
  await saveAs(editor, "kept.json");

  const fixes: Record<string, () => Promise<void>> = {
    "missing_objective.json": async () => {
      await button("Add a seize objective").click();
      await editor.clickTile([6, 1]);
    },
    "overlapping_units.json": () => editor.dragTile([0, 6], [1, 6]),
    "no_eligible_unit.json": async () => {
      await button("Captain Player").click();
      await field(editor, "Can seize").check();
    },
    "missing_protected_unit.json": async () => {
      await page.getByLabel("Protected unit").selectOption("captain");
    },
    "unit_outside_map.json": () => setField(editor, "Tile: Column", "0"),
    "unit_on_wall.json": () => editor.dragTile([2, 3], [0, 7]),
    "invalid_objective_tile.json": async () => {
      await button("Move on map").click();
      await editor.clickTile([6, 1]);
    },
  };
  const expected = readShared("broken-packs/expected.json") as Record<string, Expected>;
  let opened = 0;
  for (const [name, { opens_for_editing, problems }] of Object.entries(expected)) {
    const path = join(milestone, "broken-packs", name);
    const [{ code, at }] = problems as [Expected["problems"][number]];
    await editor.answerOpen(path);
    const title = await page.getByTestId("title").innerText();
    await button("Open").click();
    if (!opens_for_editing) {
      await page.getByRole("alert").getByText(`(${code} at ${at}) ${title} is still open.`).waitFor();
      if (code === "unknown_reference") await editor.screenshot("refused");
      continue;
    }
    opened += 1;
    await page.getByTestId("title").getByText(name).waitFor();
    const spot = page.locator(`[data-at="${at}"]`);
    await spot.getByText(code).waitFor();
    assert.equal(await spot.evaluate((e) => e.contains(document.activeElement)), true, `${name} focus`);
    assert.equal(await button("Play").isDisabled(), true, name);
    await editor.screenshot(`broken-${code}`);
    const saved = await saveAs(editor, name);
    assert.deepEqual(saved.pack, readJson(path), name);

    await fixes[name]!();
    await page.getByTestId("problem-count").getByText("Ready to play").waitFor();
    assert.equal(await button("Play").isEnabled(), true, name);
    const fixed = readPack((await saveAs(editor, `fixed-${name}`)).text);
    assert.deepEqual([fixed.opens, fixed.problems], [true, []], name);
  }
  assert.equal(opened, 7);
});

test("the preview plays FULL_win_from_start by hand in every skin, with the same log", async (t) => {
  const script = (readShared("action-scripts.json") as Script[]).find((s) => s.id === "FULL_win_from_start")!;
  const expected = runScript(reference, script);
  assert.equal(expected.result?.outcome, "victory");
  const editor = await launch(t, "editor", [referenceFile]);
  const { button, page } = editor;
  await page.getByLabel("Seed").fill(String(script.seed));
  await button("Play").click();
  for (const skin of ["skin-default.json", "skin-alternate.json", "skin-missing-image.json"]) {
    await page.getByLabel("Skin").selectOption(skin);
    await page.waitForFunction((file) => document.querySelector("select")?.value === file, skin);
    await playScript(editor, reference, script, () => mouse(editor));
    await page.getByTestId("result").getByText("Victory").waitFor();
    await editor.screenshot(`play-${skin.replace(".json", "")}`);
    assert.deepEqual(await savedLog(editor, `${skin}-log.json`), JSON.parse(JSON.stringify(expected)), skin);
    assert.equal(await button("End turn").count(), 0);
    await button("Play again").click();
  }
});

test("L1: a missing image shows a placeholder and a message, and skins change the map", async (t) => {
  const editor = await launch(t, "editor", [referenceFile]);
  const { page } = editor;
  await page.locator(".board canvas").waitFor();
  const ground = await editor.colourAt([7, 7]);
  assert.equal(await page.getByTestId("art-warning").count(), 0);
  // Away from the sprite, the ring shows the team's colour.
  assert.equal(await editor.colourAt([0, 7], 0.12, 0.85), "1e78c8");
  assert.equal(await editor.colourAt([6, 3], 0.12, 0.85), "c83232");

  await page.getByLabel("Skin").selectOption("skin-missing-image.json");
  await page.getByText("Image not found: units/does_not_exist.png.").waitFor();
  assert.equal(await editor.colourAt([0, 7], 0.3, 0.2), "ff2bd6");
  assert.equal(await editor.button("Play").isEnabled(), true);

  await page.getByLabel("Skin").selectOption("skin-alternate.json");
  await page.getByTestId("art-warning").waitFor({ state: "detached" });
  assert.notEqual(await editor.colourAt([7, 7]), ground);
  await editor.screenshot("alternate-skin");
});

test("unsaved changes are never lost without asking", async (t) => {
  const editor = await launch(t, "editor", [referenceFile]);
  const { button, page } = editor;
  await page.locator(".board canvas").waitFor();
  await setField(editor, "HP", "40");
  await editor.answerDiscard(false);
  await button("Open").click();
  await page.waitForTimeout(200);
  assert.equal(await editor.discardQuestions(), 1);
  await editor.app.evaluate(({ BrowserWindow }) => BrowserWindow.getAllWindows()[0]!.close());
  await page.waitForTimeout(300);
  assert.equal(await editor.discardQuestions(), 2);
  assert.equal(await field(editor, "HP").inputValue(), "40");

  // A save that fails, or is cancelled, keeps the changes marked as unsaved.
  const blocked = join(editor.folder, "folder.json");
  mkdirSync(blocked);
  await editor.answerSave(blocked);
  await button("Save as").click();
  await page.getByText("The pack was not saved.").waitFor();
  await editor.answerSave(null);
  await button("Save as").click();
  assert.match(await page.getByTestId("title").innerText(), /^•/);
  assert.deepEqual(readdirSync(editor.folder).filter((name) => name.endsWith(".tmp")), []);

  await saveAs(editor, "done.json");
  const closed = editor.app.waitForEvent("close");
  await editor.app.evaluate(({ BrowserWindow }) => BrowserWindow.getAllWindows()[0]!.close());
  await closed;
  assert.ok(existsSync(join(editor.folder, "done.json")));
});

test("a map larger than the window scrolls and can still be edited", async (t) => {
  const editor = await launch(t, "editor");
  const path = join(editor.folder, "large.json");
  const grid = Array.from({ length: 40 }, () => ".".repeat(60));
  writeFileSync(path, JSON.stringify({ ...reference, grid }));
  await editor.app.evaluate(({ BrowserWindow }) => BrowserWindow.getAllWindows()[0]!.setContentSize(1000, 640));
  await editor.answerOpen(path);
  await editor.button("Open a pack").click();
  await editor.page.locator(".board canvas").waitFor();
  await editor.page.locator(".board").evaluate((board) => board.scrollTo(99_999, 99_999));
  await editor.button("Paint wall").click();
  const start = performance.now();
  await editor.dragTile([50, 35], [59, 39]);
  t.diagnostic(`A five-step stroke on 2,400 tiles took ${Math.round(performance.now() - start)} ms`);
  await editor.screenshot("large-map");
  const { pack } = await saveAs(editor, "painted.json");
  assert.deepEqual([pack.grid[35]![50], pack.grid[39]![59]], ["#", "#"]);
});

test("A7: every script played in the preview gives its expected log", async (t) => {
  const editor = await launch(t, "editor", [referenceFile]);
  const { button, page } = editor;
  for (const script of parseScripts(readShared("action-scripts.json"))) {
    const expected = readShared(`expected/${script.id}.json`) as BattleLog;
    await page.getByLabel("Start from").selectOption(script.id);
    await button("Play").click();
    await page.locator(".battle .board canvas").waitFor();
    await playScript(editor, reference, script, () => mouse(editor), {
      refused: new Set(expected.rejected.map((r) => r.action)),
    });
    await button("Menu").click();
    const log = await savedLog(editor, `${script.id}.json`);
    assert.deepEqual(log, { ...expected, rejected: [] }, script.id);
    await mouse(editor).button("Return to editing");
  }
});
