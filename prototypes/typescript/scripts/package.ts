/**
 * Packages the built editor and player for this computer's own system, in out/packages.
 * Each is a folder that runs where Node is not installed. There is no installer.
 */
import { cpSync, mkdirSync, readdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { packager } from "@electron/packager";

const root = join(import.meta.dirname, "..");
const out = join(root, "out");
const read = (path: string) => JSON.parse(readFileSync(join(root, path), "utf8"));
const { version } = read("package.json");

/** A Windows icon file that holds one PNG. */
function icon(png: Buffer): Buffer {
  const size = png.readUInt32BE(16);
  const header = Buffer.alloc(22);
  header.writeUInt16LE(1, 2); // An icon, not a cursor.
  header.writeUInt16LE(1, 4); // One image.
  header.writeUInt8(size % 256, 6);
  header.writeUInt8(size % 256, 7);
  header.writeUInt16LE(1, 10); // Colour planes.
  header.writeUInt16LE(32, 12); // Bits for each pixel.
  header.writeUInt32LE(png.length, 14);
  header.writeUInt32LE(header.length, 18);
  return Buffer.concat([header, png]);
}

const staging = join(out, "staging");
rmSync(join(out, "packages"), { recursive: true, force: true });
for (const app of ["editor", "player"]) {
  const name = `prometheus-${app}`;
  const folder = join(staging, app);
  rmSync(folder, { recursive: true, force: true });
  mkdirSync(folder, { recursive: true });
  cpSync(join(out, "app"), folder, { recursive: true });
  cpSync(join(root, "..", "..", "LICENSE"), join(folder, "LICENSE"));
  const about = { name, version, type: "module", main: `${app}.mjs`, license: "MIT", author: "Prometheus contributors" };
  writeFileSync(join(folder, "package.json"), JSON.stringify(about, null, 2));
  const iconFile = join(staging, "icon.ico");
  writeFileSync(iconFile, icon(readFileSync(join(root, "src", "browser", "static", "icon-192.png"))));
  const [made] = await packager({
    dir: folder,
    name,
    out: join(out, "packages"),
    electronVersion: read("node_modules/electron/package.json").version,
    asar: true,
    prune: false, // Everything is already bundled, so there are no packages to sort out.
    overwrite: true,
    quiet: true,
    ...(process.platform === "win32" && { icon: iconFile }),
  });
  // The apps are in English only, and the other languages of Chromium's own menus take 40 MB.
  const locales = join(made!, "locales");
  for (const file of readdirSync(locales))
    if (!file.startsWith("en-US")) rmSync(join(locales, file));
  // Readable without opening the app.
  for (const file of ["THIRD-PARTY-LICENCES.txt", "LICENSE"])
    cpSync(join(folder, file), join(made!, file === "LICENSE" ? "LICENSE-prometheus" : file));
  console.log(made);
}
rmSync(staging, { recursive: true, force: true });
