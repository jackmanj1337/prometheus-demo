/** A skin file. It names images and colours only, and the simulation never sees it. */
export interface Skin {
  readonly format_version: 1;
  readonly name: string;
  readonly tile_size: number;
  readonly unit_frame: {
    readonly width: number;
    readonly height: number;
    /** Line of the frame that sits on the bottom edge of the tile. */
    readonly ground_line: number;
    readonly rows: readonly string[];
  };
  /** Terrain type to image. */
  readonly terrain: Readonly<Record<string, string>>;
  readonly objective: string;
  /** Faction to ring colour. */
  readonly team_rings: Readonly<Record<string, string>>;
  readonly sprites: Readonly<Record<string, string>>;
}

const isObject = (value: unknown): value is Record<string, unknown> =>
  typeof value === "object" && value !== null && !Array.isArray(value);

const isTextMap = (value: unknown): boolean =>
  isObject(value) && Object.values(value).every((v) => typeof v === "string");

const isSize = (value: unknown): boolean => Number.isSafeInteger(value) && (value as number) > 0;

/** Refuses a file that could not be drawn. A missing name or image only means a placeholder. */
export function readSkin(source: string): Skin {
  const skin: unknown = JSON.parse(source);
  const frame = isObject(skin) ? skin["unit_frame"] : null;
  const fits =
    isObject(skin) &&
    skin["format_version"] === 1 &&
    typeof skin["name"] === "string" &&
    typeof skin["objective"] === "string" &&
    isSize(skin["tile_size"]) &&
    ["terrain", "team_rings", "sprites"].every((key) => isTextMap(skin[key])) &&
    isObject(frame) &&
    ["width", "height", "ground_line"].every((key) => isSize(frame[key])) &&
    Array.isArray(frame["rows"]);
  if (!fits) throw new Error("This is not a skin file this version can use.");
  return skin as unknown as Skin;
}

/** The value for a name, ignoring properties every object has. */
export const lookUp = (map: Readonly<Record<string, string>>, name: string): string | null =>
  Object.hasOwn(map, name) ? map[name]! : null;

export const imagesIn = (skin: Skin): string[] => [
  ...new Set([...Object.values(skin.terrain), skin.objective, ...Object.values(skin.sprites)]),
];
