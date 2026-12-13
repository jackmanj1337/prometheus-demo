import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdtempSync, readFileSync, readdirSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { after, test } from "node:test";
import { fileURLToPath } from "node:url";
import { parseScripts } from "../src/runner/scripts.ts";

const path = (relative: string) => fileURLToPath(new URL(relative, import.meta.url));
const runner = path("../src/runner/main.ts");
const pack = path("../../../milestone-0/reference-battle.json");
const folder = mkdtempSync(join(tmpdir(), "prometheus-"));
after(() => rmSync(folder, { recursive: true, force: true }));

const run = (...args: string[]) =>
  spawnSync(process.execPath, [runner, ...args], { encoding: "utf8" });
function scriptsFile(name: string, content: unknown): string {
  const file = join(folder, name);
  writeFileSync(file, JSON.stringify(content));
  return file;
}

test("writes one log per script in the shared form", () => {
  const scripts = scriptsFile("good.json", [
    { id: "one", seed: 5, actions: [{ unit: "lancer", to: [4, 4], do: "wait" }] },
    { id: "two", seed: 5, setup: { turn: 8 }, actions: [] },
  ]);
  const out = join(folder, "new", "logs");
  const result = run(pack, scripts, out);
  assert.equal(result.status, 0, result.stderr);
  assert.deepEqual(readdirSync(out).sort(), ["one.json", "two.json"]);
  assert.deepEqual(JSON.parse(readFileSync(join(out, "one.json"), "utf8")), {
    rejected: [{ action: 0, reason: "not_your_unit" }],
    result: null,
    log: [
      { event: "battle_start", seed: 5, turn: 1 },
      { event: "phase_start", turn: 1, faction: "player" },
    ],
  });
});

test("exits with an error when a script cannot run, but still runs the others", () => {
  const scripts = scriptsFile("partly.json", [
    { id: "bad", seed: 1, setup: { remove: ["nobody"] }, actions: [] },
    { id: "good", seed: 1, actions: [] },
  ]);
  const out = join(folder, "partly");
  const result = run(pack, scripts, out);
  assert.equal(result.status, 1);
  assert.match(result.stderr, /^bad: Setup names an unknown unit: nobody/);
  assert.deepEqual(readdirSync(out), ["good.json"]);
});

test("refuses missing arguments and unreadable files", () => {
  assert.equal(run(pack).status, 2);
  const missing = run(pack, join(folder, "absent.json"), folder);
  assert.equal(missing.status, 1);
  assert.match(missing.stderr, /^Cannot read/);
});

test("refuses malformed scripts with the place to look", () => {
  const script = (change: object) => [{ id: "x", seed: 1, actions: [], ...change }];
  assert.throws(() => parseScripts(script({ seed: 1.5 })), /scripts\/0\/seed/);
  assert.throws(() => parseScripts(script({ id: "../x" })), /file name/);
  assert.throws(() => parseScripts(script({ setpu: {} })), /unknown field: setpu/);
  assert.throws(() => parseScripts(script({ actions: [{ do: "dance" }] })), /actions\/0\/do/);
  assert.throws(() => parseScripts([...script({}), ...script({ id: "X" })]), /Two scripts/);
});
