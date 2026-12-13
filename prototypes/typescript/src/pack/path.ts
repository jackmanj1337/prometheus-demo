/** A place in a pack, such as ["units", 3, "tile"]. Written out, that is /units/3/tile. */
export type Path = readonly (string | number)[];

const escape = (part: string | number): string =>
  String(part).replaceAll("~", "~0").replaceAll("/", "~1");

/** JSON Pointer form, so a name containing a slash stays one step. */
export const pointer = (path: Path): string => path.map((part) => `/${escape(part)}`).join("");

export const parsePointer = (at: string): string[] =>
  at.split("/").slice(1).map((part) => part.replaceAll("~1", "/").replaceAll("~0", "~"));

export function getAt(value: unknown, path: Path): unknown {
  return path.reduce<unknown>((current, key) => {
    if (typeof current !== "object" || current === null || !Object.hasOwn(current, key))
      throw new Error(`Nothing at ${pointer(path)}`);
    return (current as Record<string | number, unknown>)[key];
  }, value);
}

/** A copy with one value replaced. Everything not on the path is shared, not copied. */
export function setAt<T>(value: T, path: Path, next: unknown): T {
  const [key, ...rest] = path;
  if (key === undefined) return next as T;
  if (Array.isArray(value)) {
    const index = Number(key);
    return value.map((item, i) => (i === index ? setAt(item, rest, next) : item)) as T;
  }
  const current = (value as Record<string, unknown>)[key];
  return { ...value, [key]: setAt(current, rest, next) };
}

/** A copy with one list entry left out. */
export function removeAt<T>(value: T, path: Path): T {
  const list = path.slice(0, -1);
  const index = Number(path.at(-1));
  return setAt(value, list, (getAt(value, list) as unknown[]).filter((_, i) => i !== index));
}
