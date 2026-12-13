import { mkdirSync, mkdtempSync, readFileSync, rmSync } from "node:fs";
import { createRequire } from "node:module";
import type { AddressInfo } from "node:net";
import { tmpdir } from "node:os";
import { join } from "node:path";
import type { TestContext } from "node:test";
import { _electron, chromium, type ElectronApplication, type Page } from "playwright-core";
import { webServer } from "../../scripts/serve.ts";
import type { Tile } from "../../src/simulation/index.ts";

const root = join(import.meta.dirname, "..", "..");
export const milestone = join(root, "..", "..", "milestone-0");
const screenshots = join(root, "out", "screenshots");

const place = process.env["TEST_IN"] ?? "desktop";
const browsers = ["chrome", "msedge"];
if (!["desktop", "package", ...browsers].includes(place)) throw new Error(`TEST_IN cannot be ${place}`);

/** The installed browser the player tests run in, or null for a desktop app, packaged or not. */
export const browserName = browsers.includes(place) ? place : null;

/** What the operating system would do, which differs between the desktop and a browser. */
interface Outside {
  readonly page: Page;
  readonly answerOpen: (path: string | null) => Promise<void>;
  /** Presses a save button and returns the text of the file it wrote. */
  readonly saving: (name: string, press: () => Promise<void>) => Promise<string>;
}

/** What the player tests need. It is the same wherever the app runs. */
export interface AppUnderTest extends Outside {
  readonly folder: string;
  readonly button: (name: string) => ReturnType<Page["getByRole"]>;
  /** Where a tile is on the page, as shares of the tile from its top left. */
  readonly point: (tile: Tile, across?: number, down?: number) => Promise<{ x: number; y: number }>;
  readonly clickTile: (tile: Tile) => Promise<void>;
  readonly dragTile: (from: Tile, to: Tile) => Promise<void>;
  readonly colourAt: (tile: Tile, across?: number, down?: number) => Promise<string>;
  readonly screenshot: (name: string) => Promise<void>;
}

export interface DesktopApp extends AppUnderTest {
  readonly app: ElectronApplication;
  readonly answerSave: (path: string | null) => Promise<void>;
  /** Answers "Discard unsaved changes?", and counts how often it was asked. */
  readonly answerDiscard: (discard: boolean) => Promise<void>;
  readonly discardQuestions: () => Promise<number>;
}

const folders: string[] = [];
// Only at the very end, because an app that is still closing holds its files open.
process.on("exit", () => {
  for (const folder of folders)
    try {
      rmSync(folder, { recursive: true, force: true, maxRetries: 5, retryDelay: 200 });
    } catch {
      console.error(`Left behind: ${folder}`);
    }
});

/** Tests write here: logs, packs and the app's own profile. Using one twice reopens the same app. */
export function testFolder(): string {
  const folder = mkdtempSync(join(tmpdir(), "prometheus-app-"));
  folders.push(folder);
  return folder;
}

function packaged(app: string): string {
  const name = `prometheus-${app}`;
  const windows = process.platform === "win32";
  const folder = `${name}-${process.platform}-${process.arch}`;
  return join(root, "out", "packages", folder, windows ? `${name}.exe` : name);
}

/**
 * Starts a built app with real clicks and drawing. Only the operating
 * system's own file and question dialogs are replaced, because a test cannot click those.
 */
export async function launch(
  t: TestContext,
  name: "editor" | "player",
  args: readonly string[] = [],
  folder = testFolder(),
): Promise<DesktopApp> {
  const app = await _electron.launch({
    executablePath: place === "package" ? packaged(name) : (createRequire(import.meta.url)("electron") as string),
    args: [...(place === "package" ? [] : [join(root, "out", "app", `${name}.mjs`)]), `--user-data-dir=${join(folder, "profile")}`, ...args],
  });
  t.after(async () => {
    // Skips the unsaved changes question.
    await app.evaluate(({ app }) => app.exit(0)).catch(() => {});
    await app.close().catch(() => {});
  });
  const page = await app.firstWindow();
  const answerSave = (path: string | null) =>
    app.evaluate(({ dialog }, filePath) => {
      dialog.showSaveDialog = () =>
        Promise.resolve({ canceled: filePath === null, filePath: filePath ?? "" });
    }, path);
  const answerOpen = (path: string | null) =>
    app.evaluate(({ dialog }, filePath) => {
      dialog.showOpenDialog = () =>
        Promise.resolve({ canceled: filePath === null, filePaths: filePath ? [filePath] : [] });
    }, path);
  const saving = async (file: string, press: () => Promise<void>) => {
    const path = join(folder, file);
    await answerSave(path);
    await press();
    await page.getByText(`Saved ${file}.`).waitFor();
    return readFileSync(path, "utf8");
  };
  return {
    ...driveWith(t, folder, { page, answerOpen, saving }),
    app,
    answerSave,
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
  };
}

/** Serves the browser build to the tests, and returns its address. */
export async function serveWeb(t: TestContext): Promise<{ address: string; stop: () => Promise<void> }> {
  const server = webServer();
  await new Promise<void>((resolve) => server.listen(0, "127.0.0.1", resolve));
  const stop = async () => {
    server.closeAllConnections();
    if (server.listening) await new Promise((resolve) => server.close(resolve));
  };
  t.after(stop);
  return { address: `http://localhost:${(server.address() as AddressInfo).port}/`, stop };
}

/** Opens the browser build in a real, installed browser with an empty profile of its own. */
export async function openInBrowser(
  t: TestContext,
  address: string,
  { width = 1280, height = 800, folder = testFolder() } = {},
): Promise<AppUnderTest & { readonly close: () => Promise<void> }> {
  const context = await chromium.launchPersistentContext(join(folder, "profile"), {
    channel: browserName ?? "chrome",
    headless: process.env["SHOW_BROWSER"] !== "1",
    viewport: { width, height },
  });
  t.after(() => context.close());
  const page = context.pages()[0] ?? (await context.newPage());
  const driven = driveWith(t, folder, {
    page,
    async answerOpen(path) {
      page.once("filechooser", (chooser) => void chooser.setFiles(path === null ? [] : [path]));
    },
    async saving(name, press) {
      const download = page.waitForEvent("download");
      await press();
      const path = join(folder, name);
      await (await download).saveAs(path);
      return readFileSync(path, "utf8");
    },
  });
  await page.goto(address);
  return { ...driven, close: () => context.close() };
}

/** Starts the player app wherever `TEST_IN` says, with a page of the given size. */
export async function launchPlayer(t: TestContext, size = "1280x800"): Promise<AppUnderTest> {
  if (browserName === null) return launch(t, "player", [`--size=${size}`]);
  const [width, height] = size.split("x").map(Number) as [number, number];
  return openInBrowser(t, (await serveWeb(t)).address, { width, height });
}

/** What every app has in common once its page is open. */
function driveWith(t: TestContext, folder: string, outside: Outside): AppUnderTest {
  const { page } = outside;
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
    ...outside,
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
    async screenshot(name) {
      const folder = join(screenshots, place);
      mkdirSync(folder, { recursive: true });
      await page.screenshot({ path: join(folder, `${name}.png`) });
    },
  };
}
