/** Serves out/web on this computer only: [--port=8080]. Build it first with `npm run web:build`. */
import { createServer, type Server } from "node:http";
import { existsSync } from "node:fs";
import { join } from "node:path";
import { parseArgs } from "node:util";
import { serveFrom } from "../src/desktop/files.ts";

const folder = join(import.meta.dirname, "..", "out", "web");

export const webServer = (): Server =>
  createServer((request, response) => {
    void (async () => {
      const path = decodeURIComponent(new URL(request.url ?? "/", "http://localhost").pathname);
      const answer = await serveFrom(folder, path.endsWith("/") ? `${path}index.html` : path);
      response.writeHead(answer.status, {
        "content-type": answer.headers.get("content-type") ?? "text/plain",
        "cache-control": "no-cache",
      });
      response.end(Buffer.from(await answer.arrayBuffer()));
    })().catch(() => response.writeHead(400).end("Bad request"));
  });

if (import.meta.main) {
  const { values } = parseArgs({ options: { port: { type: "string", default: "8080" } } });
  if (!existsSync(folder)) {
    console.error("Nothing is built yet. Run npm run web:build first.");
    process.exit(1);
  }
  const server = webServer();
  server.on("error", (error) => {
    console.error(`The server cannot start: ${error.message}`);
    process.exitCode = 1;
  });
  server.listen(Number(values.port), "127.0.0.1", () =>
    console.log(`Open http://localhost:${values.port}/ in a browser. Press Ctrl+C to stop.`),
  );
}
