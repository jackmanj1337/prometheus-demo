const WORDS: Readonly<Record<string, string>> = {
  hp: "HP",
  str: "Strength",
  mag: "Magic",
  def: "Defence",
  res: "Resistance",
  skl: "Skill",
  spd: "Speed",
  luk: "Luck",
  mov: "Movement",
  id: "Type",
  cost: "Move cost",
  defense: "Defence",
  ai: "AI",
};

/** Readable wording for a name used in a pack, such as "can_seize" or "enemy". */
export const wordFor = (name: string): string =>
  Object.hasOwn(WORDS, name)
    ? WORDS[name]!
    : (name.charAt(0).toUpperCase() + name.slice(1)).replaceAll("_", " ");
