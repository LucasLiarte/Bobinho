-- Bobinho: banco de dados compartilhado do casal.
-- Cole tudo isto no Supabase em: SQL Editor > New query > Run.

create table if not exists public.pets (
  id uuid primary key default gen_random_uuid(),
  code text unique not null,
  name text not null default 'Bobinho',
  hunger real not null default 80,  -- barriguinha (100 = cheio)
  energy real not null default 80,  -- energia (100 = descansado)
  love real not null default 80,    -- carinho
  clean real not null default 80,   -- limpeza
  updated_at timestamptz not null default now(),
  last_action text,
  last_actor text,
  last_action_at timestamptz,
  created_at timestamptz not null default now()
);

-- Ninguém acessa a tabela direto: só pelas funções abaixo, sabendo o código do casal.
alter table public.pets enable row level security;

-- Cria um Bobinho novo com um código de 6 letras.
create or replace function public.create_pet(p_name text default 'Bobinho')
returns setof public.pets
language plpgsql security definer set search_path = public as $$
declare
  chars text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  new_code text;
  result public.pets;
begin
  loop
    new_code := '';
    for i in 1..6 loop
      new_code := new_code || substr(chars, 1 + floor(random() * length(chars))::int, 1);
    end loop;
    exit when not exists (select 1 from public.pets where code = new_code);
  end loop;

  insert into public.pets (code, name)
  values (new_code, coalesce(nullif(trim(p_name), ''), 'Bobinho'))
  returning * into result;

  return next result;
  return;
end $$;

-- Lê o Bobinho pelo código.
create or replace function public.get_pet(p_code text)
returns setof public.pets
language sql stable security definer set search_path = public as $$
  select * from public.pets where code = upper(trim(p_code));
$$;

-- Cuida do Bobinho. As necessidades caem com o tempo (por hora):
-- barriguinha 4, energia 3, carinho 3, limpeza 2. Os mesmos números estão no app.
create or replace function public.care(p_code text, p_action text, p_actor text)
returns setof public.pets
language plpgsql security definer set search_path = public as $$
declare
  p public.pets;
  h real;
begin
  select * into p from public.pets where code = upper(trim(p_code)) for update;
  if not found then
    return;
  end if;

  h := extract(epoch from (now() - p.updated_at)) / 3600.0;
  p.hunger := greatest(0, p.hunger - 4 * h);
  p.energy := greatest(0, p.energy - 3 * h);
  p.love   := greatest(0, p.love   - 3 * h);
  p.clean  := greatest(0, p.clean  - 2 * h);

  case p_action
    when 'feed' then
      p.hunger := least(100, p.hunger + 30);
      p.clean  := greatest(0, p.clean - 5);
    when 'pet' then
      p.love := least(100, p.love + 25);
    when 'bath' then
      p.clean := least(100, p.clean + 45);
    when 'sleep' then
      p.energy := least(100, p.energy + 40);
    else
      raise exception 'ação inválida: %', p_action;
  end case;

  update public.pets set
    hunger = p.hunger, energy = p.energy, love = p.love, clean = p.clean,
    updated_at = now(),
    last_action = p_action,
    last_actor = left(coalesce(p_actor, ''), 30),
    last_action_at = now()
  where id = p.id
  returning * into p;

  return next p;
  return;
end $$;

grant execute on function public.create_pet(text) to anon, authenticated;
grant execute on function public.get_pet(text) to anon, authenticated;
grant execute on function public.care(text, text, text) to anon, authenticated;
