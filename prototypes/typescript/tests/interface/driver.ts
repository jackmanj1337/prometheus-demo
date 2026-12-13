import { mkdirSync, mkdtempSync, rmSync } from "node:fs";
import { createRequire } from "node:module";
import { tmpdir } from "node:os";
import { join } from "node:path";
import type { TestContext } from "node:test";
import { _electron, type ElectronApplication, type Page } from "playwright-core";
import type { Tile } from "../../src/simulation/index.ts";

const root = join(import.meta.dirname, "..", "..");
export const milestone = join(root, "..", "..", "milestone-0");
const screenshots = join(root, "out", "screenshots");

export interface AppUnderTest {
  readonly app: ElectronApplication;
  readonly page: Page;
  readonly folder: string;
  readonly button: (name: string) => ReturnType<Page["getByRole"]>;
  /** Where a tile is on the page, as shares of the tile from its top left. */
  readonly point: (tile: Tile, across?: number, down?: number) => Promise<{ x: number; y: number }>;
  readonly clickTile: (tile: Tile) => Promise<void>;
  readonly dragTile: (from: Tile, to: Tile) => Promise<void>;
  readonly colourAt: (tile: Tile, across?: number, down?: number) => Promise<string>;
  readonly answerSave: (path: string | null) => Promise<void>;
  readonly answerOpen: (path: string | null) => Promise<void>;
  /** Answers "Discard unsaved changes?", and counts how often it was asked. */
  readonly answerDiscard: (discard: boolean) => Promise<void>;
  readonly discardQuestions: () => Promise<number>;
  readonly screenshot: (name: string) => Promise<void>;
}

/**
 * Starts a built app with real clicks and drawing. Only the operating
 * system's own file and question dialogs are replaced, because a test cannot click those.
 */
export async function launch(
  t: TestContext,
  name: "editor" | "player",
  ...args: string[]
): Promise<AppUnderTest> {
  const folder = mkdtempSync(join(tmpdir(), "prometheus-app-"));
  const app = await _electron.launch({
    executablePath: createRequire(import.meta.url)("electron") as string,
    args: [join(root, "out", "app", `${name}.mjs`), `--user-data-dir=${join(folder, "profile")}`, ...args],
  });
  t.after(async () => {
    // Skips the unsaved changes question.
    await app.evaluate(({ app }) => app.exit(0)).catch(() => {});
    await app.close().catch(() => {});
    rmSync(folder, { recursive: true, force: true, maxRetries: 5, retryDelay: 200 });
  });
  const page = await app.firstWindow();
  page.setDefaultTimeout(10_000);
  const faults: string[] = [];
  page.on("pageerror", (error) => faults.push(error.message));
  page.on("console", (message) => {
    // A missing image is expected, and the interface reports it itself.
    if (message.type() === "error" && !message.text().includes("404")) faults.push(message.text());
  });
  t.after(() => {
    if (faults.length > 0) throw new Error(`The page reported errors:\n${faults.join("\n")}`);
  });

  const point = async (tile: Tile, across = 0.5, down = 0.5) => {
    const canvas = page.locator(".board canvas");
    await canvas.waitFor();
    const [size, left, top] = (await canvas.evaluate((c) =>
      ["tile", "left", "top"].map((name) => Number((c as HTMLElement).dataset[name])),
    )) as [number, number, number];
    const box = (await canvas.boundingBox())!;
    return { x: box.x + left + (tile[0] + across) * size, y: box.y + top + (tile[1] + down) * size };
  };
  return {
    app,
    page,
    folder,
    point,
    button: (name) => page.getByRole("button", { name, exact: true }),
    async clickTile(tile) {
      const { x, y } = await point(tile);
      await page.mouse.click(x, y);
    },
    async dragTile(from, to) {
      const [start, end] = [await point(from), await point(to)];
      await page.mouse.move(start.x, start.y);
      await page.mouse.down();
      await page.mouse.move(end.x, end.y, { steps: 4 });
      await page.mouse.up();
    },
    async colourAt(tile, across, down) {
      const { x, y } = await point(tile, across, down);
      const image = await page.screenshot({
        clip: { x: Math.floor(x), y: Math.floor(y), width: 1, height: 1 },
      });
      return page.evaluate(async (data) => {
        const picture = new Image();
        picture.src = `data:image/png;base64,${data}`;
        await picture.decode();
        const context = document.createElement("canvas").getContext("2d")!;
        context.drawImage(picture, 0, 0);
        return [...context.getImageData(0, 0, 1, 1).data.slice(0, 3)]
          .map((value) => value.toString(16).padStart(2, "0"))
          .join("");
      }, image.toString("base64"));
    },
    answerSave: (path) =>
      app.evaluate(({ dialog }, filePath) => {
        dialog.showSaveDialog = () =>
          Promise.resolve({ canceled: filePath === null, filePath: filePath ?? "" });
      }, path),
    answerOpen: (path) =>
      app.evaluate(({ dialog }, filePath) => {
        dialog.showOpenDialog = () =>
          Promise.resolve({ canceled: filePath === null, filePaths: filePath ? [filePath] : [] });
      }, path),
    answerDiscard: (discard) =>
      app.evaluate(({ dialog }, response) => {
        const count = globalThis as { questions?: number };
        count.questions = 0;
        const ask = () => {
          count.questions = (count.questions ?? 0) + 1;
          return response;
        };
        dialog.showMessageBoxSync = ask;
        dialog.showMessageBox = () => Promise.resolve({ response: ask(), checkboxChecked: false });
      }, discard ? 0 : 1),
    discardQuestions: () =>
      app.evaluate(() => (globalThis as { questions?: number }).questions ?? 0),
    async screenshot(name) {
      mkdirSync(screenshots, { recursive: true });
      await page.screenshot({ path: join(screenshots, `${name}.png`) });
    },
  };
}
