/**
 * Measures what has been built: the size, startup time and memory use of each packaged app,
 * and of the browser player in an installed Chrome or Edge. [--browser=chrome|msedge|<path>]
 */
import { execFileSync, spawn } from "node:child_process";
import { existsSync, mkdtempSync, readdirSync, readFileSync, rmSync, statSync } from "node:fs";
import { createServer, type AddressInfo } from "node:net";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { setTimeout as wait } from "node:timers/promises";
import { parseArgs } from "node:util";
import { gzipSync } from "node:zlib";
import { chromium, type Browser, type Page } from "playwright-core";
import { webServer } from "./serve.ts";

const RUNS = 5;
const out = join(import.meta.dirname, "..", "out");
const { values } = parseArgs({ options: { browser: { type: "string", default: "chrome" } } });
const MB = (bytes: number) => `${(bytes / 1e6).toFixed(bytes < 1e7 ? 2 : 0)} MB`;
const middle = (list: number[]) => [...list].sort((a, b) => a - b)[Math.floor(list.length / 2)]!;

const filesIn = (folder: string): string[] =>
  readdirSync(folder, { recursive: true, encoding: "utf8" })
    .map((name) => join(folder, name))
    .filter((path) => statSync(path).isFile());
const sizeOf = (folder: string) => filesIn(folder).reduce((sum, f) => sum + statSync(f).size, 0);

async function freePort(): Promise<number> {
  const server = createServer();
  await new Promise<void>((resolve) => server.listen(0, "127.0.0.1", resolve));
  const { port } = server.address() as AddressInfo;
  await new Promise((resolve) => server.close(resolve));
  return port;
}

async function connect(port: number): Promise<Browser> {
  for (let i = 0; i < 300; i += 1) {
    if (await fetch(`http://127.0.0.1:${port}/json/version`).catch(() => null))
      return chromium.connectOverCDP(`http://127.0.0.1:${port}`);
    await wait(50);
  }
  throw new Error("The app did not start within 15 seconds.");
}

/** Memory no other program shares, and all memory in use, summed over every process of the app. */
async function memory(browser: Browser): Promise<{ own: number; all: number }> {
  const session = await browser.newBrowserCDPSession();
  const { processInfo } = await session.send("SystemInfo.getProcessInfo");
  const ids = processInfo.map((p) => p.id);
  if (process.platform === "win32") {
    const command = `Get-Process -Id ${ids.join()} | ForEach-Object { "$($_.PrivateMemorySize64) $($_.WorkingSet64)" }`;
    const lines = execFileSync("powershell", ["-NoProfile", "-Command", command], { encoding: "utf8" });
    const rows = lines.trim().split(/\r?\n/).map((line) => line.split(" ").map(Number) as [number, number]);
    return { own: rows.reduce((s, r) => s + r[0], 0), all: rows.reduce((s, r) => s + r[1], 0) };
  }
  let [own, all] = [0, 0];
  for (const id of ids) {
    const text = readFileSync(`/proc/${id}/smaps_rollup`, "utf8");
    const kilobytes = (name: string) => Number(new RegExp(`^${name}:\\s+(\\d+)`, "m").exec(text)![1]);
    own += (kilobytes("Private_Clean") + kilobytes("Private_Dirty")) * 1024;
    all += kilobytes("Rss") * 1024;
  }
  return { own, all };
}

