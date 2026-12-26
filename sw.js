// Versione 1.0.2: quando questa riga cambia, il browser riscarica subito anche ritagli.js
// Nexus H.A.T. da browser: conserva il gioco e le immagini già viste, così si apre subito e funziona anche offline.
// Gli aggiornamenti si scaricano in sottofondo, solo se il file è cambiato, e valgono dall'apertura successiva.
const GIOCO = 'nexus-hat-gioco', CARTE = 'nexus-hat-carte';
const CASA = self.registration.scope, ALTRI = ['ritagli.js', 'manifest.webmanifest', 'icon.png'];
const firma = (r) => (r?.headers.get('etag') || '').replace(/^W\//, '');
async function scarica(c, url) {
  const r = await fetch(url, { cache: 'no-cache' });
  if (!r.ok) throw new Error(url + ' ' + r.status);
  // una risposta arrivata da un reindirizzamento non può aprire una pagina: si conserva una copia semplice
  await c.put(url, r.redirected ? new Response(await r.blob(), { headers: r.headers }) : r);
}
async function aggiorna(c, url, vecchia) {
  const h = await fetch(url, { method: 'HEAD', cache: 'no-store' });
  if (h.ok && firma(h) && firma(h) !== firma(vecchia)) await scarica(c, url);
}
self.addEventListener('install', (e) => {
  self.skipWaiting();
  // se il gioco non si riesce a conservare, questo aiutante non si installa e la pagina continua a funzionare da internet
  e.waitUntil(caches.open(GIOCO).then(async (c) => {
    const v = await c.match(CASA);
    if (v) await aggiorna(c, CASA, v).catch(() => {}); else await scarica(c, CASA);
    await Promise.allSettled(ALTRI.map((f) => scarica(c, new URL(f, CASA).href)));
  }));
});
self.addEventListener('activate', (e) => e.waitUntil(self.clients.claim()));
self.addEventListener('fetch', (e) => {
  const q = e.request, u = new URL(q.url);
  if (q.method !== 'GET') return;
  const casa = u.href.startsWith(CASA);
  if (casa && u.pathname.endsWith('/sw.js')) return;
  if (casa && !u.pathname.includes('/carte/')) {
    const url = q.mode === 'navigate' ? CASA : u.origin + u.pathname;
    e.respondWith(caches.open(GIOCO).then(async (c) => {
      const pronta = await c.match(url);
      if (!pronta) return fetch(q);
      e.waitUntil(aggiorna(c, url, pronta).catch(() => {}));
      return pronta;
    }).catch(() => fetch(q)));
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
