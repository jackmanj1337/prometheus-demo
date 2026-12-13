/** The browser build: the rules in that browser, and playing without a connection. */
import assert from "node:assert/strict";
import { test } from "node:test";
import { parseScripts } from "../../src/play/scripts.ts";
import { readShared, reference } from "../helpers.ts";
import { browserName, openInBrowser, serveWeb, testFolder } from "./driver.ts";
import { assertFits } from "./fits.ts";
import { playScript, savedLog, settle, touch } from "./hands.ts";

const skip = browserName === null && "Set TEST_IN to chrome or msedge";
const full = parseScripts(readShared("action-scripts.json")).find((s) => s.id === "FULL_win_from_start")!;

test("A7, U4: the browser's own engine gives all 18 expected logs", { skip }, async (t) => {
  const { address } = await serveWeb(t);
  const { page } = await openInBrowser(t, address);
  t.diagnostic(`${browserName} ${page.context().browser()?.version() ?? ""}`);
  await page.goto(`${address}check.html`);
  assert.equal(await page.locator("#summary").innerText(), "18 of 18 logs match.");
});

test("U5, simulated: installs, then plays offline by touch and keeps a battle after closing", { skip }, async (t) => {
  const folder = testFolder();
  const { address, stop } = await serveWeb(t);
  const size = { width: 844, height: 390, folder };
  const first = await openInBrowser(t, address, size);
  await first.page.getByText("Ready to play offline.").waitFor();
  const session = await first.page.context().newCDPSession(first.page);
  const { installabilityErrors } = await session.send("Page.getInstallabilityErrors");
  assert.deepEqual(installabilityErrors, []);

  await stop();
  await assert.rejects(fetch(address), "the server is gone");
  await first.page.reload();
  await first.page.getByLabel("Seed").fill(String(full.seed));
  let hands = await touch(first);
  await hands.button("Play");
  const half = Math.floor(full.actions.length / 2);
  await playScript(first, reference, { ...full, actions: full.actions.slice(0, half) }, () => hands);
  await first.close();

  const second = await openInBrowser(t, address, size);
  hands = await touch(second);
  await hands.button("Continue battle");
  await playScript(second, reference, full, () => hands, { from: half });
  await second.page.getByTestId("result").getByText("Victory").waitFor();
  const log = await savedLog(second, "offline.json", () => hands.button("Save log"));
  assert.deepEqual(log, readShared(`expected/${full.id}.json`));
  await hands.button("Leave battle");
  assert.equal(await second.button("Continue battle").count(), 0, "a finished battle is let go");
});

// An iPhone 14 covers these edges when an app fills its screen.
for (const [name, width, height, covered] of [
  ["sideways", 844, 390, { top: 0, right: 47, bottom: 21, left: 47 }],
  ["upright", 390, 844, { top: 47, right: 0, bottom: 34, left: 0 }],
] as const)
  test(`an iPhone-sized screen held ${name} hides nothing behind its camera or home bar`, { skip }, async (t) => {
    const app = await openInBrowser(t, (await serveWeb(t)).address, { width, height });
    const { button, page } = app;
    const session = await page.context().newCDPSession(page);
    await session.send("Emulation.setSafeAreaInsetsOverride", { insets: covered });
    const look = async (state: string) => {
      await assertFits(app, state, covered);
      await app.screenshot(`phone-${name}-${state}`);
    };
    await page.getByTestId("note").waitFor();
    await look("1-start");
    await page.getByLabel("Start from").selectOption("C2_critical");
    await button("Play").click();
    await settle(app);
    await look("2-map");
    await app.clickTile([6, 3]);
    await app.clickTile([6, 3]);
    await look("3-orders");
    await button("Attack").click();
    await look("4-forecast");
    await button("Attack Keep Guard").click();
    await settle(app);
    await button("Menu").click();
    await look("5-menu");
    await button("Leave battle").click();
    await button("Continue battle").waitFor();
    await look("6-start-with-kept-battle");
  });
