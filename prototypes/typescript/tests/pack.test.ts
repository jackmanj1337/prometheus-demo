import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import { fileURLToPath } from "node:url";
import { parsePointer, pointer, readPack, writePack } from "../src/pack/index.ts";
import { packWith, readShared, reference } from "./helpers.ts";

interface Expected {
  readonly opens_for_editing: boolean;
  readonly problems: readonly { readonly code: string; readonly at: string }[];
}
const expected = readShared("broken-packs/expected.json") as Record<string, Expected>;
const brokenFile = (name: string) =>
  fileURLToPath(new URL(`../../../milestone-0/broken-packs/${name}`, import.meta.url));

/** Reads a changed copy of the reference pack. */
function read(change: (pack: any) => void) {
  const pack = structuredClone(reference);
  change(pack);
  const { opens, problems } = readPack(JSON.stringify(pack));
  return { opens, problems: problems.map((p) => `${p.code} ${p.at}`) };
}
const refused = (problem: string) => ({ opens: false, problems: [problem] });

test("every broken pack gives its expected problems", () => {
  assert.equal(Object.keys(expected).length, 14);
  for (const [name, { opens_for_editing, problems }] of Object.entries(expected)) {
    const result = readPack(readFileSync(brokenFile(name), "utf8"));
    assert.equal(result.opens, opens_for_editing, name);
    assert.deepEqual(result.problems, problems, name);
  }
});

test("the command prints the same answers and exits with 1 for a problem", () => {
  const run = (path: string) =>
    spawnSync(process.execPath, ["src/validator/main.ts", path], {
      cwd: fileURLToPath(new URL("..", import.meta.url)),
      encoding: "utf8",
    });
  const bad = run(brokenFile("unit_on_wall.json"));
  assert.deepEqual(JSON.parse(bad.stdout), expected["unit_on_wall.json"]);
  assert.equal(bad.status, 1);
  const good = run(brokenFile("../reference-battle.json"));
  assert.deepEqual(JSON.parse(good.stdout), { opens_for_editing: true, problems: [] });
  assert.equal(good.status, 0);
  const missing = run("no-such-file.json");
  assert.equal(missing.status, 2);
  assert.equal(missing.stdout, "");
});

test("text that is not a pack is refused", () => {
  assert.deepEqual(readPack("{").problems, [{ code: "invalid_json", at: "" }]);
  for (const text of ["null", "[]", "3"])
    assert.deepEqual(readPack(text).problems, [{ code: "wrong_type", at: "" }], text);
  assert.deepEqual(readPack("{}").problems, [{ code: "unknown_version", at: "/format_version" }]);
});

test("the version is checked before anything else", () => {
  assert.deepEqual(
    read((p) => {
      p.format_version = "1";
      delete p.name;
      p.units[0].hp = "x";
    }),
    refused("unknown_version /format_version"),
  );
});

