import { readFileSync } from "node:fs";
import { startBattle, type Battle, type Pack, type Setup } from "../src/simulation/index.ts";

const shared = new URL("../../../milestone-0/", import.meta.url);

export const readShared = (name: string): unknown =>
  JSON.parse(readFileSync(new URL(name, shared), "utf8"));

export const reference = readShared("reference-battle.json") as Pack;

export const battleWith = (setup: Setup = {}, seed = 1, pack = reference): Battle =>
  startBattle(pack, seed, setup);

/** A copy of the reference pack with some units' values changed. */
export function packWith(
  units: Record<string, Partial<Pack["units"][number]>>,
  change: Partial<Pack> = {},
): Pack {
  return {
    ...reference,
    units: reference.units.map((u) => ({ ...u, ...units[u.id] })),
    ...change,
  };
}
