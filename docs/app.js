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
  play: { emoji: "🎮", past: "brincou com ele" },
};

const GAMES = {
  velha: { name: "Jogo da velha", icon: "⭕", cells: 9 },
  lig4: { name: "Lig 4", icon: "🟡", cells: 42 },
};
const MARK = { X: "⭐", O: "🌙" };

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
let notes = [];
let games = [];
let cooldowns = {};    // ação -> quando libera de novo pra este celular (ISO)
let clockOffset = 0;   // diferença entre o relógio do servidor e o do celular
let lastLevel = null;
let busy = false;

const serverNow = () => Date.now() + clockOffset;

// Nível: do nível N pro N+1 precisa de 50*N XP (nível 2 = 50, 3 = 150, 4 = 300...).
const xpForLevel = (lv) => 25 * lv * (lv - 1);
function levelOf(xp) {
  let lv = 1;
  while (xp >= xpForLevel(lv + 1)) lv++;
  return lv;
}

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

// Avisa o outro celular. Se falhar, tudo bem: o que importa já foi salvo.
function notifyPartner(extra = { type: "care" }) {
  fetch(`${SUPABASE_URL}/functions/v1/push`, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ code: store.code, device: store.device, ...extra }),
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

function daysText(n) {
  if (n <= 0) return "Nasceu hoje";
  return n === 1 ? "1 dia de vida" : `${n} dias de vida`;
}

function renderLife(p, dead) {
  const end = dead ? new Date(p.died_at).getTime() : serverNow();
  const days = Math.max(0, Math.floor((end - new Date(p.born_at || p.created_at).getTime()) / 86400000));
  const xp = p.xp || 0;
  const lv = levelOf(xp);
  const from = xpForLevel(lv), to = xpForLevel(lv + 1);
  $("days").textContent = `🎂 ${daysText(days)}`;
  $("level").textContent = `⭐ Nível ${lv}`;
  $("xp-bar").style.width = `${((xp - from) / (to - from)) * 100}%`;
  $("xp-text").textContent = `${xp - from}/${to - from} XP pro nível ${lv + 1}`;

  // Subiu de nível desde a última vez que olhamos?
  if (lastLevel !== null && lv > lastLevel && !dead) {
    toast(`${p.name} subiu pro nível ${lv}! 🎉`);
    float("🎉");
  }
  lastLevel = lv;
  return days;
}

function renderPet() {
  if (!pet) return;
  const dead = !!pet.died_at;
  const p = dead ? decayed(pet, new Date(pet.died_at).getTime()) : decayed(pet);
  const mood = dead ? "sad" : moodOf(p);
  drawBobinho($("pet-bobinho"), mood);
  $("pet-bobinho").classList.toggle("dead", dead);
  $("pet").classList.toggle("is-dead", dead);
  $("dead-card").classList.toggle("hidden", !dead);
  $("mood-title").textContent = dead ? `💔 ${p.name} virou estrelinha` : `${p.name} ${MOODS[mood]}`;
  document.querySelectorAll(".pet-name").forEach((el) => (el.textContent = p.name));

  const days = renderLife(p, dead);
  if (dead) {
    const nth = pet.generation > 1 ? ` Foi o ${pet.generation}º bichinho de vocês.` : "";
    $("dead-text").textContent =
      `${p.name} viveu ${days === 0 ? "menos de 1 dia" : days === 1 ? "1 dia" : `${days} dias`} e chegou ao nível ${levelOf(p.xp || 0)}.${nth} ` +
      "Duas necessidades chegaram a 0% 😢";
  }
  updateCareButtons();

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
    updateCareButtons();
  }
}

// ---------- limite de cuidados (6 horas por pessoa, por cuidado) ----------

function waitText(ms) {
  const min = Math.max(1, Math.ceil(ms / 60000));
  if (min < 60) return `${min} min`;
  const h = Math.floor(min / 60), m = min % 60;
  return m ? `${h}h ${m}min` : `${h}h`;
}

