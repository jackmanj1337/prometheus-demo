import { open, readFile, rename, rm } from "node:fs/promises";
import { extname, join, resolve, sep } from "node:path";

/** Writes beside the target and then swaps it in, so a failure never leaves half a file. */
export async function writeSafely(path: string, text: string): Promise<void> {
  const temporary = `${path}.${process.pid}.tmp`;
  try {
    const file = await open(temporary, "w");
    try {
      await file.writeFile(text, "utf8");
      await file.sync();
    } finally {
      await file.close();
    }
    await rename(temporary, path);
  } catch (error) {
    await rm(temporary, { force: true });
    throw error;
  }
}

const TYPES: Readonly<Record<string, string>> = {
  ".html": "text/html",
  ".js": "text/javascript",
  ".css": "text/css",
  ".json": "application/json",
  ".png": "image/png",
  ".txt": "text/plain; charset=utf-8",
  ".webmanifest": "application/manifest+json",
};

/** A file inside `root`, or a 404. Never reads outside `root`. */
export async function serveFrom(root: string, path: string): Promise<Response> {
  const file = join(root, path);
  try {
    if (!resolve(file).startsWith(resolve(root) + sep)) throw new Error("Outside the folder");
    const body = new Uint8Array(await readFile(file));
    const type = TYPES[extname(file).toLowerCase()] ?? "application/octet-stream";
    return new Response(body, { headers: { "content-type": type } });
  } catch {
    return new Response("Not found", { status: 404 });
  }
}
