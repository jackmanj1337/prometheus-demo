import { getAt, personAlliances, setAt, type Path } from "../pack/index.ts";
import {
  sameTile,
  terrainAt,
  type DefeatRule,
  type Objectives,
  type Pack,
  type PackUnit,
  type SeizeRule,
  type Tile,
} from "../simulation/index.ts";

/** Each edit returns a new pack, or the same one when nothing would change. */

export function setValue(pack: Pack, path: Path, value: unknown): Pack {
  const same = JSON.stringify(getAt(pack, path)) === JSON.stringify(value);
  return same ? pack : setAt(pack, path, value);
}

export function paintTerrain(pack: Pack, tiles: readonly Tile[], symbol: string): Pack {
  return tiles.reduce((current, tile) => {
    const [column, row] = tile;
    if (!terrainAt(current, tile)) return current;
    const line = current.grid[row]!;
    return setValue(current, ["grid", row], line.slice(0, column) + symbol + line.slice(column + 1));
  }, pack);
}

const withUnits = (pack: Pack, units: readonly PackUnit[]): Pack => ({ ...pack, units });

export function moveUnit(pack: Pack, id: string, tile: Tile): Pack {
  const index = pack.units.findIndex((u) => u.id === id);
  return index < 0 ? pack : setValue(pack, ["units", index, "tile"], tile);
}

const PLAIN_STATS = { hp: 20, str: 5, mag: 0, def: 3, res: 1, skl: 5, spd: 5, luk: 1, mov: 4 };

/** Adds a unit like `templateId`, or a plain one when there is nothing to copy. */
export function placeUnit(
  pack: Pack,
  tile: Tile,
  templateId: string | null,
): { readonly pack: Pack; readonly id: string } {
  const template = pack.units.find((u) => u.id === templateId);
  const base = template ?? {
    ...PLAIN_STATS,
    sprite: "unit",
    name: "Unit",
    faction: pack.factions[0]?.id ?? "",
    weapon: Object.keys(pack.weapons)[0] ?? "",
    can_seize: false,
  };
  const stem = (template?.id ?? "unit").replace(/_\d+$/, "");
  let number = 2;
  while (pack.units.some((u) => u.id === `${stem}_${number}`)) number += 1;
  const id = `${stem}_${number}`;
  const name = `${base.name.replace(/ \d+$/, "")} ${number}`;
  return { pack: withUnits(pack, [...pack.units, { ...base, id, name, tile }]), id };
}

export const removeUnit = (pack: Pack, id: string): Pack =>
  withUnits(pack, pack.units.filter((u) => u.id !== id));

const objectivesOf = (pack: Pack, alliance: string): Objectives =>
  Object.hasOwn(pack.objectives, alliance)
    ? pack.objectives[alliance]!
    : { victory: [], defeat: [] };

/** Alliances the objectives panel shows: a person's always, others when they have an entry. */
export const alliancesWithObjectives = (pack: Pack): [string, Objectives][] =>
  [...new Set([...personAlliances(pack), ...Object.keys(pack.objectives)])].map((alliance) => [
    alliance,
    objectivesOf(pack, alliance),
  ]);

function setRules(pack: Pack, alliance: string, change: Partial<Objectives>): Pack {
  const next = { ...objectivesOf(pack, alliance), ...change };
  return { ...pack, objectives: { ...pack.objectives, [alliance]: next } };
}

/** Moves one seize objective, or adds it when the alliance has none at that index. */
export function placeObjective(pack: Pack, alliance: string, index: number, tile: Tile): Pack {
  const { victory } = objectivesOf(pack, alliance);
  const current = victory[index];
  if (current && sameTile(current.tile, tile)) return pack;
  const rule: SeizeRule = { type: "seize", tile };
  return setRules(pack, alliance, {
    victory: current ? victory.map((r, i) => (i === index ? rule : r)) : [...victory, rule],
  });
}

export const addDefeatRule = (pack: Pack, alliance: string, rule: DefeatRule): Pack =>
  setRules(pack, alliance, { defeat: [...objectivesOf(pack, alliance).defeat, rule] });

export const removeRule = (
  pack: Pack,
  alliance: string,
  list: "victory" | "defeat",
  index: number,
): Pack =>
  setRules(pack, alliance, {
    [list]: objectivesOf(pack, alliance)[list].filter((_, i) => i !== index),
  });
