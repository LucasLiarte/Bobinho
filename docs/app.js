// Bobinho: bichinho do casal. Conversa com o Supabase pelas funções de supabase/schema.sql.

const SUPABASE_URL = "https://oycgbdtirnnulcmppznu.supabase.co";
// Chave publicável: foi feita pra ficar no app. O banco só aceita as 3 funções do Bobinho.
const SUPABASE_KEY = "sb_publishable_kJohnAd55o9Dx7sJpyKFJw_1-UISPBm";

// Chave pública das notificações (a privada fica só no servidor).
const VAPID_PUBLIC = "BHxVcGh3HNBOeGvEUMA3pPEq8FXexK_YtCgRyjJLU0RzFj9lR_Orp9qMZf1DG5OiE3G0fC6qsW7LlprHZkeftRE";

// Quanto cada necessidade cai por hora (igual ao schema.sql).
const DECAY = { hunger: 4, energy: 3, love: 3, clean: 2 };

const ACTIONS = {
  feed: { emoji: "🍓", past: "deu comidinha" },
  pet: { emoji: "💛", past: "fez carinho" },
  bath: { emoji: "🫧", past: "deu banho" },
  sleep: { emoji: "🌙", past: "pôs pra dormir" },
};

const MOODS = {
  happy: "tá feliz da vida",
  ok: "tá de boa",
  hungry: "tá com fome",
  sleepy: "tá com sono",
  lonely: "quer carinho",
  dirty: "tá sujinho",
  sad: "tá tristinho",
};

const $ = (id) => document.getElementById(id);
const store = {
  get code() { return localStorage.getItem("bobinho.code"); },
  set code(v) { v ? localStorage.setItem("bobinho.code", v) : localStorage.removeItem("bobinho.code"); },
  get name() { return localStorage.getItem("bobinho.name") || ""; },
  set name(v) { localStorage.setItem("bobinho.name", v); },
  get pet() { try { return JSON.parse(localStorage.getItem("bobinho.pet")); } catch { return null; } },
  set pet(v) { v ? localStorage.setItem("bobinho.pet", JSON.stringify(v)) : localStorage.removeItem("bobinho.pet"); },
  get device() {
    let id = localStorage.getItem("bobinho.device");
    if (!id) {
      id = crypto.randomUUID ? crypto.randomUUID() : String(Math.random()).slice(2) + Date.now();
      localStorage.setItem("bobinho.device", id);
    }
    return id;
  },
};

let pet = store.pet;
let busy = false;

// ---------- Supabase ----------

async function rpc(fn, body) {
  const res = await fetch(`${SUPABASE_URL}/rest/v1/rpc/${fn}`, {
    method: "POST",
    headers: { "Content-Type": "application/json", apikey: SUPABASE_KEY },
    body: JSON.stringify(body),
  });
  if (!res.ok) throw new Error(await res.text());
  const rows = await res.json();
  return rows[0] || null;
}

// Para funções que respondem só true/false.
async function rpcValue(fn, body) {
  const res = await fetch(`${SUPABASE_URL}/rest/v1/rpc/${fn}`, {
    method: "POST",
    headers: { "Content-Type": "application/json", apikey: SUPABASE_KEY },
    body: JSON.stringify(body),
  });
  if (!res.ok) throw new Error(await res.text());
  return res.json();
}

// ---------- notificações ----------

const pushSupported = "serviceWorker" in navigator && "PushManager" in window && "Notification" in window;

function b64ToBytes(b64) {
  const pad = "=".repeat((4 - (b64.length % 4)) % 4);
  const raw = atob((b64 + pad).replace(/-/g, "+").replace(/_/g, "/"));
  return Uint8Array.from(raw, (c) => c.charCodeAt(0));
}

async function currentSubscription() {
  if (!pushSupported) return null;
  const reg = await navigator.serviceWorker.ready;
  return reg.pushManager.getSubscription();
}

async function saveSubscription(sub) {
  return rpcValue("save_push_sub", {
    p_code: store.code, p_device: store.device, p_name: store.name, p_sub: sub.toJSON(),
  });
}

