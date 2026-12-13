/** Draws the app icons in src/browser/static from the shared CC0 art, using an installed Chrome or Edge. */
import { readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { chromium } from "playwright-core";

const root = join(import.meta.dirname, "..");
const art = join(root, "..", "..", "milestone-0", "art");
const image = (name: string) =>
  `data:image/png;base64,${readFileSync(join(art, name)).toString("base64")}`;

const browser = await chromium.launch({ channel: process.env["BROWSER"] ?? "chrome" });
const page = await browser.newPage();
for (const size of [180, 192, 512]) {
  const scale = Math.ceil(size / 32);
  // The frame's empty edges are cut off, which still leaves room for a round mask.
  const figure = scale * 1.4;
  await page.setViewportSize({ width: size, height: size });
  await page.setContent(`<style>
    body { margin: 0; height: ${size}px; image-rendering: pixelated;
      background: url(${image("terrain/plain.png")}) center / ${scale * 16}px; }
    i { position: absolute; left: 50%; top: 41%; translate: -50% -50%; width: ${32 * figure}px; height: ${32 * figure}px;
      background: url(${image("units/knight__cyan.png")}) 0 0 / auto ${32 * 4 * figure}px; }
  </style><i></i>`);
  await page.waitForTimeout(200);
  writeFileSync(join(root, "src", "browser", "static", `icon-${size}.png`), await page.screenshot());
}
await browser.close();
