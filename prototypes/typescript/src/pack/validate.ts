import { sameTile, terrainAt, type Pack, type Tile } from "../simulation/index.ts";
import { PACK, type Spec } from "./format.ts";
import { pointer, type Path } from "./path.ts";

/** Any one of these means the file cannot open. */
export type OpeningCode =
  | "invalid_json"
  | "unknown_version"
  | "unknown_field"
  | "missing_field"
  | "wrong_type"
  | "uneven_grid"
  | "unknown_reference"
  | "duplicate_id";

/** These open for editing but block play. */
export type PlayCode =
  | "missing_objective"
  | "no_eligible_unit"
  | "invalid_objective_tile"
  | "missing_protected_unit"
  | "unit_outside_map"
  | "unit_on_wall"
  | "overlapping_units";

export interface Problem<Code extends string = OpeningCode | PlayCode> {
  readonly code: Code;
  readonly at: string;
}

export type ReadResult =
  | { readonly opens: true; readonly pack: Pack; readonly problems: readonly Problem<PlayCode>[] }
  | { readonly opens: false; readonly problems: readonly [Problem<OpeningCode>] };

/** Read a pack file's text. A pack that opens comes with everything that blocks play. */
export function readPack(source: string): ReadResult {
  let data: unknown;
  try {
    data = JSON.parse(source.replace(/^﻿/, ""));
  } catch {
    return { opens: false, problems: [{ code: "invalid_json", at: "" }] };
  }
  const problem = openingProblem(data);
  if (problem) return { opens: false, problems: [problem] };
  const pack = data as Pack;
  return { opens: true, pack, problems: playProblems(pack) };
}

/** Spacing differs from the original file, but every value is kept. */
export const writePack = (pack: Pack): string => `${JSON.stringify(pack, null, 2)}\n`;

/** The first reason a pack cannot open, checked in the order the specification lists them. */
export function openingProblem(data: unknown): Problem<OpeningCode> | null {
  if (isObject(data) && data["format_version"] !== 1)
    return { code: "unknown_version", at: "/format_version" };
  const [misfit] = formatProblems(PACK, data, [], null);
  if (misfit) return misfit;
  const pack = data as Pack;
  return unevenGrid(pack) ?? unknownReference(pack) ?? duplicateId(pack);
}

const isObject = (value: unknown): value is Record<string, unknown> =>
  typeof value === "object" && value !== null && !Array.isArray(value);

interface Names {
  readonly weapons: ReadonlySet<string>;
  readonly factions: ReadonlySet<string>;
  readonly alliances: ReadonlySet<string>;
}

/**
 * Walks the format and the data together. Without `names` it checks fields and
 * types. With them it checks names and fixed choices, on data already known to fit.
 */
function* formatProblems(
  spec: Spec,
  value: unknown,
  path: Path,
  names: Names | null,
): Generator<Problem<OpeningCode>> {
  const problem = (code: OpeningCode, at: Path = path) => ({ code, at: pointer(at) });
  const isText = typeof value === "string";

  switch (spec.kind) {
    case "whole":
      if (!Number.isSafeInteger(value)) yield problem("wrong_type");
      return;
    case "whole_or_null":
      if (value !== null && !Number.isSafeInteger(value)) yield problem("wrong_type");
      return;
    case "text":
      if (!isText) yield problem("wrong_type");
      return;
    case "flag":
      if (typeof value !== "boolean") yield problem("wrong_type");
      return;
    case "choice":
      if (!isText) yield problem("wrong_type");
      else if (names && !spec.options.includes(value)) yield problem("unknown_reference");
      return;
    case "reference":
      if (!isText) yield problem("wrong_type");
      else if (names && !names[spec.to].has(value)) yield problem("unknown_reference");
      return;
    case "pair":
      if (!Array.isArray(value) || value.length !== 2) yield problem("wrong_type");
      else for (const i of [0, 1]) yield* formatProblems({ kind: "whole" }, value[i], [...path, i], names);
      return;
    case "list":
      if (!Array.isArray(value)) yield problem("wrong_type");
      else for (const [i, item] of value.entries()) yield* formatProblems(spec.of, item, [...path, i], names);
      return;
    case "record":
      if (!isObject(value)) return yield problem("wrong_type");
      for (const [key, item] of Object.entries(value)) {
        if (spec.keys && names && !names[spec.keys].has(key))
          yield problem("unknown_reference", [...path, key]);
        yield* formatProblems(spec.of, item, [...path, key], names);
      }
      return;
    case "rule": {
      // An unlisted type is an unknown name, so its other fields cannot be judged.
      if (!isObject(value)) return yield problem("wrong_type");
      if (!Object.hasOwn(value, "type")) return yield problem("missing_field", [...path, "type"]);
      const type = value["type"];
      if (typeof type !== "string") return yield problem("wrong_type", [...path, "type"]);
      if (Object.hasOwn(spec.types, type)) yield* formatProblems(spec.types[type]!, value, path, names);
      else if (names) yield problem("unknown_reference", [...path, "type"]);
      return;
    }
    case "object":
      if (!isObject(value)) return yield problem("wrong_type");
      for (const key of Object.keys(value))
        if (!Object.hasOwn(spec.fields, key)) yield problem("unknown_field", [...path, key]);
      for (const [key, field] of Object.entries(spec.fields))
        if (!Object.hasOwn(value, key)) yield problem("missing_field", [...path, key]);
        else yield* formatProblems(field, value[key], [...path, key], names);
  }
}

