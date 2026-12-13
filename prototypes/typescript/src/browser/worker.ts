/** Keeps the whole app on the device, so it starts without a connection. */

// Filled in by scripts/build.ts. The version changes whenever any file does.
declare const APP_VERSION: string;
declare const APP_FILES: readonly string[];

const worker = globalThis as unknown as ServiceWorkerGlobalScope;
const PREFIX = "prometheus-";
const CACHE = PREFIX + APP_VERSION;

worker.addEventListener("install", (event) => {
  event.waitUntil(
    caches.open(CACHE).then((cache) =>
      // "reload" avoids storing an old copy the browser still had.
      cache.addAll(APP_FILES.map((file) => new Request(file, { cache: "reload" }))),
    ),
  );
});

// A new version waits until the app is closed, so files never change under a running battle.
worker.addEventListener("activate", (event) => {
  event.waitUntil(
    caches.keys().then((names) =>
      Promise.all(
        names.filter((n) => n.startsWith(PREFIX) && n !== CACHE).map((n) => caches.delete(n)),
      ),
    ),
  );
});

worker.addEventListener("fetch", (event) => {
  if (event.request.method !== "GET") return;
  event.respondWith(
    caches
      .open(CACHE)
      .then((cache) => cache.match(event.request, { ignoreSearch: true }))
      .then((kept) => kept ?? fetch(event.request)),
  );
});
