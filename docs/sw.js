// Guarda o app no celular pra abrir rápido. Mude a versão quando trocar algum arquivo.
const CACHE = "bobinho-v5";
const FILES = ["./", "index.html", "style.css", "app.js", "manifest.webmanifest",
  "icons/icon-192.png", "icons/icon-512.png", "icons/apple-touch-icon.png",
  ...["happy", "ok", "hungry", "sleepy", "lonely", "dirty", "sad"].map((m) => `img/${m}.jpg`)];

self.addEventListener("install", (e) => {
  e.waitUntil(caches.open(CACHE).then((c) => c.addAll(FILES)));
  self.skipWaiting();
});

self.addEventListener("activate", (e) => {
  e.waitUntil(
    caches.keys().then((keys) => Promise.all(keys.filter((k) => k !== CACHE).map((k) => caches.delete(k))))
  );
  self.clients.claim();
});

// Arquivos do app: tenta a internet primeiro (pra pegar versão nova), senão usa o guardado.
self.addEventListener("fetch", (e) => {
  const url = new URL(e.request.url);
  if (e.request.method !== "GET" || url.origin !== location.origin) return;
  e.respondWith(
    fetch(e.request)
      .then((res) => {
        const copy = res.clone();
        caches.open(CACHE).then((c) => c.put(e.request, copy));
        return res;
      })
      .catch(() => caches.match(e.request))
  );
});

// Notificação chegando do servidor.
self.addEventListener("push", (e) => {
  let data = { title: "Bobinho", body: "O Bobinho quer te ver 💛" };
  try { data = { ...data, ...e.data.json() }; } catch { /* texto simples */ }
  e.waitUntil(
    self.registration.showNotification(data.title, {
      body: data.body,
      icon: "icons/icon-192.png",
      badge: "icons/icon-192.png",
      tag: "bobinho",
      renotify: true,
      data: { url: "./" },
    })
  );
});

// Tocou na notificação: abre o Bobinho.
self.addEventListener("notificationclick", (e) => {
  e.notification.close();
  e.waitUntil(
    self.clients.matchAll({ type: "window", includeUncontrolled: true }).then((list) => {
      for (const c of list) if ("focus" in c) return c.focus();
      return self.clients.openWindow("./");
    })
  );
});
