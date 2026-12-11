-- =====================================================================
-- 0010_fix_ambiguous_uid.sql
-- Fix ambiguous column reference "uid" in claim_quest & change_username
-- after profiles.uid was added in 0006_uid_artist_tag_tg_link.sql.
-- =====================================================================

create or replace function public.claim_quest(p_quest_id uuid)
returns json
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  today date := public.quest_today();
  q public.user_quests;
  p public.profiles;
  all_claimed boolean;
  boosted boolean := false;
  new_streak int;
begin
  if v_uid is null then
    raise exception 'Требуется вход' using errcode = '42501';
  end if;

  select * into q from public.user_quests where id = p_quest_id and user_id = v_uid for update;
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
  where id = v_uid
  returning * into p;

  select count(*) = 3 and bool_and(claimed_at is not null) into all_claimed
  from public.user_quests where user_id = v_uid and quest_date = q.quest_date;

  if all_claimed and q.quest_date = today and p.last_streak_date is distinct from today then
    new_streak := case when p.last_streak_date = today - 1 then p.streak_days + 1 else 1 end;

    update public.profiles
    set streak_days = new_streak,
        last_streak_date = today,
        boost_role = case when role < 'vibe' then 'vibe'::public.user_role else boost_role end,
        boost_until = case when role < 'vibe' then now() + interval '24 hours' else boost_until end
    where id = v_uid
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

create or replace function public.change_username(p_new_username text)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  clean text := trim(coalesce(p_new_username, ''));
  p public.profiles;
  remaining interval;
  days_left int;
  hours_left int;
begin
  if v_uid is null then
    raise exception 'Требуется вход' using errcode = '42501';
  end if;

  if clean !~ '^[A-Za-z0-9_.]{3,24}$' then
    raise exception 'Ник: 3–24 символа (латиница, цифры, _ или .)' using errcode = '22023';
  end if;

  select * into p from public.profiles where id = v_uid for update;
  if not found then
    raise exception 'Профиль не найден' using errcode = 'P0002';
  end if;

  if lower(p.username) = lower(clean) then
    if p.username = clean then
      return clean;
    end if;
  end if;

  if p.username_changed_at is not null
     and now() < p.username_changed_at + interval '7 days' then
    remaining := (p.username_changed_at + interval '7 days') - now();
    days_left := floor(extract(epoch from remaining) / 86400)::int;
    hours_left := ceil((extract(epoch from remaining) - days_left * 86400) / 3600)::int;
    raise exception 'Менять ник можно раз в неделю (осталось % дн. % ч.)', days_left, hours_left
      using errcode = '42501';
  end if;

  if exists (
    select 1 from public.profiles
    where lower(username) = lower(clean) and id <> v_uid
  ) then
    raise exception 'Этот логин уже занят' using errcode = '23505';
  end if;

  update public.profiles
  set username = clean,
      username_changed_at = now()
  where id = v_uid;

  return clean;
end;
$$;

revoke all on function public.claim_quest(uuid) from public;
grant execute on function public.claim_quest(uuid) to authenticated;

revoke all on function public.change_username(text) from public;
grant execute on function public.change_username(text) to authenticated;
