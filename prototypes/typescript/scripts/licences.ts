/**
 * Writes DEPENDENCIES.md from what `npm ci` installed. With `--check`, fails if it is out of date.
 * The build also uses this for the licence texts that must travel with the apps.
 */
import { existsSync, readdirSync, readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";

const root = join(import.meta.dirname, "..");

interface Locked {
  readonly version: string;
  readonly license?: string;
  readonly dev?: boolean;
  readonly optional?: boolean;
  readonly devOptional?: boolean;
}
interface Package {
  readonly name: string;
  readonly folder: string;
  readonly version: string;
  readonly licence: string;
  /** Part of the apps themselves, not only a tool for making them. */
  readonly shipped: boolean;
  readonly direct: boolean;
}

function packages(): Package[] {
  const lock = JSON.parse(readFileSync(join(root, "package-lock.json"), "utf8"));
  const own = lock.packages[""];
  const direct = new Set(Object.keys({ ...own.dependencies, ...own.devDependencies }));
  return Object.entries(lock.packages as Record<string, Locked>)
    .filter(([path]) => path !== "")
    .map(([path, { version, license, dev, devOptional, optional }]) => {
      const name = path.replace(/^.*node_modules\//, "");
      return {
        name,
        folder: join(root, path),
        version,
        licence: license ?? "NOT STATED",
        shipped: !dev && !devOptional && !optional,
        direct: path === `node_modules/${name}` && direct.has(name),
      };
    });
}

/** The licence texts of every package that ends up inside the apps. */
export function notices(): string {
  return packages()
    .filter((p) => p.shipped)
    .map(({ name, version, licence, folder }) => {
      const file = existsSync(folder) && readdirSync(folder).find((f) => /^licen[cs]e/i.test(f));
      const text = file ? readFileSync(join(folder, file), "utf8").trim() : `Licence: ${licence}`;
      return `${name} ${version} (${licence})\n\n${text}\n`;
    })
    .join(`\n${"-".repeat(72)}\n\n`);
}

function table(list: readonly Package[]): string {
  const rows = new Set(list.map((p) => `| \`${p.name}\` | ${p.version} | ${p.licence} |`));
  return ["| Package | Version | Licence |", "| --- | --- | --- |", ...rows].join("\n");
}

function document(): string {
  const all = packages();
  return `# Dependencies

Made by \`npm run dependencies\` from \`package-lock.json\`. Do not edit it by hand.

## Chosen by this prototype

${table(all.filter((p) => p.direct))}

## Inside the apps

These are the chosen packages that ship, and what they bring with them. The desktop packages also contain Electron, which carries Chromium, Node and their licences in \`LICENSES.chromium.html\`.

${table(all.filter((p) => p.shipped))}

## Tools only

These build and test the apps. Some are for one operating system only, so not all are installed on any one computer.

${table(all.filter((p) => !p.shipped))}
`;
}

if (import.meta.main) {
  const path = join(root, "DEPENDENCIES.md");
  const text = document();
  if (!process.argv.includes("--check")) writeFileSync(path, text);
  else if (readFileSync(path, "utf8").replaceAll("\r\n", "\n") !== text) {
    console.error("DEPENDENCIES.md is out of date. Run npm run dependencies.");
    process.exitCode = 1;
  } else console.log("DEPENDENCIES.md is up to date.");
}
