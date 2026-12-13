/** Builds the desktop apps into out/app, or the browser player into out/web with `--web`. */
import { createHash } from "node:crypto";
import { cpSync, readdirSync, readFileSync, rmSync, statSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import react from "@vitejs/plugin-react";
import { build } from "vite";
import { notices } from "./licences.ts";

const root = join(import.meta.dirname, "..");
const shared = join(root, "..", "..", "milestone-0");
const source = (...path: string[]) => join(root, "src", ...path);
const common = { configFile: false, logLevel: "warn" } as const;

/** The pages, the art, and the licences of everything inside them. */
async function buildPages(folder: string, pages: string[], output: string, pagesOutput = output) {
  rmSync(output, { recursive: true, force: true });
  await build({
    ...common,
    root: folder,
    base: "./",
    publicDir: "static",
    plugins: [react()],
    resolve: { alias: { "@shared": shared } },
    build: {
      outDir: pagesOutput,
      emptyOutDir: false,
      chunkSizeWarningLimit: 2000,
      rolldownOptions: { input: pages.map((page) => join(folder, page)) },
    },
  });
  cpSync(join(shared, "art"), join(output, "art"), { recursive: true });
  writeFileSync(join(output, "THIRD-PARTY-LICENCES.txt"), notices());
}

async function buildDesktop(): Promise<void> {
  const output = join(root, "out", "app");
  await buildPages(source("interface"), ["index.html", "player.html"], output, join(output, "interface"));
  for (const [name, format, extension] of [
    ["editor", "es", "mjs"],
    ["player", "es", "mjs"],
    ["preload", "cjs", "cjs"], // Electron's sandbox only loads CommonJS here.
  ] as const)
    await build({
      ...common,
      root,
      build: {
        ssr: source("desktop", `${name}.ts`),
        outDir: output,
        emptyOutDir: false,
        rolldownOptions: {
          external: ["electron"],
          output: { format, entryFileNames: `${name}.${extension}` },
        },
      },
    });
}

/** Files under a folder, as addresses relative to it. */
const filesIn = (folder: string): string[] =>
  readdirSync(folder, { recursive: true, encoding: "utf8" })
    .filter((name) => statSync(join(folder, name)).isFile())
    .map((name) => name.replaceAll("\\", "/"))
    .sort();

async function buildWeb(): Promise<void> {
  const output = join(root, "out", "web");
  await buildPages(source("browser"), ["index.html", "check.html"], output);
  const skins = readdirSync(join(output, "art")).filter((name) => /^skin-.+\.json$/.test(name));
  writeFileSync(join(output, "art", "skins.json"), JSON.stringify(skins.sort()));

  // The testers' page is left out, so players do not download the expected logs.
  const files = filesIn(output).filter((name) => !/(^|\/)check[.-]/.test(name));
  const hash = createHash("sha256");
  for (const name of files) hash.update(name).update(readFileSync(join(output, name)));
  await build({
    ...common,
    root,
    publicDir: false,
    define: {
      APP_VERSION: JSON.stringify(hash.digest("hex").slice(0, 16)),
      APP_FILES: JSON.stringify(["./", ...files.filter((name) => name !== "index.html")]),
    },
    build: {
      outDir: output,
      emptyOutDir: false,
      rolldownOptions: {
        input: source("browser", "worker.ts"),
        output: { format: "iife", entryFileNames: "worker.js" },
      },
    },
  });
}

await (process.argv.includes("--web") ? buildWeb() : buildDesktop());
