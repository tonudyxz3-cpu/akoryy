-- =====================================================================
-- akoryy · 0003 · История прослушиваний и ежедневные задания
-- =====================================================================

-- Одна строка = одна сессия прослушивания трека (id генерирует клиент).
create table if not exists public.listening_history (
  id            uuid primary key,
  user_id       uuid not null references public.profiles (id) on delete cascade,
  track_id      text not null,
  title         text not null,
  artist        text not null,
  source        text,
  duration_sec  integer not null,
  listened_sec  integer not null default 0,
  counted       boolean not null default false,   -- прослушано >= 55%
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now()
);
create index if not exists listening_history_user_idx
  on public.listening_history (user_id, updated_at desc);

-- Пул актуальных артистов для трендовых заданий (редактирует админ).
create table if not exists public.trending_artists (
  name    text primary key,
  weight  integer not null default 1 check (weight between 1 and 100),
  active  boolean not null default true
);

insert into public.trending_artists (name, weight) values
  ('Меткит', 5), ('Тёмный принц', 5), ('Fortuna', 4), ('Onde', 4),
  ('Ander', 4), ('Королевский', 4), ('3 000', 3), ('Платина', 3),
  ('Lovv66', 3), ('Mayot', 3), ('Soda Luv', 3), ('Toxi$', 3),
  ('Kai Angel', 3), ('9mice', 3), ('Heronwater', 3), ('Bushido Zho', 2),
  ('ICEGERGERT', 2), ('Baby Melo', 2), ('Yanix', 2), ('OG Buda', 2)
on conflict (name) do nothing;

create table if not exists public.user_quests (
  id             uuid primary key default gen_random_uuid(),
  user_id        uuid not null references public.profiles (id) on delete cascade,
  quest_date     date not null,
  slot           text not null check (slot in ('activity', 'personal', 'trending')),
  kind           text not null check (kind in ('tracks_count', 'listen_seconds', 'artist_tracks')),
  title          text not null,
  target_artist  text,
  target_value   integer not null check (target_value > 0),
  progress       integer not null default 0,
  reward_xp      integer not null default 0,
  reward_coins   integer not null default 0,
  completed_at   timestamptz,
  claimed_at     timestamptz,
  created_at     timestamptz not null default now(),
  unique (user_id, quest_date, slot)
);
create index if not exists user_quests_user_date_idx on public.user_quests (user_id, quest_date);

-- ---------------------------------------------------------------------
-- RLS: только чтение своих данных; запись — через RPC
-- ---------------------------------------------------------------------
alter table public.listening_history enable row level security;
alter table public.user_quests enable row level security;
alter table public.trending_artists enable row level security;

drop policy if exists "own history read" on public.listening_history;
create policy "own history read" on public.listening_history
  for select to authenticated using (user_id = auth.uid() or public.is_admin());

drop policy if exists "own quests read" on public.user_quests;
create policy "own quests read" on public.user_quests
  for select to authenticated using (user_id = auth.uid() or public.is_admin());

drop policy if exists "trending read" on public.trending_artists;
create policy "trending read" on public.trending_artists
  for select to authenticated using (true);

revoke insert, update, delete on public.listening_history from anon, authenticated;
revoke insert, update, delete on public.user_quests from anon, authenticated;
revoke insert, update, delete on public.trending_artists from anon, authenticated;
grant select on public.listening_history, public.user_quests, public.trending_artists to authenticated;

-- ---------------------------------------------------------------------
-- Утилиты
-- ---------------------------------------------------------------------
create or replace function public.quest_today()
returns date language sql stable as $$
  select (now() at time zone 'Europe/Moscow')::date;
$$;

-- Нормализация имени артиста для сравнения: нижний регистр, ё→е, без пробелов/знаков.
create or replace function public.norm_artist(p text)
returns text language sql immutable as $$
  select regexp_replace(translate(lower(coalesce(p, '')), 'ё', 'е'), '[^a-zа-я0-9$]', '', 'g');
$$;

-- ---------------------------------------------------------------------
-- Генерация 3 заданий на сегодня (идемпотентно)
-- ---------------------------------------------------------------------
create or replace function public.ensure_daily_quests()
returns setof public.user_quests
language plpgsql
security definer
set search_path = public
as $$
declare
  uid uuid := auth.uid();
  today date := public.quest_today();
  personal_artist text;
  trending_artist text;
  yesterday_personal text;
  n int;
