-- =====================================================================
-- 0008_quest_blacklist_filter.sql
-- 1. ensure_daily_quests(p_blocked_artists text[] default '{}') excludes
--    all blacklisted artists from both listening_history and trending_artists.
-- 2. reroll_blocked_artist_quests(p_blocked_artists text[]) immediately
--    replaces any today's unclaimed quest targeting a blacklisted artist
--    with a clean, non-blacklisted artist.
-- =====================================================================

drop function if exists public.ensure_daily_quests();

create or replace function public.ensure_daily_quests(
  p_blocked_artists text[] default '{}'
)
returns setof public.user_quests
language plpgsql
security definer
set search_path = public
as $$
declare
  uid uuid := auth.uid();
  today date := public.quest_today();
  blocked_norms text[];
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

  select coalesce(array_agg(distinct public.norm_artist(x)), '{}')
    into blocked_norms
  from unnest(coalesce(p_blocked_artists, '{}')) as x
  where public.norm_artist(x) <> '';

  if not exists (
    select 1 from public.user_quests where user_id = uid and quest_date = today
  ) then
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
      limit 12
    ) top
    where a <> ''
      and not (public.norm_artist(a) = any(blocked_norms))
      and public.norm_artist(a) <> public.norm_artist(coalesce(yesterday_personal, ''))
    order by random()
    limit 1;

    if personal_artist is null then
      select trim(split_part(artist, ',', 1)) into personal_artist
      from public.listening_history
      where user_id = uid
        and counted
        and trim(split_part(artist, ',', 1)) <> ''
        and not (public.norm_artist(trim(split_part(artist, ',', 1))) = any(blocked_norms))
      group by 1
      order by count(*) desc
      limit 1;
    end if;

    select a into second_artist
    from (
      select trim(split_part(artist, ',', 1)) as a, count(*) as c
      from public.listening_history
      where user_id = uid and counted and updated_at > now() - interval '30 days'
      group by 1
      order by c desc
      limit 16
    ) top2
    where a <> ''
      and not (public.norm_artist(a) = any(blocked_norms))
      and public.norm_artist(a) <> public.norm_artist(coalesce(personal_artist, ''))
    order by random()
    limit 1;

    if second_artist is not null then
      is_second_from_history := true;
    else
      select name into second_artist
      from public.trending_artists
      where active
        and not (public.norm_artist(name) = any(blocked_norms))
        and public.norm_artist(name) <> public.norm_artist(coalesce(personal_artist, ''))
      order by -ln(1 - random()) / weight
      limit 1;
    end if;

    if personal_artist is null then
      select name into personal_artist
      from public.trending_artists
      where active
        and not (public.norm_artist(name) = any(blocked_norms))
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

create or replace function public.reroll_blocked_artist_quests(
  p_blocked_artists text[] default '{}'
)
returns setof public.user_quests
language plpgsql
security definer
set search_path = public
as $$
declare
  uid uuid := auth.uid();
  today date := public.quest_today();
  blocked_norms text[];
  q record;
  other_norms text[];
  new_artist text;
  from_history boolean;
begin
  if uid is null then
    raise exception 'Требуется вход' using errcode = '42501';
  end if;

  select coalesce(array_agg(distinct public.norm_artist(x)), '{}')
    into blocked_norms
  from unnest(coalesce(p_blocked_artists, '{}')) as x
  where public.norm_artist(x) <> '';

  if array_length(blocked_norms, 1) is not null then
    for q in
      select * from public.user_quests
      where user_id = uid
        and quest_date = today
        and kind = 'artist_tracks'
        and claimed_at is null
        and target_artist is not null
        and public.norm_artist(target_artist) = any(blocked_norms)
    loop
      select coalesce(array_agg(public.norm_artist(target_artist)), '{}')
        into other_norms
      from public.user_quests
      where user_id = uid
        and quest_date = today
        and id <> q.id
        and target_artist is not null;

      new_artist := null;
      from_history := false;

      -- 1. Try a non-blocked real artist from user's listening history
      select a into new_artist
      from (
        select trim(split_part(artist, ',', 1)) as a, count(*) as c
        from public.listening_history
        where user_id = uid and counted and updated_at > now() - interval '30 days'
        group by 1
        order by c desc
        limit 20
      ) hist
      where a <> ''
        and not (public.norm_artist(a) = any(blocked_norms))
        and not (public.norm_artist(a) = any(other_norms))
      order by random()
      limit 1;

      if new_artist is not null then
        from_history := true;
      else
        -- 2. Fallback to a real non-blocked artist from trending_artists
        select name into new_artist
        from public.trending_artists
        where active
          and not (public.norm_artist(name) = any(blocked_norms))
          and not (public.norm_artist(name) = any(other_norms))
        order by -ln(1 - random()) / weight
        limit 1;
      end if;

      if new_artist is not null then
        update public.user_quests
        set target_artist = new_artist,
            title = case
              when q.slot = 'trending' and not from_history then
                format('В тренде: послушай %s %s %s', q.target_value, case when q.target_value = 5 then 'треков' else 'трека' end, new_artist)
              else
                format('Послушай %s %s %s', q.target_value, case when q.target_value = 5 then 'треков' else 'трека' end, new_artist)
            end,
            progress = 0,
            completed_at = null
        where id = q.id;
      end if;
    end loop;
  end if;

  return query
  select * from public.user_quests
  where user_id = uid and quest_date = today
  order by case slot when 'activity' then 0 when 'personal' then 1 else 2 end;
end;
$$;

grant execute on function public.ensure_daily_quests(text[]) to authenticated;
grant execute on function public.reroll_blocked_artist_quests(text[]) to authenticated;
