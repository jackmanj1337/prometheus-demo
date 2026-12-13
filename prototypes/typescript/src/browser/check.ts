/** A page for testers. It shows whether this browser's engine gives the expected logs. */
import scriptsText from "@shared/action-scripts.json?raw";
import packText from "@shared/reference-battle.json?raw";
import { readPack } from "../pack/index.ts";
import { parseScripts } from "../play/scripts.ts";
import { runScript } from "../simulation/index.ts";

const expected = import.meta.glob<unknown>("@shared/expected/*.json", { eager: true, import: "default" });

/** The same values whatever the order of the keys. List order still matters. */
const canonical = (value: unknown): string =>
  JSON.stringify(value, (_key, v: unknown) =>
    typeof v === "object" && v !== null && !Array.isArray(v)
      ? Object.fromEntries(Object.entries(v).sort(([a], [b]) => (a < b ? -1 : 1)))
      : v,
  );

const pack = readPack(packText);
if (!pack.opens) throw new Error("The reference battle cannot open.");
const scripts = parseScripts(JSON.parse(scriptsText));
const list = document.getElementById("results")!;
let matches = 0;
for (const script of scripts) {
  const [, wanted] = Object.entries(expected).find(([path]) => path.endsWith(`/${script.id}.json`)) ?? [];
  const same = canonical(runScript(pack.pack, script)) === canonical(wanted);
  if (same) matches += 1;
  const item = document.createElement("li");
  item.textContent = `${script.id}: ${same ? "matches" : "DIFFERENT"}`;
  if (!same) item.className = "bad";
  list.append(item);
}
document.getElementById("summary")!.textContent = `${matches} of ${scripts.length} logs match.`;
