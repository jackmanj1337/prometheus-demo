// Keeps the whole app in the browser so that it opens without a connection.
// `browser.py build` fills in the next two lines. A new build therefore changes
// this file, which is how a browser notices an update.
const VERSION = 'development';
const FILES = [];

const PREFIX = 'prometheus-player-';
const CACHE = PREFIX + VERSION;

self.addEventListener('install', (event) => {
  // All or nothing: a half-stored version never takes over.
  event.waitUntil(caches.open(CACHE).then((cache) =>
    cache.addAll(FILES.map((file) => new Request(file, { cache: 'reload' })))));
});

// Runs once no window uses the old version any more.
self.addEventListener('activate', (event) => {
  event.waitUntil((async () => {
    for (const name of await caches.keys()) {
      if (name.startsWith(PREFIX) && name !== CACHE) await caches.delete(name);
    }
    await self.clients.claim();
  })());
});

self.addEventListener('fetch', (event) => {
  const { request } = event;
  if (request.method !== 'GET' || !request.url.startsWith(self.registration.scope)) return;
  event.respondWith((async () => {
    const cache = await caches.open(CACHE);
    const wanted = request.mode === 'navigate' ? './' : request;
    return (await cache.match(wanted, { ignoreSearch: true })) ?? fetch(request);
  })());
});
