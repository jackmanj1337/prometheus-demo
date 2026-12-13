/** Headless runner: <pack.json> <scripts.json> <output folder> */
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { readPack } from "../pack/index.ts";
import { runScript, type Pack } from "../simulation/index.ts";
import { parseScripts } from "../play/scripts.ts";

function readJson(path: string): unknown {
  try {
    return JSON.parse(readFileSync(path, "utf8"));
  } catch (error) {
    throw new Error(`Cannot read ${path}: ${(error as Error).message}`);
  }
}

/** Scripts may start from any state, so only problems that stop a pack opening matter here. */
function loadPack(path: string): Pack {
  const result = readPack(readFileSync(path, "utf8"));
  if (result.opens) return result.pack;
  const [{ code, at }] = result.problems;
  throw new Error(`${path}: ${code}${at && ` at ${at}`}`);
}

function main(args: string[]): number {
  const [packPath, scriptsPath, folder] = args;
  if (!packPath || !scriptsPath || !folder || args.length !== 3) {
    console.error("Usage: <runner> <pack.json> <scripts.json> <output folder>");
    return 2;
  }
  const pack = loadPack(packPath);
  const scripts = parseScripts(readJson(scriptsPath));
  mkdirSync(folder, { recursive: true });
  let failed = 0;
  for (const script of scripts) {
    try {
      const log = runScript(pack, script);
      writeFileSync(join(folder, `${script.id}.json`), `${JSON.stringify(log, null, 1)}\n`);
    } catch (error) {
      failed += 1;
      console.error(`${script.id}: ${(error as Error).message}`);
    }
  }
  console.log(`${scripts.length - failed} of ${scripts.length} scripts ran.`);
  return failed > 0 ? 1 : 0;
}

try {
  process.exitCode = main(process.argv.slice(2));
} catch (error) {
  console.error((error as Error).message);
  process.exitCode = 1;
}