// Mostra o botão só se der pra ativar e ainda não estiver ativado.
async function updateNotifyButton() {
  const btn = $("notify");
  if (!pushSupported || !store.code || !window.isSecureContext) return btn.classList.add("hidden");
  const sub = await currentSubscription().catch(() => null);
  btn.classList.toggle("hidden", Notification.permission === "granted" && !!sub);
}

async function enableNotifications() {
  const perm = await Notification.requestPermission();
  if (perm !== "granted") {
    toast("Sem permissão 😢 Dá pra ligar em Ajustes > Notificações > Bobinho.");
    return;
  }
  const reg = await navigator.serviceWorker.ready;
  const sub = (await reg.pushManager.getSubscription()) ||
    (await reg.pushManager.subscribe({ userVisibleOnly: true, applicationServerKey: b64ToBytes(VAPID_PUBLIC) }));
  await saveSubscription(sub);
  toast("Pronto! Vou te avisar 🔔");
  updateNotifyButton();
}

// Ao abrir o app: confirma que o servidor tem o endereço deste celular (ele pode mudar).
async function syncSubscription() {
  if (!pushSupported || !store.code || !window.isSecureContext || Notification.permission !== "granted") return;
  const sub = await currentSubscription().catch(() => null);
  if (sub) saveSubscription(sub).catch(() => {});
}

// Avisa o outro celular. Se falhar, tudo bem: o cuidado já foi salvo.
function notifyPartner() {
  fetch(`${SUPABASE_URL}/functions/v1/push`, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ type: "care", code: store.code, device: store.device }),
  }).catch(() => {});
}

// ---------- regras do Bobinho ----------

function decayed(p, now = Date.now()) {
  const hours = Math.max(0, (now - new Date(p.updated_at).getTime()) / 3600000);
  const out = { ...p };
  for (const k of Object.keys(DECAY)) out[k] = Math.max(0, p[k] - DECAY[k] * hours);
  return out;
}

function moodOf(p) {
  const lowest = Math.min(p.hunger, p.energy, p.love, p.clean);
  if (lowest < 15) return "sad";
  if (lowest >= 70) return "happy";
  if (lowest >= 45) return "ok";
  if (p.hunger === lowest) return "hungry";
  if (p.energy === lowest) return "sleepy";
  if (p.love === lowest) return "lonely";
  return "dirty";
}

// ---------- imagens do Bobinho ----------

const MOOD_IMAGES = ["happy", "ok", "hungry", "sleepy", "lonely", "dirty", "sad"];

// Carrega todas de uma vez pra troca de humor ser instantânea.
for (const m of MOOD_IMAGES) new Image().src = `img/${m}.jpg`;

function drawBobinho(el, mood) {
  if (el.dataset.drawn === mood) return;
  el.dataset.drawn = mood;
  let img = el.querySelector("img");
  if (!img) {
    img = document.createElement("img");
    img.alt = "Bobinho";
    img.draggable = false;
    el.appendChild(img);
  }
  img.classList.remove("swap");
  void img.offsetWidth;
  img.classList.add("swap");
  img.src = `img/${mood}.jpg`;
  img.alt = `Bobinho ${MOODS[mood]}`;
}

// ---------- telas ----------

const isStandalone = window.navigator.standalone === true || matchMedia("(display-mode: standalone)").matches;
const isIOS = /iPhone|iPad|iPod/.test(navigator.userAgent);

function show(id) {
  for (const s of ["install", "pair", "pet"]) $(s).classList.toggle("hidden", s !== id);
}

function route() {
  if (isIOS && !isStandalone && !sessionStorage.getItem("skipInstall") && !store.code) {
    show("install");
  } else if (!store.code) {
    show("pair");
  } else {
    show("pet");
    renderPet();
    updateNotifyButton();
    syncSubscription();
  }
}

