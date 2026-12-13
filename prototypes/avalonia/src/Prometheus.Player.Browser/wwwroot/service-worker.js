// Keeps one whole version of the app for playing offline. build.py writes the list of files and its version.
importScripts("offline-files.js"); // Sets self.offline = { version, files }.

const prefix = "prometheus-";
const cacheName = prefix + self.offline.version;

self.addEventListener("install", event => event.waitUntil(
    caches.open(cacheName).then(cache => cache.addAll(self.offline.files.map(file => new Request(file, { cache: "reload" }))))));

// Runs once no page uses the old version any more, so two versions never mix.
self.addEventListener("activate", event => event.waitUntil(
    caches.keys()
        .then(names => Promise.all(names.filter(name => name.startsWith(prefix) && name !== cacheName).map(name => caches.delete(name))))
        .then(() => self.clients.claim())));

self.addEventListener("fetch", event => {
    if (event.request.method !== "GET") return;
    const page = event.request.mode === "navigate";
    event.respondWith(caches.open(cacheName)
        .then(cache => cache.match(page ? "index.html" : event.request, { ignoreSearch: page, ignoreVary: true }))
        .then(kept => kept ?? fetch(event.request)));
});
