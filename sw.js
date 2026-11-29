// Lets Yura open fast and install like an app.
// Code: network first (so updates arrive right away), cached copy when offline.
// Pictures: cached first (they rarely change).
const CACHE = "yura-v5";
const SHELL = [
  "./", "index.html", "css/style.css", "manifest.webmanifest",
  "js/app.js", "js/abilities.js", "js/avatar.js", "js/brain.js", "js/crypto.js", "js/db.js", "js/life.js", "js/links.js", "js/lock.js", "js/routine.js", "js/orb.js", "js/persona.js",
  "js/places.js", "js/scene.js", "js/store.js", "js/voice.js",
  "assets/yura/base.webp", "assets/yura/happy.webp", "assets/yura/eyes_half.webp",
  "assets/yura/eyes_closed.webp", "assets/yura/mouth_eh.webp", "assets/yura/mouth_ah.webp",
  "assets/yura/mouth_oh.webp", "icons/icon-192.png",
];

self.addEventListener("install", (e) => {
  e.waitUntil(caches.open(CACHE).then((c) => c.addAll(SHELL)).then(() => self.skipWaiting()));
});

self.addEventListener("activate", (e) => {
  e.waitUntil(caches.keys()
    .then((keys) => Promise.all(keys.filter((k) => k !== CACHE).map((k) => caches.delete(k))))
    .then(() => self.clients.claim()));
});

self.addEventListener("fetch", (e) => {
  const url = new URL(e.request.url);
  if (e.request.method !== "GET" || url.origin !== location.origin) return; // brain, weather: always live
  const isPicture = /\.(webp|png|jpg)$/.test(url.pathname);
  if (isPicture) {
    e.respondWith(caches.match(e.request).then((hit) => hit || fetch(e.request).then((res) => {
      const copy = res.clone();
      caches.open(CACHE).then((c) => c.put(e.request, copy));
      return res;
    })));
  } else {
    e.respondWith(fetch(e.request).then((res) => {
      const copy = res.clone();
      caches.open(CACHE).then((c) => c.put(e.request, copy));
      return res;
    }).catch(() => caches.match(e.request)));
  }
});