test("fields, types and choices are checked at every depth", () => {
  const cases: [(p: any) => void, string][] = [
    [(p) => (p.extra = 1), "unknown_field /extra"],
    [(p) => delete p.grid, "missing_field /grid"],
    [(p) => (p.objectives.allies.victory[0].extra = 1), "unknown_field /objectives/allies/victory/0/extra"],
    [(p) => delete p.objectives.allies.defeat[1].turns, "missing_field /objectives/allies/defeat/1/turns"],
    [(p) => delete p.objectives.allies.defeat, "missing_field /objectives/allies/defeat"],
    [(p) => delete p.objectives.allies.defeat[1].type, "missing_field /objectives/allies/defeat/1/type"],
    [(p) => (p.units[2].hp = 6.5), "wrong_type /units/2/hp"],
    [(p) => (p.units[2].hp = 2 ** 60), "wrong_type /units/2/hp"],
    [(p) => (p.units[2].hp = null), "wrong_type /units/2/hp"],
    [(p) => (p.units[2].can_seize = 1), "wrong_type /units/2/can_seize"],
    [(p) => (p.units[2].tile = [1]), "wrong_type /units/2/tile"],
    [(p) => (p.units[2].tile = [1, 2, 3]), "wrong_type /units/2/tile"],
    [(p) => (p.units[2].tile = [1, "2"]), "wrong_type /units/2/tile/1"],
    [(p) => (p.units = {}), "wrong_type /units"],
    [(p) => (p.weapons = []), "wrong_type /weapons"],
    [(p) => (p.weapons.lance.range = 1), "wrong_type /weapons/lance/range"],
    [(p) => (p.terrain["."].cost = "1"), "wrong_type /terrain/./cost"],
    [(p) => (p.grid[2] = 5), "wrong_type /grid/2"],
    [(p) => (p.grid = []), "uneven_grid /grid"],
    [(p) => (p.grid = ["", ""]), "uneven_grid /grid/0"],
    [(p) => (p.grid[4] = ".F..x..."), "unknown_reference /grid/4"],
    [(p) => (p.weapons.bow.attack = "luk"), "unknown_reference /weapons/bow/attack"],
    [(p) => (p.weapons.bow.defense = "str"), "unknown_reference /weapons/bow/defense"],
    [(p) => (p.factions[1].controller = "network"), "unknown_reference /factions/1/controller"],
    [(p) => (p.interactions[1].against = "axe"), "unknown_reference /interactions/1/against"],
    [(p) => (p.units[5].faction = "nobody"), "unknown_reference /units/5/faction"],
    [(p) => (p.units[5].weapon = "toString"), "unknown_reference /units/5/weapon"],
    [(p) => (p.objectives.allies.victory[0] = { type: "rout" }), "unknown_reference /objectives/allies/victory/0/type"],
    [(p) => (p.objectives.allies.defeat[0].type = "seize"), "unknown_reference /objectives/allies/defeat/0/type"],
    [(p) => (p.objectives.nobody = { victory: [], defeat: [] }), "unknown_reference /objectives/nobody"],
    [(p) => (p.factions[1].id = "player"), "unknown_reference /units/3/faction"],
    [(p) => p.factions.push({ ...p.factions[0] }), "duplicate_id /factions/2/id"],
  ];
  for (const [change, problem] of cases) assert.deepEqual(read(change), refused(problem), problem);
});

test("every problem that blocks play is reported together", () => {
  const { opens, problems } = read((p) => {
    p.units[0].can_seize = false;
    p.units[1].tile = [0, 6];
    p.units[2].tile = [0, 6];
    p.units[3].tile = [2, 3];
    p.units[4].tile = [-1, 0];
    p.objectives.allies.victory.push({ type: "seize", tile: [0, 8] });
    p.objectives.allies.defeat[0].unit = "gone";
  });
  assert.equal(opens, true);
  assert.deepEqual(problems.sort(), [
    "invalid_objective_tile /objectives/allies/victory/1/tile",
    "missing_protected_unit /objectives/allies/defeat/0/unit",
    "no_eligible_unit /objectives/allies/victory/0",
    "no_eligible_unit /objectives/allies/victory/1",
    "overlapping_units /units/1/tile",
    "overlapping_units /units/2/tile",
    "unit_on_wall /units/3/tile",
    "unit_outside_map /units/4/tile",
  ]);
});

test("only a person's alliance needs an objective, even with no entry at all", () => {
  assert.deepEqual(read((p) => (p.objectives = {})).problems, [
    "missing_objective /objectives/allies/victory",
  ]);
  assert.deepEqual(read((p) => (p.objectives.foes = { victory: [], defeat: [] })).problems, []);
});

test("a unit that can seize must be on the same side as the objective", () => {
  const { problems } = read((p) => {
    p.units[0].can_seize = false;
    p.units[5].can_seize = true;
  });
  assert.deepEqual(problems, ["no_eligible_unit /objectives/allies/victory/0"]);
});

test("writing and reading keeps every value", () => {
  const odd = packWith({ mage: { name: "Mäge \"二\"" } }, { status: "archived", pack_version: "9" });
  for (const pack of [reference, odd]) {
    const result = readPack(writePack(pack));
    assert.ok(result.opens);
    assert.deepEqual(result.pack, pack);
  }
  assert.doesNotMatch(writePack(reference), /: -?\d+\.\d/);
});

test("locations survive names that contain a slash", () => {
  const path = ["weapons", "a/b~c", "hit"];
  assert.equal(pointer(path), "/weapons/a~1b~0c/hit");
  assert.deepEqual(parsePointer(pointer(path)), path);
});
