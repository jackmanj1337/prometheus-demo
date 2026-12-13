/** Headless pack check: <pack.json>. Prints problems as JSON. */
import { readFileSync } from "node:fs";
import { readPack } from "../pack/index.ts";

const [path, ...extra] = process.argv.slice(2);
if (!path || extra.length > 0) {
  console.error("Usage: <validator> <pack.json>");
  process.exitCode = 2;
} else {
  try {
    const { opens, problems } = readPack(readFileSync(path, "utf8"));
    console.log(JSON.stringify({ opens_for_editing: opens, problems }, null, 1));
    process.exitCode = problems.length > 0 ? 1 : 0;
  } catch (error) {
    console.error(`Cannot read ${path}: ${(error as Error).message}`);
    process.exitCode = 2;
  }
}
