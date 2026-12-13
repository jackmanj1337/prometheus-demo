/** Type checks, tests, runs every script twice, and compares the logs with the expected ones. */
import { spawnSync } from "node:child_process";
import { mkdtempSync, readFileSync, readdirSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { fileURLToPath } from "node:url";

const root = fileURLToPath(new URL("..", import.meta.url));
const shared = fileURLToPath(new URL("../../../milestone-0/", import.meta.url));
const demo = fileURLToPath(new URL("../../../tools/demo.py", import.meta.url));

function step(name: string, command: string, args: string[]): void {
  console.log(`\n== ${name}`);
  const { status, error } = spawnSync(command, args, { cwd: root, stdio: "inherit" });
  if (status !== 0) throw new Error(`${name} failed${error ? `: ${error.message}` : ""}`);
}

function findPython(): string {
  const candidates = process.env["PYTHON"] ? [process.env["PYTHON"]] : ["python3", "python", "py"];
  const works = (name: string) =>
    spawnSync(name, ["-c", "import sys; sys.exit(sys.version_info < (3, 10))"]).status === 0;
  const found = candidates.find(works);
  if (!found) throw new Error("Python 3.10 or newer is needed. Set PYTHON to its full path.");
  return found;
}

function compareFolders(first: string, second: string): void {
  const names = readdirSync(first).sort();
  if (names.length === 0 || names.join() !== readdirSync(second).sort().join())
    throw new Error("The two runs wrote different files");
  for (const name of names)
    if (!readFileSync(join(first, name)).equals(readFileSync(join(second, name))))
      throw new Error(`The two runs differ: ${name}`);
  console.log(`${names.length} logs are byte for byte the same in both runs.`);
}

const temporary = mkdtempSync(join(tmpdir(), "prometheus-check-"));
try {
  const python = findPython();
  const node = process.execPath;
  const tsc = join(root, "node_modules", "typescript", "bin", "tsc");
  step("Frozen files", python, [demo, "setup"]);
  step("Types", node, [tsc, "-p", "."]);
  step("Simulation stands alone", node, [tsc, "-p", "src/simulation"]);
  step("Pack, editing and play stand alone", node, [tsc, "-p", "src/pack"]);
  step("Interface types", node, [tsc, "-p", "src/interface"]);
  step("Browser types", node, [tsc, "-p", "src/browser"]);
  step("Interface test types", node, [tsc, "-p", "tests/interface"]);
  step("List of dependencies", node, ["scripts/licences.ts", "--check"]);
  step("Tests", node, ["--test", "tests/*.test.ts"]);
  const folders = ["first", "second"].map((name) => join(temporary, name)) as [string, string];
  for (const [i, folder] of folders.entries())
    step(`Scripts, run ${i + 1}`, node, [
      "src/runner/main.ts", join(shared, "reference-battle.json"), join(shared, "action-scripts.json"), folder,
    ]);
  console.log("\n== Repeated runs");
  compareFolders(...folders);
  step("Expected logs", python, [demo, "compare", folders[0]]);
  console.log("\nEverything passed.");
} catch (error) {
  console.error(`\nFAILED: ${(error as Error).message}`);
  process.exitCode = 1;
} finally {
  rmSync(temporary, { recursive: true, force: true });
}
