-- Bobinho: vida e morte, dias de vida, XP e limite de cuidados.
-- Rode depois de schema.sql, notifications.sql e extras.sql.
--
-- Regras:
--  * Cada cuidado dá +50% (até 100%) e +10 XP.
--  * Cada pessoa (celular) só pode usar cada cuidado uma vez a cada 6 horas.
--  * Quando 2 necessidades chegam a 0%, ele morre. Dá pra adotar outro com o mesmo código.
--  * Partida de joguinho terminada: +15 de carinho e +20 XP.

alter table public.pets
  add column if not exists xp int not null default 0,
  add column if not exists born_at timestamptz,
  add column if not exists died_at timestamptz,
  add column if not exists generation int not null default 1,
  add column if not exists death_notified boolean not null default false;
update public.pets set born_at = created_at where born_at is null;
alter table public.pets alter column born_at set default now(), alter column born_at set not null;

-- Quando cada pessoa usou cada cuidado pela última vez.
create table if not exists public.care_cooldowns (
  pet_code text not null references public.pets(code) on delete cascade,
  device_id text not null,
  action text not null,
  last_at timestamptz not null,
  primary key (pet_code, device_id, action)
);
alter table public.care_cooldowns enable row level security;

-- Hora em que a segunda necessidade chegou a 0 (a hora da morte), ou null se ainda está vivo.
create or replace function public.death_time(p public.pets)
returns timestamptz
language sql stable as $$
  select case when t <= now() then t end
  from (
    select p.updated_at + make_interval(secs => (array_agg(h order by h))[2] * 3600) as t
    from unnest(array[p.hunger / 4.0, p.energy / 3.0, p.love / 3.0, p.clean / 2.0]::float8[]) h
  ) s;
$$;

-- Lê o Bobinho travado pra mudar, já marcando a morte se ela aconteceu.
create or replace function public.check_death(p_code text)
returns public.pets
language plpgsql security definer set search_path = public as $$
declare
  p public.pets;
  t timestamptz;
begin
  select * into p from public.pets where code = upper(trim(p_code)) for update;
  if not found then return null; end if;
  if p.died_at is null then
    t := public.death_time(p);
    if t is not null then
      update public.pets set died_at = t where id = p.id returning * into p;
    end if;
  end if;
  return p;
end $$;

-- Cuidar, agora com o celular de quem cuida (pro limite de 6 horas).
drop function if exists public.care(text, text, text);
create or replace function public.care(p_code text, p_action text, p_actor text, p_device text)
returns setof public.pets
language plpgsql security definer set search_path = public as $$
declare
  p public.pets;
  h real;
  last timestamptz;
  dev text := left(coalesce(p_device, ''), 64);
begin
  if p_action not in ('feed', 'pet', 'bath', 'sleep') then raise exception 'ação inválida: %', p_action; end if;
  if dev = '' then raise exception 'celular desconhecido'; end if;

  p := public.check_death(p_code);
  if p.id is null then return; end if;
  if p.died_at is not null then raise exception 'morreu'; end if;

  select last_at into last from public.care_cooldowns
  where pet_code = p.code and device_id = dev and action = p_action;
  if last is not null and last > now() - interval '6 hours' then
    raise exception 'espera' using detail = (last + interval '6 hours')::text;
  end if;

  h := extract(epoch from (now() - p.updated_at)) / 3600.0;
  p.hunger := greatest(0, p.hunger - 4 * h);
  p.energy := greatest(0, p.energy - 3 * h);
  p.love   := greatest(0, p.love   - 3 * h);
  p.clean  := greatest(0, p.clean  - 2 * h);

  case p_action
    when 'feed'  then p.hunger := least(100, p.hunger + 50);
    when 'pet'   then p.love   := least(100, p.love   + 50);
    when 'bath'  then p.clean  := least(100, p.clean  + 50);
    when 'sleep' then p.energy := least(100, p.energy + 50);
  end case;

  update public.pets set
    hunger = p.hunger, energy = p.energy, love = p.love, clean = p.clean,
    updated_at = now(), xp = xp + 10,
    last_action = p_action, last_actor = left(coalesce(p_actor, ''), 30), last_action_at = now()
  where id = p.id
  returning * into p;

  insert into public.care_cooldowns (pet_code, device_id, action, last_at)
  values (p.code, dev, p_action, now())
  on conflict (pet_code, device_id, action) do update set last_at = excluded.last_at;

  return next p;
  return;
end $$;

-- Joguinho terminado: só se ele estiver vivo.
create or replace function public.play_bonus(p_code text, p_actor text)
returns void
language plpgsql security definer set search_path = public as $$
declare
  p public.pets;
  h real;
begin
  p := public.check_death(p_code);
  if p.id is null or p.died_at is not null then return; end if;
  h := extract(epoch from (now() - p.updated_at)) / 3600.0;
  update public.pets set
    hunger = greatest(0, p.hunger - 4 * h),
    energy = greatest(0, p.energy - 3 * h),
    love   = least(100, greatest(0, p.love - 3 * h) + 15),
    clean  = greatest(0, p.clean - 2 * h),
    xp = xp + 20,
    updated_at = now(), last_action = 'play', last_actor = left(p_actor, 30), last_action_at = now()
  where id = p.id;