/** Starts a program, and times it from that moment until its first content is on the screen. */
async function measure(name: string, program: string, args: string[], use: (page: Page) => Promise<void>) {
  const startups: number[] = [];
  let used = { own: 0, all: 0 };
  for (let run = 0; run < RUNS; run += 1) {
    const profile = mkdtempSync(join(tmpdir(), "prometheus-measure-"));
    const port = await freePort();
    const started = Date.now();
    const child = spawn(
      program,
      [`--remote-debugging-port=${port}`, `--user-data-dir=${profile}`, "--no-first-run", "--no-default-browser-check", ...args],
      { stdio: "ignore" },
    );
    const browser = await connect(port);
    let page: Page | undefined;
    for (let i = 0; i < 200 && !page; i += 1) {
      page = browser.contexts()[0]!.pages().find((p) => /^(app:|http:\/\/localhost)/.test(p.url()));
      if (!page) await wait(50);
    }
    if (!page) throw new Error(`${name} opened no page.`);
    const painted = await page.evaluate(async () => {
      const seen = () => performance.getEntriesByName("first-contentful-paint")[0];
      while (!seen()) await new Promise((resolve) => setTimeout(resolve, 20));
      return performance.timeOrigin + seen()!.startTime;
    });
    startups.push(Math.round(painted - started));
    if (run === RUNS - 1) {
      await use(page);
      await page.locator(".board canvas").waitFor();
      await wait(5000);
      used = await memory(browser);
    }
    const session = await browser.newBrowserCDPSession();
    const ended = new Promise((resolve) => child.once("exit", resolve));
    await session.send("Browser.close").catch(() => {});
    await Promise.race([ended, wait(5000)]);
    child.kill();
    await wait(500);
    rmSync(profile, { recursive: true, force: true, maxRetries: 10, retryDelay: 200 });
  }
  console.log(`${name}
  startup: ${middle(startups)} ms, the middle of ${startups.join(", ")}
  memory with a map open: ${MB(used.own)} of its own, ${MB(used.all)} counting shared memory in every process`);
}

const start = (button: string) => (page: Page) =>
  page.getByRole("button", { name: button, exact: true }).click();

const packages = join(out, "packages");
for (const folder of existsSync(packages) ? readdirSync(packages) : []) {
  const name = /^prometheus-[a-z]+/.exec(folder)![0];
  const path = join(packages, folder);
  const archive = join(out, `${folder}.tar.gz`);
  execFileSync("tar", ["-czf", `${folder}.tar.gz`, "-C", "packages", folder], { cwd: out });
  console.log(`${folder}\n  size: ${MB(sizeOf(path))}, or ${MB(statSync(archive).size)} as .tar.gz. The app itself is ${MB(statSync(join(path, "resources", "app.asar")).size)}`);
  rmSync(archive);
  const program = join(path, process.platform === "win32" ? `${name}.exe` : name);
  await measure(name, program, [], start(name.endsWith("editor") ? "Start from the reference battle" : "Play"));
}

const web = join(out, "web");
if (existsSync(web)) {
  const files = filesIn(web).filter((f) => !/[\\/]check[.-][^\\/]*$/.test(f));
  const sent = files.reduce((sum, f) => sum + (f.endsWith(".png") ? statSync(f).size : gzipSync(readFileSync(f)).length), 0);
  const total = files.reduce((sum, f) => sum + statSync(f).size, 0);
  console.log(`browser player\n  download: ${MB(sent)} compressed, ${MB(total)} as stored, in ${files.length} files`);
  const programs = [process.env["ProgramFiles"], process.env["ProgramFiles(x86)"]].filter((p) => p !== undefined);
  const places: Record<string, string[]> = {
    chrome: [...programs.map((p) => join(p, "Google/Chrome/Application/chrome.exe")), "/usr/bin/google-chrome"],
    msedge: [...programs.map((p) => join(p, "Microsoft/Edge/Application/msedge.exe")), "/usr/bin/microsoft-edge"],
  };
  const program = (places[values.browser] ?? [values.browser]).find((path) => existsSync(path));
  if (program) {
    const server = webServer();
    await new Promise<void>((resolve) => server.listen(0, "127.0.0.1", resolve));
    const address = `http://localhost:${(server.address() as AddressInfo).port}/`;
    await measure(`browser player in ${values.browser}`, program, [address], start("Play"));
    server.closeAllConnections();
    server.close();
  } else console.log(`  ${values.browser} is not installed, so startup and memory were not measured.`);
}