function renderPet() {
  if (!pet) return;
  const p = decayed(pet);
  const mood = moodOf(p);
  drawBobinho($("pet-bobinho"), mood);
  $("mood-title").textContent = `${p.name} ${MOODS[mood]}`;

  for (const k of ["hunger", "energy", "love", "clean"]) {
    const v = Math.round(p[k]);
    const bar = $(`bar-${k}`);
    bar.style.width = `${Math.min(100, p[k])}%`;
    bar.className = v < 25 ? "low" : v < 55 ? "mid" : "";
    $(`val-${k}`).textContent = `${v}%`;
  }

  const a = ACTIONS[pet.last_action];
  if (a && pet.last_action_at) {
    const who = pet.last_actor || "Alguém";
    $("last-action").textContent = `${who} ${a.past} ${a.emoji} · ${timeAgo(pet.last_action_at)}`;
  } else {
    $("last-action").textContent = "";
  }

  // Bolinha vermelha no ícone com quantas coisas ele precisa (onde o celular deixar).
  const needs = ["hunger", "energy", "love", "clean"].filter((k) => p[k] < 45).length;
  if ("setAppBadge" in navigator) {
    (needs ? navigator.setAppBadge(needs) : navigator.clearAppBadge()).catch(() => {});
  }
}

const rtf = new Intl.RelativeTimeFormat("pt-BR", { numeric: "auto" });
function timeAgo(iso) {
  const sec = Math.round((new Date(iso).getTime() - Date.now()) / 1000);
  if (sec > -45) return "agora mesmo";
  const min = Math.round(sec / 60);
  if (min > -60) return rtf.format(min, "minute");
  const h = Math.round(min / 60);
  if (h > -24) return rtf.format(h, "hour");
  return rtf.format(Math.round(h / 24), "day");
}

function toast(msg) {
  const t = $("toast");
  t.textContent = msg;
  t.classList.remove("hidden");
  clearTimeout(toast.timer);
  toast.timer = setTimeout(() => t.classList.add("hidden"), 3200);
}

function float(emoji) {
  const box = $("floaters");
  for (let i = 0; i < 3; i++) {
    const f = document.createElement("span");
    f.className = "floater";
    f.textContent = emoji;
    f.style.setProperty("--dx", `${(i - 1) * 45 + (Math.random() * 20 - 10)}px`);
    f.style.animationDelay = `${i * 0.12}s`;
    box.appendChild(f);
    setTimeout(() => f.remove(), 1600);
  }
  const b = $("pet-bobinho");
  b.classList.remove("boing");
  void b.offsetWidth;
  b.classList.add("boing");
}

function setPet(p) {
  const changed = JSON.stringify(p) !== JSON.stringify(pet);
  pet = p;
  store.pet = p;
  if (changed) renderPet();
}

// ---------- ações ----------

async function guarded(work) {
  if (busy) return;
  busy = true;
  document.querySelectorAll("button").forEach((b) => (b.disabled = true));
  try {
    await work();
  } catch (e) {
    console.error(e);
    toast(navigator.onLine ? "Ops, não deu certo. Tenta de novo?" : "Sem internet 😢");
  } finally {
    busy = false;
    document.querySelectorAll("button").forEach((b) => (b.disabled = false));
    updatePairButtons();
  }
}

function updatePairButtons() {
  const hasName = $("name").value.trim().length > 0;
  $("adopt").disabled = !hasName;
  $("join").disabled = !hasName || $("join-code").value.trim().length < 6;
}

$("name").value = store.name;
$("name").addEventListener("input", updatePairButtons);
$("join-code").addEventListener("input", (e) => {
  e.target.value = e.target.value.toUpperCase().replace(/[^A-Z0-9]/g, "");
  updatePairButtons();
});

$("adopt").addEventListener("click", () =>
  guarded(async () => {
    store.name = $("name").value.trim();
    const p = await rpc("create_pet", { p_name: "Bobinho" });
    store.code = p.code;
    setPet(p);
    route();
    openSettings();
    toast("Bobinho adotado! Manda o código pro seu amor 💛");
  })
);

