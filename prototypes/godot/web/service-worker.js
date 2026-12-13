// Keeps every file of one build on the device, so the player app starts offline.
// build.py fills in the two values. A new build has a new version, is fetched in
// the background, and takes over the next time the app is started.
const VERSION = '$VERSION';
const FILES = $FILES;

const CACHE = 'prometheus-godot-' + VERSION;

self.addEventListener('install', (event) => {
	// "no-cache" asks the server whether its copy changed, so builds never mix.
	const requests = FILES.map((file) => new Request(file, { cache: 'no-cache' }));
	event.waitUntil(caches.open(CACHE).then((cache) => cache.addAll(requests)));
});

self.addEventListener('activate', (event) => {
	event.waitUntil(caches.keys().then((names) => Promise.all(
		names.filter((name) => name.startsWith('prometheus-godot-') && name !== CACHE).map((name) => caches.delete(name)),
	)).then(() => self.clients.claim()));
});

self.addEventListener('fetch', (event) => {
	if (event.request.method !== 'GET') return;
	event.respondWith(caches.open(CACHE)
		.then((cache) => cache.match(event.request, { ignoreSearch: true }))
		.then((kept) => kept || fetch(event.request)));
});
