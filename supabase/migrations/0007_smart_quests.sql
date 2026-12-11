-- =====================================================================
-- 0007_smart_quests.sql
-- 1. Remove fake/placeholder artists (Onde, Ander, 3 000, etc.) from trending_artists
-- 2. Populate only real artists as fallback for brand-new users
-- 3. Prioritize user's own listened artists for BOTH artist quests
-- 4. Scale XP and coins strictly proportionally to quest difficulty
-- =====================================================================

delete from public.trending_artists
where name in ('Onde', 'Ander', '3 000', 'Меткит', 'Fortuna', 'Королевский');

insert into public.trending_artists (name, weight, active) values
  ('Кишлак', 5, true),
  ('Тёмный принц', 5, true),
  ('Платина', 4, true),
  ('Lovv66', 4, true),
  ('Mayot', 4, true),
  ('Soda Luv', 4, true),
  ('Toxi$', 4, true),
  ('Kai Angel', 4, true),
  ('9mice', 4, true),
  ('Heronwater', 3, true),
  ('Bushido Zho', 3, true),
  ('ICEGERGERT', 3, true),
  ('OG Buda', 3, true),
  ('Yanix', 3, true),
  ('LiL PEEP', 4, true),
  ('Скриптонит', 4, true),
  ('MACAN', 3, true),
  ('Pharaoh', 4, true),
  ('SALUKI', 3, true),
  ('Miyagi & Эндшпиль', 4, true)
on conflict (name) do update
  set active = excluded.active,
      weight = excluded.weight;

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
  second_artist text;
  yesterday_personal text;
  n int;
  xp int;
  coins int;
  is_second_from_history boolean := false;
begin
  if uid is null then
    raise exception 'Требуется вход' using errcode = '42501';
  end if;

  if not exists (
    select 1 from public.user_quests where user_id = uid and quest_date = today
  ) then

    -- 1. Активность (награда строго зависит от сложности)
    if random() < 0.55 then
      n := (array[5, 8, 12])[1 + floor(random() * 3)::int];
      xp := case n when 5 then 50 when 8 then 85 else 130 end;
      coins := case n when 5 then 10 when 8 then 18 else 30 end;
      insert into public.user_quests (
        user_id, quest_date, slot, kind, title, target_value, reward_xp, reward_coins
      ) values (
        uid, today, 'activity', 'tracks_count',
        format('Послушай %s треков', n), n, xp, coins
      );
    else
      n := (array[15, 30])[1 + floor(random() * 2)::int];
      xp := case n when 15 then 75 else 145 end;
      coins := case n when 15 then 16 else 34 end;
      insert into public.user_quests (
        user_id, quest_date, slot, kind, title, target_value, reward_xp, reward_coins
      ) values (
        uid, today, 'activity', 'listen_seconds',
        format('Проведи в плеере %s минут', n), n * 60, xp, coins
      );
    end if;

    -- 2. Персональное: реальный артист из истории прослушиваний пользователя (30 дней)
    select target_artist into yesterday_personal
    from public.user_quests
    where user_id = uid and quest_date = today - 1 and slot = 'personal';

    select a into personal_artist
    from (
      select trim(split_part(artist, ',', 1)) as a, count(*) as c
      from public.listening_history
      where user_id = uid and counted and updated_at > now() - interval '30 days'
      group by 1
      order by c desc
      limit 8
    ) top
    where a <> ''
      and public.norm_artist(a) <> public.norm_artist(coalesce(yesterday_personal, ''))
    order by random()
    limit 1;

    -- Если вчерашний был единственным — всё равно берём его из истории пользователя
    if personal_artist is null then
      select trim(split_part(artist, ',', 1)) into personal_artist
      from public.listening_history
      where user_id = uid and counted and trim(split_part(artist, ',', 1)) <> ''
      group by 1
      order by count(*) desc
      limit 1;
    end if;

    -- 3. Второй слот: сначала другой реальный артист из истории ЭТОГО же пользователя
    select a into second_artist
    from (
      select trim(split_part(artist, ',', 1)) as a, count(*) as c
      from public.listening_history
      where user_id = uid and counted and updated_at > now() - interval '30 days'
      group by 1
      order by c desc
      limit 12
    ) top2
    where a <> ''
      and public.norm_artist(a) <> public.norm_artist(coalesce(personal_artist, ''))
    order by random()
    limit 1;

    if second_artist is not null then
      is_second_from_history := true;
    else
      -- Только если у пользователя пока меньше 2 прослушанных артистов — берём реального из пула
      select name into second_artist
      from public.trending_artists
      where active
        and public.norm_artist(name) <> public.norm_artist(coalesce(personal_artist, ''))
      order by -ln(1 - random()) / weight
      limit 1;
    end if;

    if personal_artist is null then
      select name into personal_artist
      from public.trending_artists
      where active
        and public.norm_artist(name) <> public.norm_artist(coalesce(second_artist, ''))
      order by -ln(1 - random()) / weight
      limit 1;
    end if;

    if personal_artist is not null then
      n := (array[2, 3, 5])[1 + floor(random() * 3)::int];
      xp := case n when 2 then 60 when 3 then 90 else 150 end;
      coins := case n when 2 then 12 when 3 then 20 else 35 end;
      insert into public.user_quests (
        user_id, quest_date, slot, kind, title, target_artist, target_value, reward_xp, reward_coins
      ) values (
        uid, today, 'personal', 'artist_tracks',
        format('Послушай %s %s %s', n, case when n = 5 then 'треков' else 'трека' end, personal_artist),
        personal_artist, n, xp, coins
      );
    end if;

    if second_artist is not null then
      n := (array[2, 4])[1 + floor(random() * 2)::int];
      xp := case n when 2 then 65 else 125 end;
      coins := case n when 2 then 14 else 28 end;
      insert into public.user_quests (
        user_id, quest_date, slot, kind, title, target_artist, target_value, reward_xp, reward_coins
      ) values (
        uid, today, 'trending', 'artist_tracks',
        case
          when is_second_from_history then format('Послушай %s трека %s', n, second_artist)
          else format('В тренде: послушай %s трека %s', n, second_artist)
        end,
        second_artist, n, xp, coins
      );
    end if;
  end if;

  return query
  select * from public.user_quests
  where user_id = uid and quest_date = today
  order by case slot when 'activity' then 0 when 'personal' then 1 else 2 end;
end;
$$;

-- Обновляем сегодняшние не начатые задания, чтобы сразу убрать фейковых артистов вроде Onde
delete from public.user_quests
where quest_date = public.quest_today()
  and progress = 0
  and claimed_at is null;
