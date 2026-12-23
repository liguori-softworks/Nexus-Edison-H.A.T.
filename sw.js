// Nexus H.A.T. da browser: conserva il gioco e le immagini già viste, così si apre subito e funziona anche offline.
// Gli aggiornamenti si scaricano in sottofondo e valgono dall'apertura successiva.
const GIOCO = 'nexus-hat-gioco', CARTE = 'nexus-hat-carte';
const FILE = ['./', 'ritagli.js', 'manifest.webmanifest', 'icon.png'];
self.addEventListener('install', (e) => {
  self.skipWaiting();
  e.waitUntil(caches.open(GIOCO).then((c) => Promise.allSettled(FILE.map((f) => c.add(new Request(f, { cache: 'no-cache' }))))));
});
self.addEventListener('activate', (e) => e.waitUntil(self.clients.claim()));
self.addEventListener('fetch', (e) => {
  const q = e.request, u = new URL(q.url);
  if (q.method !== 'GET') return;
  const casa = u.origin === self.location.origin && u.href.startsWith(self.registration.scope);
  if (casa && (q.mode === 'navigate' || !u.pathname.includes('/carte/'))) {
    const chiave = q.mode === 'navigate' ? self.registration.scope : u.origin + u.pathname;
    e.respondWith(caches.open(GIOCO).then(async (c) => {
      const pronta = await c.match(chiave);
      const nuova = fetch(chiave, { cache: 'no-cache' }).then(async (r) => { if (r.ok) await c.put(chiave, r.clone()); return r; });
      if (pronta) { e.waitUntil(nuova.catch(() => {})); return pronta; }
      return nuova;
    }));
  } else if (casa || /(^|\.)(ygoprodeck\.com|wsrv\.nl)$/.test(u.hostname)) {
    e.respondWith(caches.open(CARTE).then(async (c) => {
      const pronta = await c.match(q);
      if (pronta && (pronta.type !== 'opaque' || q.mode === 'no-cors')) return pronta;
      const r = await fetch(q);
      if (r.ok || r.type === 'opaque') c.put(q, r.clone()).catch(() => {});
      return r;
    }));
  }
});