end $$;

-- Adota um Bobinho novo no lugar do que morreu (mesmo código, os dois continuam juntos).
create or replace function public.rebirth_pet(p_code text, p_name text)
returns setof public.pets
language plpgsql security definer set search_path = public as $$
declare
  p public.pets;
begin
  p := public.check_death(p_code);
  if p.id is null then return; end if;
  if p.died_at is null then raise exception 'ele ainda está vivo'; end if;

  update public.pets set
    name = coalesce(nullif(left(trim(coalesce(p_name, '')), 20), ''), 'Bobinho'),
    hunger = 80, energy = 80, love = 80, clean = 80,
    updated_at = now(), born_at = now(), died_at = null, xp = 0,
    generation = generation + 1, death_notified = false, last_alert_at = null,
    last_action = null, last_actor = null, last_action_at = null
  where id = p.id
  returning * into p;
  delete from public.care_cooldowns where pet_code = p.code;

  return next p;
  return;
end $$;

-- Tudo de uma vez, agora com a hora em que cada cuidado libera de novo pra este celular.
drop function if exists public.get_state(text);
create or replace function public.get_state(p_code text, p_device text default null)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  p public.pets;
begin
  p := public.check_death(p_code);
  if p.id is null then return null; end if;
  return jsonb_build_object(
    'pet', to_jsonb(p) - 'notified_action_at' - 'last_alert_at' - 'death_notified',
    'cooldowns', coalesce((
      select jsonb_object_agg(action, last_at + interval '6 hours')
      from public.care_cooldowns
      where pet_code = p.code and device_id = p_device and last_at > now() - interval '6 hours'
    ), '{}'::jsonb),
    'notes', coalesce((
      select jsonb_agg(to_jsonb(n) - 'pet_code' order by n.created_at)
      from public.notes n where n.pet_code = p.code and n.expires_at > now()
    ), '[]'::jsonb),
    'games', coalesce((
      select jsonb_agg(to_jsonb(g) - 'pet_code')
      from (select distinct on (kind) * from public.games
            where pet_code = p.code order by kind, created_at desc) g
    ), '[]'::jsonb),
    'now', now()
  );
end $$;

-- Avisos do servidor: necessidades baixas (pulando quem morreu) e quanto falta pra morrer.
drop function if exists public.claim_need_alerts();
create or replace function public.claim_need_alerts()
returns table (pet_code text, pet_name text, need text, lowest real, second real)
language sql security definer set search_path = public as $$
  with d as (
    select p.code, p.name,
      greatest(0, p.hunger - 4 * x.h)::real as hunger,
      greatest(0, p.energy - 3 * x.h)::real as energy,
      greatest(0, p.love   - 3 * x.h)::real as love,
      greatest(0, p.clean  - 2 * x.h)::real as clean
    from pets p
    cross join lateral (select (extract(epoch from now() - p.updated_at) / 3600.0)::float8 as h) x
    where p.died_at is null and public.death_time(p) is null
      and (p.last_alert_at is null or p.last_alert_at < now() - interval '3 hours')
  ), n as (
    select code, name, least(hunger, energy, love, clean) as lowest,
      (select v from unnest(array[hunger, energy, love, clean]) v order by v offset 1 limit 1) as second,
      case least(hunger, energy, love, clean)
        when hunger then 'hunger' when energy then 'energy' when love then 'love' else 'clean'
      end as need
    from d
    where least(hunger, energy, love, clean) < 30
  ), u as (
    update pets set last_alert_at = now()
    from n where pets.code = n.code
    returning n.code, n.name, n.need, n.lowest, n.second
  )
  select code, name, need, lowest, second from u;
$$;

-- Avisos do servidor: quem morreu e ainda não foi avisado.
create or replace function public.claim_death_alerts()
returns table (pet_code text, pet_name text, days int)
language plpgsql security definer set search_path = public as $$
begin
  update pets set died_at = public.death_time(pets)
  where died_at is null and public.death_time(pets) is not null;

  return query
  with u as (
    update pets set death_notified = true
    where died_at is not null and not death_notified
    returning code, name, greatest(0, floor(extract(epoch from died_at - born_at) / 86400))::int as d
  )
  select u.code, u.name, u.d from u;
end $$;

revoke execute on function public.check_death(text) from public, anon, authenticated;
revoke execute on function public.claim_need_alerts() from public, anon, authenticated;
revoke execute on function public.claim_death_alerts() from public, anon, authenticated;
grant execute on function public.claim_need_alerts() to service_role;
grant execute on function public.claim_death_alerts() to service_role;
grant execute on function public.care(text, text, text, text) to anon, authenticated;
grant execute on function public.rebirth_pet(text, text) to anon, authenticated;
grant execute on function public.get_state(text, text) to anon, authenticated;
