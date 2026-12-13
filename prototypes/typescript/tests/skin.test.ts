import assert from "node:assert/strict";
import { existsSync, readFileSync } from "node:fs";
import { test } from "node:test";
import { imagesIn, lookUp, readSkin } from "../src/skin/skin.ts";

const art = new URL("../../../milestone-0/art/", import.meta.url);
const load = (name: string) => readSkin(readFileSync(new URL(name, art), "utf8"));

test("the supplied skins read, and only the test skin lacks an image", () => {
  const missing = ["skin-default.json", "skin-alternate.json", "skin-missing-image.json"].map((name) =>
    imagesIn(load(name)).filter((image) => !existsSync(new URL(image, art))),
  );
  assert.deepEqual(missing, [[], [], ["units/does_not_exist.png"]]);
});

test("a file that is not a skin is refused", () => {
  for (const text of ["{", "null", "{}", '{"format_version":1,"name":"x"}']) assert.throws(() => readSkin(text));
});

test("a name the skin lacks is missing, even one every object has", () => {
  const { sprites } = load("skin-default.json");
  assert.equal(lookUp(sprites, "captain"), "units/knight__cyan.png");
  assert.equal(lookUp(sprites, "constructor"), null);
});
