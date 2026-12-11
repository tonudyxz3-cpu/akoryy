-- =====================================================================
-- akoryy · 0004 · Приватные комнаты совместного прослушивания (Hi-Fi+)
-- =====================================================================

create table if not exists public.rooms (
  id                uuid primary key default gen_random_uuid(),
  code              text not null unique,
  name              text not null,
  host_id           uuid not null references public.profiles (id) on delete cascade,
  track             jsonb,                    -- сериализованный TrackItem
  is_playing        boolean not null default false,
  position_ms       integer not null default 0,
  state_updated_at  timestamptz not null default now(),
  closed            boolean not null default false,
  created_at        timestamptz not null default now()
);

create table if not exists public.room_members (
  room_id    uuid not null references public.rooms (id) on delete cascade,
  user_id    uuid not null references public.profiles (id) on delete cascade,
  joined_at  timestamptz not null default now(),
  primary key (room_id, user_id)
);

create or replace function public.is_room_member(p_room_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (select 1 from public.room_members where room_id = p_room_id and user_id = auth.uid());
$$;
grant execute on function public.is_room_member(uuid) to authenticated;

alter table public.rooms enable row level security;
alter table public.room_members enable row level security;

drop policy if exists "members read room" on public.rooms;
create policy "members read room" on public.rooms
  for select to authenticated using (public.is_room_member(id));

drop policy if exists "host updates room" on public.rooms;
create policy "host updates room" on public.rooms
  for update to authenticated
  using (host_id = auth.uid() and not closed)
  with check (host_id = auth.uid());

drop policy if exists "members read members" on public.room_members;
create policy "members read members" on public.room_members
  for select to authenticated using (public.is_room_member(room_id));

revoke insert, update, delete on public.rooms from anon, authenticated;
revoke insert, update, delete on public.room_members from anon, authenticated;
grant select on public.rooms, public.room_members to authenticated;
-- Хост может обновлять только состояние воспроизведения
grant update (track, is_playing, position_ms, name) on public.rooms to authenticated;

-- Серверная отметка времени состояния (клиент не может её подделать)
create or replace function public.touch_room_state()
returns trigger language plpgsql as $$
begin
  new.state_updated_at := now();
  return new;
end;
$$;
drop trigger if exists touch_room_state on public.rooms;
create trigger touch_room_state before update on public.rooms
  for each row execute function public.touch_room_state();

-- Создать комнату (только Hi-Fi и выше)
create or replace function public.create_room(p_name text)
returns public.rooms
language plpgsql
security definer
set search_path = public
as $$
declare
  uid uuid := auth.uid();
  new_code text;
  r public.rooms;
begin
  if uid is null or not public.has_min_role('hifi') then
    raise exception 'Комнаты доступны с роли Hi-Fi' using errcode = '42501';
  end if;

  -- Закрываем прежние комнаты этого хоста
  update public.rooms set closed = true where host_id = uid and not closed;

  loop
    -- Алфавит без похожих символов (0/O, 1/I/L)
    select string_agg(substr('ABCDEFGHJKMNPQRSTUVWXYZ23456789', 1 + floor(random() * 31)::int, 1), '')
      into new_code
      from generate_series(1, 6);
    exit when not exists (select 1 from public.rooms where code = new_code);
  end loop;

  insert into public.rooms (code, name, host_id)
  values (new_code, left(coalesce(nullif(trim(p_name), ''), 'Комната'), 40), uid)
  returning * into r;

  insert into public.room_members (room_id, user_id) values (r.id, uid);
  return r;
end;
$$;

-- Войти по коду-приглашению (любой авторизованный — друзья могут быть listener)
create or replace function public.join_room(p_code text)
returns public.rooms
language plpgsql
security definer
set search_path = public
as $$
declare
  uid uuid := auth.uid();
  r public.rooms;
begin
  if uid is null then
    raise exception 'Требуется вход' using errcode = '42501';
  end if;

  select * into r from public.rooms where code = upper(trim(p_code)) and not closed;
  if not found then
    raise exception 'Комната не найдена или закрыта' using errcode = 'P0002';
  end if;

  if (select count(*) from public.room_members where room_id = r.id) >= 20
     and not exists (select 1 from public.room_members where room_id = r.id and user_id = uid) then
    raise exception 'Комната заполнена (максимум 20)' using errcode = 'P0001';
  end if;

  insert into public.room_members (room_id, user_id) values (r.id, uid)
  on conflict do nothing;
  return r;
end;
$$;

create or replace function public.leave_room(p_room_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  delete from public.room_members where room_id = p_room_id and user_id = auth.uid();
  -- Хост ушёл — комната закрывается
  update public.rooms set closed = true where id = p_room_id and host_id = auth.uid();
end;
$$;

create or replace function public.room_member_list(p_room_id uuid)
returns table (user_id uuid, username text, avatar_url text, role public.user_role, joined_at timestamptz)
language sql
stable
security definer
set search_path = public
as $$
  select m.user_id, p.username, p.avatar_url, public.effective_role(p.id), m.joined_at
  from public.room_members m
  join public.profiles p on p.id = m.user_id
  where m.room_id = p_room_id and public.is_room_member(p_room_id)
  order by m.joined_at;
$$;

grant execute on function public.create_room(text) to authenticated;
grant execute on function public.join_room(text) to authenticated;
grant execute on function public.leave_room(uuid) to authenticated;
grant execute on function public.room_member_list(uuid) to authenticated;

-- Realtime: изменения комнат и участников приходят клиентам (с учётом RLS)
do $$ begin
  alter publication supabase_realtime add table public.rooms;
exception when duplicate_object then null; end $$;
do $$ begin
  alter publication supabase_realtime add table public.room_members;
exception when duplicate_object then null; end $$;