$("join").addEventListener("click", () =>
  guarded(async () => {
    store.name = $("name").value.trim();
    const p = await rpc("get_pet", { p_code: $("join-code").value.trim() });
    if (!p) {
      toast("Não achei nenhum Bobinho com esse código.");
      return;
    }
    store.code = p.code;
    setPet(p);
    route();
    toast(`Agora vocês cuidam do ${p.name} juntos 💛`);
  })
);

document.querySelectorAll(".care").forEach((btn) =>
  btn.addEventListener("click", () =>
    guarded(async () => {
      const action = btn.dataset.action;
      float(ACTIONS[action].emoji);
      if (navigator.vibrate) navigator.vibrate(15);
      const p = await rpc("care", { p_code: store.code, p_action: action, p_actor: store.name || "Alguém" });
      if (p) {
        setPet(p);
        notifyPartner();
      }
    })
  )
);

$("notify").addEventListener("click", () => guarded(enableNotifications));

$("pet-bobinho").addEventListener("click", () => float("✨"));

$("skip-install").addEventListener("click", () => {
  sessionStorage.setItem("skipInstall", "1");
  route();
});

// ---------- ajustes ----------

function openSettings() {
  $("settings-code").textContent = store.code || "------";
  $("settings-name").value = store.name;
  $("settings").classList.remove("hidden");
}

function closeSettings() {
  const n = $("settings-name").value.trim();
  if (n) store.name = n;
  $("settings").classList.add("hidden");
}

$("open-settings").addEventListener("click", openSettings);
$("close-settings").addEventListener("click", closeSettings);
$("settings").addEventListener("click", (e) => { if (e.target.id === "settings") closeSettings(); });

$("share").addEventListener("click", async () => {
  const text = `Vem cuidar do Bobinho comigo! 💛\nAbre ${location.origin + location.pathname} no Safari, adiciona na tela de início e entra com o código: ${store.code}`;
  try {
    if (navigator.share) await navigator.share({ text });
    else {
      await navigator.clipboard.writeText(text);
      toast("Copiado! Cola na conversa com seu amor.");
    }
  } catch { /* cancelou */ }
});

$("leave").addEventListener("click", async () => {
  if (!confirm("Desconectar deste Bobinho? Dá pra voltar depois com o mesmo código.")) return;
  if (window.isSecureContext) {
    const sub = await currentSubscription().catch(() => null);
    if (sub) {
      rpcValue("delete_push_sub", { p_endpoint: sub.endpoint }).catch(() => {});
      sub.unsubscribe().catch(() => {});
    }
  }
  store.code = null;
  store.pet = null;
  pet = null;
  $("settings").classList.add("hidden");
  if ("clearAppBadge" in navigator) navigator.clearAppBadge().catch(() => {});
  route();
});

// ---------- atualização ----------

async function refresh() {
  if (!store.code || document.hidden) return;
  try {
    const p = await rpc("get_pet", { p_code: store.code });
    if (p) setPet(p);
    else {
      // O servidor respondeu que esse Bobinho não existe mais.
      store.code = null;
      store.pet = null;
      pet = null;
      route();
    }
  } catch { /* sem internet: tenta na próxima */ }
}

setInterval(refresh, 4000);          // vê se seu amor cuidou dele
setInterval(renderPet, 30000);       // necessidades caindo com o tempo
document.addEventListener("visibilitychange", () => { if (!document.hidden) { refresh(); renderPet(); } });

// ---------- estrelinhas e início ----------

(function makeStars() {
  const box = document.querySelector(".stars");
  for (let i = 0; i < 40; i++) {
    const s = document.createElement("i");
    const size = 1 + Math.random() * 2.4;
    s.style.cssText = `width:${size}px;height:${size}px;left:${Math.random() * 100}%;top:${Math.random() * 100}%;animation-delay:${Math.random() * 3}s`;
    box.appendChild(s);
  }
})();

document.querySelectorAll(".bobinho:not(#pet-bobinho)").forEach((el) => drawBobinho(el, el.dataset.mood));
updatePairButtons();
route();
refresh();

if ("serviceWorker" in navigator && window.isSecureContext) {
  navigator.serviceWorker.register("sw.js");
}
