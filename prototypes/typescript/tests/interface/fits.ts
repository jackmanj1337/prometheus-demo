import assert from "node:assert/strict";
import type { AppUnderTest } from "./driver.ts";

/** U1: everything needed is inside the window, whole, without zooming or scrolling. */
export async function assertFits(
  { page }: AppUnderTest,
  state: string,
  /** The edges a phone's camera and home bar cover. */
  covered = { top: 0, right: 0, bottom: 0, left: 0 },
): Promise<void> {
  const cut = await page.evaluate((covered) => {
    const problems: string[] = [];
    const areas = document.querySelectorAll<HTMLElement>(".board, .side, .decide, .choices, .dialog, .start");
    for (const area of areas)
      if (area.scrollHeight > area.clientHeight + 1 || area.scrollWidth > area.clientWidth + 1)
        problems.push(`${area.className} needs ${area.scrollWidth}x${area.scrollHeight}`);
    for (const item of document.querySelectorAll("button, select, input, .board canvas, .effect, p, h1, h2, td, th, dd")) {
      const box = item.getBoundingClientRect();
      if (box.width === 0 || item.closest(".events")) continue;
      const [right, bottom] = [innerWidth - covered.right + 0.5, innerHeight - covered.bottom + 0.5];
      if (box.left < covered.left || box.top < covered.top || box.right > right || box.bottom > bottom)
        problems.push(`${item.tagName} ${item.textContent} is outside`);
      if (parseFloat(getComputedStyle(item).fontSize) < 12) problems.push(`${item.textContent} is small`);
    }
    return problems;
  }, covered);
  assert.deepEqual(cut, [], state);
}
