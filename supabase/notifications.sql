-- Bobinho: notificações. Roda depois do schema.sql.
-- As chaves (VAPID e cron_key) vão na tabela app_secrets, que fica fora deste arquivo.

alter table public.pets
  add column if not exists notified_action_at timestamptz,
  add column if not exists last_alert_at timestamptz;

-- Celulares que querem receber aviso.
create table if not exists public.push_subs (
  endpoint text primary key,
  pet_code text not null references public.pets(code) on delete cascade,
  device_id text not null,
  actor text,
  p256dh text not null,
  auth text not null,
  created_at timestamptz not null default now()
);
alter table public.push_subs enable row level security;

-- Chaves usadas só pela função do servidor.
create table if not exists public.app_secrets (
  name text primary key,
  value text not null
);
alter table public.app_secrets enable row level security;
revoke all on public.app_secrets from anon, authenticated;

-- O app chama para ligar as notificações neste celular.
create or replace function public.save_push_sub(p_code text, p_device text, p_name text, p_sub jsonb)
returns boolean
language plpgsql security definer set search_path = public as $$
declare
  c text := upper(trim(p_code));
  ep text := p_sub->>'endpoint';
begin
  if not exists (select 1 from pets where code = c) then return false; end if;
  if coalesce(ep, '') !~ '^https://' or p_sub->'keys'->>'p256dh' is null or p_sub->'keys'->>'auth' is null then
    return false;
  end if;

  delete from push_subs where device_id = left(p_device, 64) and endpoint <> ep;

  insert into push_subs (endpoint, pet_code, device_id, actor, p256dh, auth)
  values (ep, c, left(p_device, 64), left(coalesce(p_name, ''), 30), p_sub->'keys'->>'p256dh', p_sub->'keys'->>'auth')
  on conflict (endpoint) do update set
    pet_code = excluded.pet_code, device_id = excluded.device_id, actor = excluded.actor,
    p256dh = excluded.p256dh, auth = excluded.auth;
  return true;
end $$;

create or replace function public.delete_push_sub(p_endpoint text)
returns boolean
language sql security definer set search_path = public as $$
  delete from push_subs where endpoint = p_endpoint returning true;
$$;

grant execute on function public.save_push_sub(text, text, text, jsonb) to anon, authenticated;
grant execute on function public.delete_push_sub(text) to anon, authenticated;

-- Só o servidor: marca que o último cuidado já foi avisado (evita aviso repetido).
create or replace function public.claim_care_notification(p_code text)
returns setof public.pets
language sql security definer set search_path = public as $$
  update pets set notified_action_at = last_action_at
  where code = upper(trim(p_code))
    and last_action_at > now() - interval '2 minutes'
    and (notified_action_at is null or notified_action_at < last_action_at)
  returning *;
$$;

-- Só o servidor: Bobinhos com alguma necessidade abaixo de 30, no máximo um aviso a cada 3 horas.
create or replace function public.claim_need_alerts()
returns table (pet_code text, pet_name text, need text, lowest real)
language sql security definer set search_path = public as $$
  with d as (
    select p.code, p.name,
      greatest(0, p.hunger - 4 * x.h)::real as hunger,
      greatest(0, p.energy - 3 * x.h)::real as energy,
      greatest(0, p.love   - 3 * x.h)::real as love,
      greatest(0, p.clean  - 2 * x.h)::real as clean
    from pets p
    cross join lateral (select (extract(epoch from now() - p.updated_at) / 3600.0)::float8 as h) x
    where p.last_alert_at is null or p.last_alert_at < now() - interval '3 hours'
  ), n as (
    select code, name, least(hunger, energy, love, clean) as lowest,
      case least(hunger, energy, love, clean)
        when hunger then 'hunger' when energy then 'energy' when love then 'love' else 'clean'
      end as need
    from d
    where least(hunger, energy, love, clean) < 30
  ), u as (
    update pets set last_alert_at = now()
    from n where pets.code = n.code
    returning n.code, n.name, n.need, n.lowest
  )
  select code, name, need, lowest from u;
$$;

revoke execute on function public.claim_care_notification(text) from public, anon, authenticated;
revoke execute on function public.claim_need_alerts() from public, anon, authenticated;
grant execute on function public.claim_care_notification(text) to service_role;
grant execute on function public.claim_need_alerts() to service_role;

-- A cada 20 minutos, pergunta à função "push" se algum Bobinho precisa de algo.
create extension if not exists pg_net;
create extension if not exists pg_cron;

select cron.schedule(
  'bobinho-needs',
  '*/20 * * * *',
  $job$
    select net.http_post(
      url := 'https://oycgbdtirnnulcmppznu.supabase.co/functions/v1/push',
      headers := '{"Content-Type": "application/json"}'::jsonb,
      body := jsonb_build_object('type', 'check', 'key', (select value from public.app_secrets where name = 'cron_key'))
    );
  $job$
);
