-- Bobinho: nome do bichinho, recados flutuantes e joguinhos por turno.
-- Rode depois de schema.sql e notifications.sql.

-- ---------- nome do bichinho ----------

create or replace function public.rename_pet(p_code text, p_name text)
returns setof public.pets
language plpgsql security definer set search_path = public as $$
declare
  n text := left(trim(coalesce(p_name, '')), 20);
  p public.pets;
begin
  if n = '' then raise exception 'nome vazio'; end if;
  update public.pets set name = n where code = upper(trim(p_code)) returning * into p;
  if found then return next p; end if;
  return;
end $$;

-- ---------- recados ----------

create table if not exists public.notes (
  id uuid primary key default gen_random_uuid(),
  pet_code text not null references public.pets(code) on delete cascade,
  device_id text not null,
  author text not null,
  body text not null,
  created_at timestamptz not null default now(),
  expires_at timestamptz not null
);
create index if not exists notes_pet_idx on public.notes (pet_code, expires_at);
alter table public.notes enable row level security;

-- Deixa um recado que fica flutuando por p_hours horas (1 a 24).
create or replace function public.send_note(p_code text, p_device text, p_author text, p_body text, p_hours int)
returns setof public.notes
language plpgsql security definer set search_path = public as $$
declare
  c text := upper(trim(p_code));
  b text := left(trim(coalesce(p_body, '')), 140);
  n public.notes;
begin
  if b = '' then raise exception 'recado vazio'; end if;
  if not exists (select 1 from public.pets where code = c) then return; end if;

  delete from public.notes where pet_code = c and expires_at <= now();
  -- No máximo 12 recados ao mesmo tempo: os mais antigos saem.
  delete from public.notes where id in (
    select id from public.notes where pet_code = c order by created_at desc offset 11
  );

  insert into public.notes (pet_code, device_id, author, body, expires_at)
  values (c, left(p_device, 64), left(coalesce(nullif(trim(p_author), ''), 'Alguém'), 30), b,
          now() + make_interval(hours => least(24, greatest(1, coalesce(p_hours, 6)))))
  returning * into n;
  return next n;
  return;
end $$;

-- Apaga um recado seu.
create or replace function public.delete_note(p_code text, p_id uuid, p_device text)
returns boolean
language plpgsql security definer set search_path = public as $$
begin
  delete from public.notes where id = p_id and pet_code = upper(trim(p_code)) and device_id = p_device;
  return found;
end $$;

-- ---------- joguinhos ----------
-- board: uma letra por casa. '.' vazia, 'X' (estrela) ou 'O' (lua).
-- velha: 3x3, casas 0-8. lig4: 7 colunas x 6 linhas, linha 0 em cima.

