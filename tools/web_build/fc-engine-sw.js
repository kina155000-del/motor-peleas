// Only intercept files belonging to this standalone Fight Clash directory.
// A newly verified game ZIP is cached wholesale before the single pointer flips.
const scope = self.registration.scope;
const prefix = 'fightclash-engine:' + scope + ':';
const meta = prefix + 'active';
const marker = new URL('__fc_engine_active__',scope).href;
const allowed = new Set(['index.html','index.js','index.wasm','index.pck',
  'index.png','index.icon.png','index.apple-touch-icon.png',
  'index.audio.worklet.js','index.audio.position.worklet.js','fc-engine-web.js']);
self.addEventListener('install', event => event.waitUntil(self.skipWaiting()));
self.addEventListener('activate', event => event.waitUntil(self.clients.claim()));
self.addEventListener('fetch', event => {
  if (event.request.method !== 'GET' || !event.request.url.startsWith(scope)) return;
  const u = new URL(event.request.url);
  const name = u.pathname.slice(new URL(scope).pathname.length) || 'index.html';
  if (!allowed.has(name)) return;
  event.respondWith((async () => {
    try {
      const metadata = await caches.open(meta);
      const pointer = await metadata.match(marker);
      if (pointer) {
        const key = await pointer.text();
        if (key.startsWith(prefix+'version-')) {
          const cache = await caches.open(key);
          const cached = await cache.match(new URL(name,scope).href);
          if (cached) return cached;
        }
      }
    } catch (_) {}
    return fetch(event.request);
  })());
});
