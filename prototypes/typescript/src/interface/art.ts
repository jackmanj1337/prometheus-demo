import { Assets, Rectangle, Texture } from "pixi.js";
import type { Pack } from "../simulation/index.ts";
import { imagesIn, lookUp, readSkin, type Skin } from "../skin/skin.ts";

/** A loaded skin. A null texture means the board draws a placeholder. */
export interface Art {
  readonly skin: Skin;
  readonly terrain: (type: string) => Texture | null;
  readonly objective: Texture | null;
  readonly sprite: (name: string) => Texture | null;
  readonly ring: (faction: string) => string | null;
  /** Images the skin names that would not load, or are too small to use. */
  readonly missing: readonly string[];
}

async function loadImage(image: string): Promise<Texture | null> {
  try {
    const texture = await Assets.load<Texture>(new URL(`art/${image}`, document.baseURI).href);
    texture.source.scaleMode = "nearest";
    return texture;
  } catch {
    return null;
  }
}

export async function loadArt(file: string): Promise<Art> {
  const response = await fetch(`art/${file}`);
  if (!response.ok) throw new Error(`${file} was not found.`);
  const skin = readSkin(await response.text());
  const names = imagesIn(skin);
  const images = new Map<string, Texture>();
  for (const [i, texture] of (await Promise.all(names.map(loadImage))).entries())
    if (texture) images.set(names[i]!, texture);

  const { width, height, rows } = skin.unit_frame;
  const top = Math.max(0, rows.indexOf("down")) * height;
  const frames = new Map<string, Texture>();
  for (const name of Object.values(skin.sprites)) {
    const sheet = images.get(name);
    if (sheet && sheet.width >= width && sheet.height >= top + height)
      frames.set(
        name,
        new Texture({ source: sheet.source, frame: new Rectangle(0, top, width, height) }),
      );
  }
  const sprites = new Set(Object.values(skin.sprites));
  return {
    skin,
    terrain: (type) => images.get(lookUp(skin.terrain, type) ?? "") ?? null,
    objective: images.get(skin.objective) ?? null,
    sprite: (name) => frames.get(lookUp(skin.sprites, name) ?? "") ?? null,
    ring: (faction) => lookUp(skin.team_rings, faction),
    missing: names.filter((name) => !images.has(name) || (sprites.has(name) && !frames.has(name))),
  };
}

/** Plain messages about everything in a pack that the skin cannot show. */
export function artWarnings({ skin, missing }: Art, pack: Pack): string[] {
  const unnamed = (
    kind: string,
    names: readonly string[],
    map: Readonly<Record<string, string>>,
  ) =>
    [...new Set(names)]
      .filter((name) => lookUp(map, name) === null)
      .map((name) => `This skin has no ${kind} for “${name}”.`);
  return [
    ...missing.map((image) => `Image not found: ${image}.`),
    ...unnamed("terrain image", Object.values(pack.terrain).map((t) => t.id), skin.terrain),
    ...unnamed("unit image", pack.units.map((u) => u.sprite), skin.sprites),
    ...unnamed("team colour", pack.factions.map((f) => f.id), skin.team_rings),
  ];
}