create table if not exists public.games (
  id uuid primary key default gen_random_uuid(),
  pet_code text not null references public.pets(code) on delete cascade,
  kind text not null check (kind in ('velha', 'lig4')),
  board text not null,
  x_device text not null,
  x_name text not null,
  o_device text,
  o_name text,
  turn text not null default 'X',
  status text not null default 'playing' check (status in ('playing', 'won', 'draw')),
  winner text,
  win_line int[],
  forfeit boolean not null default false,
  last_pos int,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists games_pet_idx on public.games (pet_code, kind, created_at desc);
alter table public.games enable row level security;

-- Procura k casas seguidas da marca m. Devolve as casas ou null.
create or replace function public.find_line(b text, w int, h int, k int, m text)
returns int[]
language plpgsql immutable as $$
declare
  dirs int[] := array[1,0, 0,1, 1,1, 1,-1];
  dx int; dy int; cx int; cy int;
  line int[];
begin
  for y in 0..h - 1 loop
    for x in 0..w - 1 loop
      for d in 0..3 loop
        dx := dirs[d * 2 + 1]; dy := dirs[d * 2 + 2];
        line := '{}';
        for i in 0..k - 1 loop
          cx := x + dx * i; cy := y + dy * i;
          exit when cx < 0 or cx >= w or cy < 0 or cy >= h;
          exit when substr(b, cy * w + cx + 1, 1) <> m;
          line := line || (cy * w + cx);
        end loop;
        if coalesce(array_length(line, 1), 0) = k then return line; end if;
      end loop;
    end loop;
  end loop;
  return null;
end $$;

-- Brincar deixa o Bobinho feliz: +15 de carinho quando um jogo acaba.
create or replace function public.play_bonus(p_code text, p_actor text)
returns void
language plpgsql security definer set search_path = public as $$
declare
  p public.pets;
  h real;
begin
  select * into p from public.pets where code = p_code for update;
  if not found then return; end if;
  h := extract(epoch from (now() - p.updated_at)) / 3600.0;
  update public.pets set
    hunger = greatest(0, p.hunger - 4 * h),
    energy = greatest(0, p.energy - 3 * h),
    love   = least(100, greatest(0, p.love - 3 * h) + 15),
    clean  = greatest(0, p.clean - 2 * h),
    updated_at = now(), last_action = 'play', last_actor = left(p_actor, 30), last_action_at = now()
  where id = p.id;
end $$;

-- Começa um jogo (quem começa é a estrela e joga primeiro). Se já tem um rolando, devolve ele.
create or replace function public.start_game(p_code text, p_device text, p_name text, p_kind text)
returns setof public.games
language plpgsql security definer set search_path = public as $$
declare
  c text := upper(trim(p_code));
  g public.games;
begin
  if p_kind not in ('velha', 'lig4') then raise exception 'jogo desconhecido'; end if;
  if not exists (select 1 from public.pets where code = c) then return; end if;

  select * into g from public.games
  where pet_code = c and kind = p_kind and status = 'playing'
  order by created_at desc limit 1;

  if not found then
    insert into public.games (pet_code, kind, board, x_device, x_name)
    values (c, p_kind, repeat('.', case p_kind when 'velha' then 9 else 42 end),
            left(p_device, 64), left(coalesce(nullif(trim(p_name), ''), 'Alguém'), 30))
    returning * into g;
    -- Guarda só os últimos 20 jogos de cada casal.
    delete from public.games where id in (
      select id from public.games where pet_code = c order by created_at desc offset 20
    );
  end if;
  return next g;
  return;
end $$;

-- Faz uma jogada. Em lig4, p_pos é a coluna (0-6).
create or replace function public.game_move(p_code text, p_game uuid, p_device text, p_name text, p_pos int)
returns setof public.games
language plpgsql security definer set search_path = public as $$
declare
  g public.games;
  w int; h int; k int;
  idx int;
  mark text;
  line int[];
  nm text := left(coalesce(nullif(trim(p_name), ''), 'Alguém'), 30);
begin
  select * into g from public.games where id = p_game and pet_code = upper(trim(p_code)) for update;
  if not found then raise exception 'jogo não encontrado'; end if;
  if g.status <> 'playing' then raise exception 'o jogo já acabou'; end if;

  if g.turn = 'X' then
    if p_device is distinct from g.x_device then raise exception 'não é sua vez'; end if;
    g.x_name := nm;
  else
    if g.o_device is null then
      if p_device = g.x_device then raise exception 'não é sua vez'; end if;
      g.o_device := left(p_device, 64);
    elsif p_device is distinct from g.o_device then
      raise exception 'não é sua vez';
    end if;
    g.o_name := nm;
  end if;
  mark := g.turn;

  if g.kind = 'velha' then
    w := 3; h := 3; k := 3;
    if p_pos between 0 and 8 and substr(g.board, p_pos + 1, 1) = '.' then idx := p_pos; end if;
  else
    w := 7; h := 6; k := 4;
    if p_pos between 0 and 6 then
      for r in reverse 5..0 loop
        if substr(g.board, r * 7 + p_pos + 1, 1) = '.' then idx := r * 7 + p_pos; exit; end if;
      end loop;
    end if;
  end if;
  if idx is null then raise exception 'jogada inválida'; end if;

  g.board := overlay(g.board placing mark from idx + 1 for 1);
  line := public.find_line(g.board, w, h, k, mark);
  if line is not null then
    g.status := 'won'; g.winner := mark; g.win_line := line;
  elsif position('.' in g.board) = 0 then
    g.status := 'draw';
  else
    g.turn := case mark when 'X' then 'O' else 'X' end;
  end if;

  update public.games set
    board = g.board, turn = g.turn, status = g.status, winner = g.winner, win_line = g.win_line,
    x_name = g.x_name, o_device = g.o_device, o_name = g.o_name, last_pos = idx, updated_at = now()
  where id = g.id
  returning * into g;

  if g.status <> 'playing' then perform public.play_bonus(g.pet_code, nm); end if;
  return next g;
  return;
end $$;

-- Desiste: o outro ganha.
create or replace function public.forfeit_game(p_code text, p_game uuid, p_device text)
returns setof public.games
language plpgsql security definer set search_path = public as $$
declare
  g public.games;
  mine text;
begin
  select * into g from public.games where id = p_game and pet_code = upper(trim(p_code)) for update;
  if not found or g.status <> 'playing' then return; end if;
  mine := case when p_device = g.x_device then 'X' when p_device = g.o_device then 'O' end;
  if mine is null then raise exception 'você não está nesse jogo'; end if;

  update public.games set
    status = 'won', winner = case mine when 'X' then 'O' else 'X' end, forfeit = true, updated_at = now()
  where id = g.id
  returning * into g;
  return next g;
  return;
end $$;

-- ---------- tudo de uma vez ----------
-- O app chama isto a cada poucos segundos: Bobinho, recados ativos e o último jogo de cada tipo.
create or replace function public.get_state(p_code text)
returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'pet', to_jsonb(p) - 'notified_action_at' - 'last_alert_at',
    'notes', coalesce((
      select jsonb_agg(to_jsonb(n) - 'pet_code' order by n.created_at)
      from public.notes n where n.pet_code = p.code and n.expires_at > now()
    ), '[]'::jsonb),
    'games', coalesce((
      select jsonb_agg(to_jsonb(g) - 'pet_code')
      from (select distinct on (kind) * from public.games
            where pet_code = p.code order by kind, created_at desc) g
    ), '[]'::jsonb)
  )
  from public.pets p where p.code = upper(trim(p_code));
$$;

revoke execute on function public.play_bonus(text, text) from public, anon, authenticated;
grant execute on function public.rename_pet(text, text) to anon, authenticated;
grant execute on function public.send_note(text, text, text, text, int) to anon, authenticated;
grant execute on function public.delete_note(text, uuid, text) to anon, authenticated;
grant execute on function public.start_game(text, text, text, text) to anon, authenticated;
grant execute on function public.game_move(text, uuid, text, text, int) to anon, authenticated;
grant execute on function public.forfeit_game(text, uuid, text) to anon, authenticated;
grant execute on function public.get_state(text) to anon, authenticated;