begin
  if uid is null then
    raise exception 'Требуется вход' using errcode = '42501';
  end if;

  if not exists (select 1 from public.user_quests where user_id = uid and quest_date = today) then

    -- 1. Активность
    if random() < 0.5 then
      n := (array[5, 8, 10])[1 + floor(random() * 3)::int];
      insert into public.user_quests (user_id, quest_date, slot, kind, title, target_value, reward_xp, reward_coins)
      values (uid, today, 'activity', 'tracks_count', format('Послушай %s треков', n), n, 40 + n * 2, 10);
    else
      n := (array[20, 30])[1 + floor(random() * 2)::int];
      insert into public.user_quests (user_id, quest_date, slot, kind, title, target_value, reward_xp, reward_coins)
      values (uid, today, 'activity', 'listen_seconds', format('Проведи в плеере %s минут', n), n * 60, 40 + n, 10);
    end if;

    -- 2. Персональное: любимые артисты за 14 дней (кроме вчерашнего)
    select target_artist into yesterday_personal
    from public.user_quests
    where user_id = uid and quest_date = today - 1 and slot = 'personal';

    select a into personal_artist
    from (
      select trim(split_part(artist, ',', 1)) as a, count(*) as c
      from public.listening_history
      where user_id = uid and counted and updated_at > now() - interval '14 days'
      group by 1
      order by c desc
      limit 5
    ) top
    where a <> '' and public.norm_artist(a) <> public.norm_artist(coalesce(yesterday_personal, ''))
    order by random()
    limit 1;

    -- 3. Трендовое: взвешенный случайный выбор, не совпадающий с персональным
    select name into trending_artist
    from public.trending_artists
    where active and public.norm_artist(name) <> public.norm_artist(coalesce(personal_artist, ''))
    order by -ln(1 - random()) / weight   -- взвешенная выборка
    limit 1;

    -- Если истории нет — персональный слот тоже берёт тренд (другого артиста)
    if personal_artist is null then
      select name into personal_artist
      from public.trending_artists
      where active and public.norm_artist(name) <> public.norm_artist(coalesce(trending_artist, ''))
      order by -ln(1 - random()) / weight
      limit 1;
    end if;

    if personal_artist is not null then
      insert into public.user_quests (user_id, quest_date, slot, kind, title, target_artist, target_value, reward_xp, reward_coins)
      values (uid, today, 'personal', 'artist_tracks',
              format('Послушай 3 трека %s', personal_artist), personal_artist, 3, 75, 15);
    end if;

    if trending_artist is not null then
      insert into public.user_quests (user_id, quest_date, slot, kind, title, target_artist, target_value, reward_xp, reward_coins)
      values (uid, today, 'trending', 'artist_tracks',
              format('В тренде: послушай 2 трека %s', trending_artist), trending_artist, 2, 75, 15);
    end if;
  end if;

  return query
  select * from public.user_quests
  where user_id = uid and quest_date = today
  order by case slot when 'activity' then 0 when 'personal' then 1 else 2 end;
end;
$$;

-- ---------------------------------------------------------------------
-- Учёт прослушивания (вызывается клиентом в начале, периодически и в конце)
-- Защита от накрутки:
--   * засчитывается только при listened >= 55% длительности (и трек >= 30 c);
--   * прирост listened_sec не может превышать реально прошедшее время;
--   * один трек засчитывается не чаще раза в 90 секунд.
-- Возвращает true, если в этом вызове трек был засчитан (клиент обновит задания).
-- ---------------------------------------------------------------------
create or replace function public.report_listen(
  p_session uuid,
  p_track_id text,
  p_title text,
  p_artist text,
  p_source text,
  p_duration_sec int,
  p_listened_sec int
)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare
  uid uuid := auth.uid();
  today date := public.quest_today();
  row_ public.listening_history;
  allowed int;
  new_listened int;
  delta int;
  counted_now boolean := false;
  dur int := greatest(coalesce(p_duration_sec, 0), 1);
