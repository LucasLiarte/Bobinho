// Bobinho: envia as notificações.
// { type: "care", code, device }  -> avisa o outro celular que alguém cuidou do Bobinho
// { type: "note", code, id }      -> avisa o outro que chegou um recado
// { type: "turn", code, game, device } -> avisa o outro que é a vez dele no joguinho
// { type: "check", key }          -> (agendado) avisa quando o Bobinho precisa de algo
import webpush from "npm:web-push@3.6.7";
import { createClient } from "npm:@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "content-type, apikey, authorization, x-client-info",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const db = createClient(
  Deno.env.get("SUPABASE_URL")!,
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
  { auth: { persistSession: false } },
);

const ACTIONS: Record<string, [string, string]> = {
  feed: ["deu comidinha", "🍓"],
  pet: ["fez carinho", "💛"],
  bath: ["deu banho", "🫧"],
  sleep: ["pôs pra dormir", "🌙"],
};

const GAMES: Record<string, string> = { velha: "Jogo da velha", lig4: "Lig 4" };

const NEEDS: Record<string, string> = {
  hunger: "tá com fome 🍓",
  energy: "tá com sono 🌙",
  love: "tá carente, quer carinho 🥺",
  clean: "tá sujinho 🫧",
};

type Sub = { endpoint: string; p256dh: string; auth: string };

let secretsCache: Record<string, string> | null = null;
async function secrets() {
  if (secretsCache) return secretsCache;
  const { data, error } = await db.from("app_secrets").select("name, value");
  if (error) throw error;
  secretsCache = Object.fromEntries((data ?? []).map((r) => [r.name, r.value]));
  webpush.setVapidDetails(secretsCache.vapid_subject, secretsCache.vapid_public, secretsCache.vapid_private);
  return secretsCache;
}

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });
}

async function send(subs: Sub[], payload: { title: string; body: string }) {
  let ok = 0;
  await Promise.all(subs.map(async (s) => {
    try {
      await webpush.sendNotification(
        { endpoint: s.endpoint, keys: { p256dh: s.p256dh, auth: s.auth } },
        JSON.stringify(payload),
        { TTL: 6 * 3600, urgency: "high" },
      );
      ok++;
    } catch (e) {
      const code = (e as { statusCode?: number }).statusCode;
      if (code === 404 || code === 410) {
        await db.from("push_subs").delete().eq("endpoint", s.endpoint);
      } else {
        console.error("falha ao enviar", code, (e as { body?: string }).body ?? String(e));
      }
    }
  }));
  return ok;
}

function hourInBrazil() {
  return Number(new Intl.DateTimeFormat("en-US", {
    hour: "numeric", hourCycle: "h23", timeZone: "America/Sao_Paulo",
  }).format(new Date()));
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "use POST" }, 405);

  try {
    const body = await req.json().catch(() => ({}));
    const s = await secrets();

    if (body.type === "care") {
      const { data: rows, error } = await db.rpc("claim_care_notification", { p_code: String(body.code ?? "") });
      if (error) throw error;
      const pet = rows?.[0];
      if (!pet) return json({ sent: 0 });

      const { data: subs } = await db.from("push_subs")
        .select("endpoint, p256dh, auth")
        .eq("pet_code", pet.code)
        .neq("device_id", String(body.device ?? ""));

      const [past, emoji] = ACTIONS[pet.last_action] ?? ["cuidou do Bobinho", "💛"];
      const sent = await send(subs ?? [], {
        title: `${pet.name} 💛`,
        body: `${pet.last_actor || "Seu amor"} ${past} ${emoji}`,
      });
      return json({ sent });
    }

    // Recado novo: avisa o outro celular com o texto.
    if (body.type === "note") {
      const { data: note } = await db.from("notes")
        .select("pet_code, device_id, author, body, created_at")
        .eq("id", String(body.id ?? "")).eq("pet_code", String(body.code ?? "").toUpperCase())
        .maybeSingle();
      if (!note || Date.now() - new Date(note.created_at).getTime() > 120_000) return json({ sent: 0 });
      const { data: subs } = await db.from("push_subs").select("endpoint, p256dh, auth")
        .eq("pet_code", note.pet_code).neq("device_id", note.device_id);
      const sent = await send(subs ?? [], { title: `💌 Recado de ${note.author}`, body: note.body });
      return json({ sent });
    }

    // Jogada: avisa o outro que é a vez dele (ou como o jogo acabou).
    if (body.type === "turn") {
      const { data: g } = await db.from("games")
        .select("*")
        .eq("id", String(body.game ?? "")).eq("pet_code", String(body.code ?? "").toUpperCase())
        .maybeSingle();
      if (!g || Date.now() - new Date(g.updated_at).getTime() > 120_000) return json({ sent: 0 });
      const device = String(body.device ?? "");
      const kind = GAMES[g.kind] ?? "joguinho";
      const me = device === g.x_device ? g.x_name : g.o_name || "Seu amor";
      const other = device === g.x_device ? g.o_name : g.x_name;
      let text: string;
      if (g.status === "playing") text = `${me} jogou. Agora é sua vez!`;
      else if (g.status === "draw") text = "Deu empate! Bora outra?";
      else if (g.forfeit) text = `${me} desistiu. Vitória sua! 🏆`;
      else text = `${me} ganhou dessa vez 😝 Bora revanche${other ? `, ${other}` : ""}?`;

      const { data: subs } = await db.from("push_subs").select("endpoint, p256dh, auth")
        .eq("pet_code", g.pet_code).neq("device_id", device);
      const sent = await send(subs ?? [], { title: `🎮 ${kind}`, body: text });
      return json({ sent });
    }

    if (body.type === "check") {
      if (body.key !== s.cron_key) return json({ error: "chave errada" }, 401);
      const hour = hourInBrazil();
      if (hour >= 23 || hour < 8) return json({ quiet: true, hour });

      const { data: alerts, error } = await db.rpc("claim_need_alerts");
      if (error) throw error;

      let sent = 0;
      for (const a of alerts ?? []) {
        const { data: subs } = await db.from("push_subs").select("endpoint, p256dh, auth").eq("pet_code", a.pet_code);
        const text = a.second < 20
          ? `⚠️ ${a.pet_name} tá quase morrendo! Se duas necessidades chegarem a 0%, ele morre. Cuida dele logo 🥺`
          : a.lowest < 15
          ? `${a.pet_name} tá tristinho 😢 Cuida dele?`
          : `${a.pet_name} ${NEEDS[a.need] ?? "precisa de você"}`;
        sent += await send(subs ?? [], { title: "Bobinho", body: text });
      }

      // Quem morreu: avisa uma vez só (de madrugada o aviso espera até as 8h).
      const { data: deaths, error: deathErr } = await db.rpc("claim_death_alerts");
      if (deathErr) throw deathErr;
      for (const d of deaths ?? []) {
        const { data: subs } = await db.from("push_subs").select("endpoint, p256dh, auth").eq("pet_code", d.pet_code);
        const dias = d.days === 1 ? "1 dia" : `${d.days} dias`;
        sent += await send(subs ?? [], {
          title: `💔 ${d.pet_name} virou estrelinha`,
          body: `Ele viveu ${dias}. Abre o app pra adotar outro Bobinho.`,
        });
      }
      return json({ alerts: alerts?.length ?? 0, deaths: deaths?.length ?? 0, sent });
    }

    return json({ error: "tipo desconhecido" }, 400);
  } catch (e) {
    console.error(e);
    return json({ error: String((e as Error).message ?? e) }, 500);
  }
});