function unevenGrid({ grid }: Pack): Problem<OpeningCode> | null {
  if (grid.length === 0) return { code: "uneven_grid", at: "/grid" };
  const row = grid.findIndex((r) => r.length === 0 || r.length !== grid[0]!.length);
  return row < 0 ? null : { code: "uneven_grid", at: pointer(["grid", row]) };
}

function unknownReference(pack: Pack): Problem<OpeningCode> | null {
  const row = pack.grid.findIndex((r) => r.split("").some((s) => !Object.hasOwn(pack.terrain, s)));
  if (row >= 0) return { code: "unknown_reference", at: pointer(["grid", row]) };
  const names = {
    weapons: new Set(Object.keys(pack.weapons)),
    factions: new Set(pack.factions.map((f) => f.id)),
    alliances: new Set(pack.factions.map((f) => f.alliance)),
  };
  const [problem] = formatProblems(PACK, pack, [], names);
  return problem ?? null;
}

function duplicateId(pack: Pack): Problem<OpeningCode> | null {
  for (const list of ["factions", "units"] as const) {
    const ids = pack[list].map((item) => item.id);
    const repeat = ids.findIndex((id, i) => ids.indexOf(id) < i);
    if (repeat >= 0) return { code: "duplicate_id", at: pointer([list, repeat, "id"]) };
  }
  return null;
}

/** Alliances with a faction that a person controls. */
export const personAlliances = (pack: Pack): string[] => [
  ...new Set(pack.factions.filter((f) => f.controller === "person").map((f) => f.alliance)),
];

/** Everything that stops an opened pack from being played. */
export function playProblems(pack: Pack): Problem<PlayCode>[] {
  const problems: Problem<PlayCode>[] = [];
  const report = (code: PlayCode, ...path: Path) => problems.push({ code, at: pointer(path) });
  const isWall = (tile: Tile) => terrainAt(pack, tile)?.cost === null;

  for (const alliance of personAlliances(pack)) {
    const members = pack.factions.filter((f) => f.alliance === alliance).map((f) => f.id);
    const eligible = pack.units.some((u) => u.can_seize && members.includes(u.faction));
    // Own entries only, because an alliance may share a name with a built-in property.
    const rules = Object.hasOwn(pack.objectives, alliance) ? pack.objectives[alliance]!.victory : [];
    if (rules.length === 0) report("missing_objective", "objectives", alliance, "victory");
    if (!eligible)
      for (const i of rules.keys()) report("no_eligible_unit", "objectives", alliance, "victory", i);
  }
  for (const [alliance, { victory, defeat }] of Object.entries(pack.objectives)) {
    for (const [i, rule] of victory.entries())
      if (!terrainAt(pack, rule.tile) || isWall(rule.tile))
        report("invalid_objective_tile", "objectives", alliance, "victory", i, "tile");
    for (const [i, rule] of defeat.entries())
      if (rule.type === "protect" && !pack.units.some((u) => u.id === rule.unit))
        report("missing_protected_unit", "objectives", alliance, "defeat", i, "unit");
  }
  for (const [i, unit] of pack.units.entries()) {
    if (!terrainAt(pack, unit.tile)) report("unit_outside_map", "units", i, "tile");
    if (isWall(unit.tile)) report("unit_on_wall", "units", i, "tile");
    if (pack.units.slice(0, i).some((u) => sameTile(u.tile, unit.tile)))
      report("overlapping_units", "units", i, "tile");
  }
  return problems;
}

const MESSAGES: Readonly<Record<OpeningCode | PlayCode, string>> = {
  invalid_json: "This file is not valid JSON.",
  unknown_version: "This file uses a pack format this editor does not know.",
  unknown_field: "The pack format has no such field.",
  missing_field: "A required field is missing.",
  wrong_type: "This has the wrong kind of value.",
  uneven_grid: "Map rows must have the same length and cannot be empty.",
  unknown_reference: "This name or symbol is not defined.",
  duplicate_id: "Another entry already uses this ID.",
  missing_objective: "The player's alliance needs a seize objective.",
  no_eligible_unit: "Nobody can seize this. Turn on “Can seize” for a unit in this alliance.",
  invalid_objective_tile: "The objective must be on the map and not on a wall.",
  missing_protected_unit: "The unit to protect is not in this pack.",
  unit_outside_map: "This unit is off the map.",
  unit_on_wall: "This unit is on a wall.",
  overlapping_units: "Another unit is already on this tile.",
};

export const messageFor = (problem: Problem): string => MESSAGES[problem.code];