begin
  if uid is null then
    return false;
  end if;

  select * into row_ from public.listening_history where id = p_session;

  if not found then
    insert into public.listening_history (id, user_id, track_id, title, artist, source, duration_sec, listened_sec)
    values (p_session, uid, left(p_track_id, 200), left(coalesce(p_title, ''), 300),
            left(coalesce(p_artist, ''), 300), left(p_source, 40), dur, 0)
    returning * into row_;
  elsif row_.user_id <> uid then
    raise exception 'Чужая сессия' using errcode = '42501';
  end if;

  -- Прирост не больше прошедшего реального времени (+5 c допуска) и не больше длительности
  allowed := row_.listened_sec + extract(epoch from (now() - row_.updated_at))::int + 5;
  new_listened := least(greatest(coalesce(p_listened_sec, 0), row_.listened_sec), allowed, dur + 5);
  delta := new_listened - row_.listened_sec;

  if not row_.counted
     and row_.duration_sec >= 30
     and new_listened >= ceil(row_.duration_sec * 0.55)
     and not exists (
       select 1 from public.listening_history
       where user_id = uid and track_id = row_.track_id and counted
         and updated_at > now() - interval '90 seconds'
     ) then
    counted_now := true;
  end if;

  update public.listening_history
  set listened_sec = new_listened,
      counted = counted or counted_now,
      updated_at = now()
  where id = p_session;

  -- Время в плеере
  if delta > 0 then
    update public.user_quests
    set progress = least(progress + delta, target_value),
        completed_at = case when completed_at is null and progress + delta >= target_value then now() else completed_at end
    where user_id = uid and quest_date = today and kind = 'listen_seconds' and completed_at is null;
  end if;

  if counted_now then
    -- Количество треков
    update public.user_quests
    set progress = least(progress + 1, target_value),
        completed_at = case when completed_at is null and progress + 1 >= target_value then now() else completed_at end
    where user_id = uid and quest_date = today and kind = 'tracks_count' and completed_at is null;

    -- Треки конкретного артиста (совпадение по нормализованному имени, учитывая фиты)
    update public.user_quests
    set progress = least(progress + 1, target_value),
        completed_at = case when completed_at is null and progress + 1 >= target_value then now() else completed_at end
    where user_id = uid and quest_date = today and kind = 'artist_tracks' and completed_at is null
      and public.norm_artist(row_.artist) like '%' || public.norm_artist(target_artist) || '%';
  end if;

  return counted_now;
end;
$$;

-- ---------------------------------------------------------------------
-- Получение награды. За 3/3 задания дня — стрик +1 и буст Vibe на 24 часа.
-- ---------------------------------------------------------------------
create or replace function public.claim_quest(p_quest_id uuid)
returns json
language plpgsql
security definer
set search_path = public
as $$
declare
  uid uuid := auth.uid();
  today date := public.quest_today();
  q public.user_quests;
  p public.profiles;
  all_claimed boolean;
  boosted boolean := false;
  new_streak int;
begin
  select * into q from public.user_quests where id = p_quest_id and user_id = uid for update;
  if not found then
    raise exception 'Задание не найдено' using errcode = 'P0002';
  end if;
  if q.completed_at is null then
    raise exception 'Задание ещё не выполнено' using errcode = 'P0001';
  end if;
  if q.claimed_at is not null then
    raise exception 'Награда уже получена' using errcode = 'P0001';
  end if;

  update public.user_quests set claimed_at = now() where id = q.id;
  update public.profiles
  set xp = xp + q.reward_xp, coins = coins + q.reward_coins
  where id = uid
  returning * into p;

  select count(*) = 3 and bool_and(claimed_at is not null) into all_claimed
  from public.user_quests where user_id = uid and quest_date = q.quest_date;

  if all_claimed and q.quest_date = today and p.last_streak_date is distinct from today then
    new_streak := case when p.last_streak_date = today - 1 then p.streak_days + 1 else 1 end;

    update public.profiles
    set streak_days = new_streak,
        last_streak_date = today,
        boost_role = case when role < 'vibe' then 'vibe'::public.user_role else boost_role end,
        boost_until = case when role < 'vibe' then now() + interval '24 hours' else boost_until end
    where id = uid
    returning * into p;

    boosted := p.role < 'vibe';
  end if;

  return json_build_object(
    'xp', p.xp,
    'coins', p.coins,
    'streak_days', p.streak_days,
    'reward_xp', q.reward_xp,
    'reward_coins', q.reward_coins,
    'all_done', coalesce(all_claimed, false),
    'boosted', boosted
  );
end;
$$;

-- Админ: управление пулом трендовых артистов
create or replace function public.admin_upsert_trending(p_name text, p_weight int default 3, p_active boolean default true)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.is_admin() then
    raise exception 'Доступ только для администратора' using errcode = '42501';
  end if;
  insert into public.trending_artists (name, weight, active)
  values (trim(p_name), least(greatest(p_weight, 1), 100), p_active)
  on conflict (name) do update set weight = excluded.weight, active = excluded.active;
end;
$$;

grant execute on function public.ensure_daily_quests() to authenticated;
grant execute on function public.report_listen(uuid, text, text, text, text, int, int) to authenticated;
grant execute on function public.claim_quest(uuid) to authenticated;
grant execute on function public.admin_upsert_trending(text, int, boolean) to authenticated;
