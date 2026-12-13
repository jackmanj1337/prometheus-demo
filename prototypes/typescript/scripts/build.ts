/** Builds the desktop editor and player app into out/app. */
import { cpSync, rmSync } from "node:fs";
import { join } from "node:path";
import react from "@vitejs/plugin-react";
import { build } from "vite";

const root = join(import.meta.dirname, "..");
const shared = join(root, "..", "..", "milestone-0");
const output = join(root, "out", "app");
const common = { configFile: false, logLevel: "warn" } as const;

rmSync(output, { recursive: true, force: true });
await build({
  ...common,
  root: join(root, "src", "interface"),
  base: "./",
  plugins: [react()],
  resolve: { alias: { "@shared": shared } },
  build: {
    outDir: join(output, "interface"),
    emptyOutDir: false,
    chunkSizeWarningLimit: 2000,
    rolldownOptions: {
      input: ["index.html", "player.html"].map((page) => join(root, "src", "interface", page)),
    },
  },
});
for (const [name, format, extension] of [
  ["editor", "es", "mjs"],
  ["player", "es", "mjs"],
  ["preload", "cjs", "cjs"], // Electron's sandbox only loads CommonJS here.
] as const)
  await build({
    ...common,
    root,
    build: {
      ssr: join(root, "src", "desktop", `${name}.ts`),
      outDir: output,
      emptyOutDir: false,
      rolldownOptions: {
        external: ["electron"],
        output: { format, entryFileNames: `${name}.${extension}` },
      },
    },
  });
cpSync(join(shared, "art"), join(output, "art"), { recursive: true });