function updateCareButtons() {
  const now = serverNow();
  document.querySelectorAll(".care").forEach((btn) => {
    const until = cooldowns[btn.dataset.action] ? new Date(cooldowns[btn.dataset.action]).getTime() : 0;
    const cooling = until > now;
    let cd = btn.querySelector(".cd");
    if (cooling && !cd) {
      cd = document.createElement("small");
      cd.className = "cd";
      btn.appendChild(cd);
    }
    if (cd) cd.textContent = cooling ? `⏳ ${waitText(until - now)}` : "";
    if (!cooling && cd) cd.remove();
    btn.classList.toggle("cooling", cooling);
    if (cooling) btn.disabled = true;
    else if (!busy) btn.disabled = false;
  });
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
      if (btn.classList.contains("cooling")) return;
      let p;
      try {
        p = await rpc("care", {
          p_code: store.code, p_action: action, p_actor: store.name || "Alguém", p_device: store.device,
        });
      } catch (e) {
        const msg = String(e.message || e);
        if (msg.includes('"espera"')) {
          toast("Você já fez esse cuidado. Espera um pouquinho ⏳");
          await refresh(); // pega a hora certa em que libera
          return;
        }
        if (msg.includes('"morreu"')) {
          toast("Ele virou estrelinha 💔");
          await refresh();
          return;
        }
        throw e;
      }
      if (p) {
        float(ACTIONS[action].emoji);
        if (navigator.vibrate) navigator.vibrate(15);
        cooldowns[action] = new Date(serverNow() + 6 * 3600000).toISOString();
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
  $("settings-petname").value = pet?.name || "Bobinho";
  $("settings").classList.remove("hidden");
}

function closeSettings() {
  const n = $("settings-name").value.trim();
  if (n) store.name = n;
  $("settings").classList.add("hidden");

  const petName = $("settings-petname").value.trim();
  if (petName && pet && petName !== pet.name) {
    guarded(async () => {
      const p = await rpc("rename_pet", { p_code: store.code, p_name: petName });
      if (p) {
        setPet(p);
        toast(`Agora ele se chama ${p.name} 💛`);
      }
    });
  }
}

$("open-settings").addEventListener("click", openSettings);
$("close-settings").addEventListener("click", closeSettings);
$("settings").addEventListener("click", (e) => { if (e.target.id === "settings") closeSettings(); });

// Folhas de recado e jogos: fecham pelo botão ou tocando fora.
function closeSheet(id) {
  $(id).classList.add("hidden");
}
for (const id of ["note-sheet", "games-sheet"]) {
  $(id).addEventListener("click", (e) => {
    if (e.target.id === id || e.target.classList.contains("close-sheet")) closeSheet(id);
  });
}

// ---------- recados ----------

const MAX_BUBBLES = 4;

function hoursLeft(iso) {
  const min = Math.max(1, Math.round((new Date(iso).getTime() - Date.now()) / 60000));
  return min < 60 ? `some em ${min} min` : `some em ${Math.round(min / 60)}h`;
}

function setNotes(list) {
  const now = Date.now();
  list = (list || []).filter((n) => new Date(n.expires_at).getTime() > now);
  const key = list.map((n) => n.id).join();
  notes = list;
  if (key !== setNotes.key) {
    setNotes.key = key;
    renderNotes();
  } else {
    // Só atualiza o "some em ..." sem refazer a animação.
    document.querySelectorAll(".bubble").forEach((b) => {
      const n = notes.find((x) => x.id === b.dataset.id);
      if (n) b.querySelector(".meta").textContent = `${n.author} · ${hoursLeft(n.expires_at)}`;
    });
  }
  if (!$("note-sheet").classList.contains("hidden")) renderNoteList();
}

function renderNotes() {
  const box = $("notes");
  box.innerHTML = "";
  notes.slice(-MAX_BUBBLES).forEach((n, i) => {
    const b = document.createElement("div");
    b.className = `bubble s${i}` + (n.device_id === store.device ? " mine" : "");
    b.dataset.id = n.id;
    b.style.animationDelay = `0s, ${i * 0.7}s`;
    const text = document.createElement("span");
    text.className = "text";
    text.textContent = n.body;
    const meta = document.createElement("span");
    meta.className = "meta";
    meta.textContent = `${n.author} · ${hoursLeft(n.expires_at)}`;
    b.append(text, meta);
    b.addEventListener("click", (e) => {
      e.stopPropagation();
      toast(`💌 ${n.author}: ${n.body}`);
    });
    box.appendChild(b);
  });
}

function renderNoteList() {
  const box = $("note-list");
  box.innerHTML = "";
  if (!notes.length) return;
  const title = document.createElement("p");
  title.className = "label-small";
  title.textContent = notes.length > MAX_BUBBLES
    ? `Recados no ar (${notes.length}, aparecem os ${MAX_BUBBLES} mais novos)`
    : "Recados no ar";
  box.appendChild(title);
  for (const n of [...notes].reverse()) {
    const row = document.createElement("div");
    row.className = "note-row";
    const txt = document.createElement("div");
    txt.textContent = n.body;
    const small = document.createElement("small");
    small.textContent = `${n.author} · ${hoursLeft(n.expires_at)}`;
    txt.appendChild(small);
    row.appendChild(txt);
    if (n.device_id === store.device) {
      const del = document.createElement("button");
      del.textContent = "Apagar";
      del.addEventListener("click", () =>
        guarded(async () => {
          await rpcValue("delete_note", { p_code: store.code, p_id: n.id, p_device: store.device });
          setNotes(notes.filter((x) => x.id !== n.id));
        })
      );
      row.appendChild(del);
    }
    box.appendChild(row);
  }
}

let noteHours = 3;

$("open-note").addEventListener("click", () => {
  $("note-text").value = "";
  updateNoteCount();
  renderNoteList();
  $("note-sheet").classList.remove("hidden");
  $("note-text").focus();
});

function updateNoteCount() {
  const len = $("note-text").value.trim().length;
  $("note-count").textContent = `${$("note-text").value.length}/140`;
  $("send-note").disabled = len === 0;
}
$("note-text").addEventListener("input", updateNoteCount);

$("note-hours").addEventListener("click", (e) => {
  const btn = e.target.closest("button");
  if (!btn) return;
  noteHours = Number(btn.dataset.hours);
  $("note-hours").querySelectorAll("button").forEach((b) => b.classList.toggle("on", b === btn));
});

$("send-note").addEventListener("click", () =>
  guarded(async () => {
    const body = $("note-text").value.trim();
    if (!body) return;
    const n = await rpc("send_note", {
      p_code: store.code, p_device: store.device, p_author: store.name || "Alguém", p_body: body, p_hours: noteHours,
    });
    if (!n) return;
    setNotes([...notes.filter((x) => x.id !== n.id), n]);
    notifyPartner({ type: "note", id: n.id });
    closeSheet("note-sheet");
    float("💌");
    toast("Recado enviado 💌");
  })
);

// ---------- joguinhos ----------

let openGameKind = null;   // qual jogo está aberto na tela, se algum
let seenTurns = new Set(); // pra avisar "sua vez" uma vez só

function myMark(g) {
  if (g.x_device === store.device) return "X";
  if (g.o_device === store.device) return "O";
  if (!g.o_device) return "O"; // ainda ninguém entrou como lua: seria você
  return null;
}
const isMyTurn = (g) => g && g.status === "playing" && g.turn === myMark(g);
const nameOf = (g, m) => (m === "X" ? g.x_name : g.o_name) || "seu amor";
const gameOf = (kind) => games.find((g) => g.kind === kind);

function setGames(list) {
  const before = JSON.stringify(games);
  games = list || [];
  if (JSON.stringify(games) === before) return;

  const mine = games.filter(isMyTurn);
  $("games-badge").textContent = mine.length;
  $("games-badge").classList.toggle("hidden", mine.length === 0);

  // Avisa quando chega a sua vez (uma vez por jogada do outro).
  for (const g of mine) {
    const key = `${g.id}:${g.updated_at}`;
    if (!seenTurns.has(key) && g.last_pos !== null && openGameKind !== g.kind) {
      toast(`Sua vez no ${GAMES[g.kind].name}! 🎮`);
    }
    seenTurns.add(key);
  }

  if (!$("games-sheet").classList.contains("hidden")) {
    openGameKind ? renderGame() : renderGameCards();
  }
}

function cardLine(g) {
  if (!g) return "Começar uma partida";
  if (g.status === "playing") {
    if (isMyTurn(g)) return "Sua vez!";
    if (!myMark(g)) return "Jogo de vocês dois";
    return `Vez de ${nameOf(g, g.turn)}`;
  }
  if (g.status === "draw") return "Última: empate · jogar de novo";
  return `Última: ${nameOf(g, g.winner)} ganhou · jogar de novo`;
}

function renderGameCards() {
  const box = $("game-cards");
  box.innerHTML = "";
  for (const kind of Object.keys(GAMES)) {
    const g = gameOf(kind);
    const card = document.createElement("button");
    card.className = "game-card" + (isMyTurn(g) ? " turn" : "");
    card.innerHTML = `<span class="icon">${GAMES[kind].icon}</span><span><b></b><small></small></span>`;
    card.querySelector("b").textContent = GAMES[kind].name;
    card.querySelector("small").textContent = cardLine(g);
    card.addEventListener("click", () => openGame(kind));
    box.appendChild(card);
  }
}

function openGame(kind) {
  const g = gameOf(kind);
  if (g && g.status === "playing") {
    openGameKind = kind;
    renderGame();
  } else {
    startGame(kind);
  }
}

function startGame(kind) {
  guarded(async () => {
    const g = await rpc("start_game", {
      p_code: store.code, p_device: store.device, p_name: store.name || "Alguém", p_kind: kind,
    });
    if (!g) return;
    games = [...games.filter((x) => x.kind !== kind), g];
    openGameKind = kind;
    renderGame();
  });
}

function statusText(g) {
  const me = myMark(g);
  if (g.status === "playing") {
    if (!me) return `Vez de ${nameOf(g, g.turn)}`;
    if (g.turn === me) return g.last_pos === null ? "Você começa! Sua vez" : "Sua vez!";
    return `Esperando ${nameOf(g, g.turn)} jogar…`;
  }
  if (g.status === "draw") return "Deu empate! 🤝";
  if (g.forfeit) return g.winner === me ? `${nameOf(g, g.winner === "X" ? "O" : "X")} desistiu. Vitória sua! 🏆` : "Você desistiu 🏳️";
  return g.winner === me ? "Você ganhou! 🏆" : `${nameOf(g, g.winner)} ganhou 😝`;
}

function renderGame() {
  const g = gameOf(openGameKind);
  if (!g) return backToGames();
  $("games-list").classList.add("hidden");
  $("game-view").classList.remove("hidden");

  $("game-title").textContent = `${GAMES[g.kind].icon} ${GAMES[g.kind].name}`;
  $("game-players").textContent = `${MARK.X} ${g.x_name}   vs   ${MARK.O} ${g.o_name || "seu amor"}`;
  $("game-status").textContent = statusText(g);

  const board = $("board");
  const prev = board.dataset.board;
  board.className = `board ${g.kind}` + (isMyTurn(g) ? "" : " locked");
  board.innerHTML = "";
  const win = new Set(g.win_line || []);
  const cols = g.kind === "velha" ? 3 : 7;
  [...g.board].forEach((c, i) => {
    const cell = document.createElement("button");
    cell.className = "cell" + (c !== "." ? ` ${c}` : "");
    if (g.kind === "velha" && c !== ".") cell.textContent = MARK[c];
    if (i === g.last_pos && g.status === "playing") cell.classList.add("last");
    if (win.has(i)) cell.classList.add("win");
    if (prev && prev[i] === "." && c !== ".") cell.classList.add("pop");
    cell.setAttribute("aria-label", c === "." ? `casa ${i + 1} vazia` : `casa ${i + 1}: ${c === "X" ? "estrela" : "lua"}`);
    cell.addEventListener("click", () => play(g, g.kind === "velha" ? i : i % cols));
    board.appendChild(cell);
  });
  board.dataset.board = g.board;

  const done = g.status !== "playing";
  $("game-again").classList.toggle("hidden", !done);
  $("game-forfeit").classList.toggle("hidden", done || !myMark(g) || (g.o_device === null && myMark(g) === "O"));
}

function play(g, pos) {
  if (!isMyTurn(g) || busy) return;
  if (g.kind === "velha" && g.board[pos] !== ".") return;
  if (g.kind === "lig4" && g.board[pos] !== ".") return toast("Essa coluna tá cheia!");
  guarded(async () => {
    if (navigator.vibrate) navigator.vibrate(12);
    const ng = await rpc("game_move", {
      p_code: store.code, p_game: g.id, p_device: store.device, p_name: store.name || "Alguém", p_pos: pos,
    });
    if (!ng) return;
    games = games.map((x) => (x.id === ng.id ? ng : x));
    renderGame();
    notifyPartner({ type: "turn", game: ng.id });
    if (ng.status !== "playing") {
      toast(`${pet?.name || "Bobinho"} adorou ver vocês brincando! +15 carinho 💛`);
      refresh();
    }
  });
}

function backToGames() {
  openGameKind = null;
  $("board").dataset.board = "";
  $("game-view").classList.add("hidden");
  $("games-list").classList.remove("hidden");
  renderGameCards();
}

$("open-games").addEventListener("click", () => {
  backToGames();
  $("games-sheet").classList.remove("hidden");
  // Se é a sua vez em algum jogo, já abre nele.
  const mine = games.find(isMyTurn);
  if (mine) openGame(mine.kind);
});
$("game-back").addEventListener("click", backToGames);
$("game-again").addEventListener("click", () => startGame(openGameKind));
$("game-forfeit").addEventListener("click", () => {
  const g = gameOf(openGameKind);
  if (!g || !confirm("Desistir dessa partida? Seu amor ganha.")) return;
  guarded(async () => {
    const ng = await rpc("forfeit_game", { p_code: store.code, p_game: g.id, p_device: store.device });
    if (!ng) return;
    games = games.map((x) => (x.id === ng.id ? ng : x));
    renderGame();
    notifyPartner({ type: "turn", game: ng.id });
  });
});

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
    const st = await rpcValue("get_state", { p_code: store.code, p_device: store.device });
    if (st && st.pet) {
      if (st.now) clockOffset = new Date(st.now).getTime() - Date.now();
      cooldowns = st.cooldowns || {};
      setPet(st.pet);
      updateCareButtons();
      setNotes(st.notes);
      setGames(st.games);
    } else {
      // O servidor respondeu que esse Bobinho não existe mais.
      store.code = null;
      store.pet = null;
      pet = null;
      route();
    }
  } catch { /* sem internet: tenta na próxima */ }
}

setInterval(refresh, 4000);          // vê se seu amor cuidou dele
setInterval(() => { renderPet(); setNotes(notes); }, 30000); // necessidades caindo, recados sumindo, tempo de espera

$("rebirth").addEventListener("click", () =>
  guarded(async () => {
    const p = await rpc("rebirth_pet", { p_code: store.code, p_name: $("rebirth-name").value.trim() || "Bobinho" });
    if (!p) return;
    cooldowns = {};
    lastLevel = null;
    setPet(p);
    float("🐣");
    toast(`Bem-vindo, ${p.name}! Cuidem bem dele 💛`);
  })
);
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
