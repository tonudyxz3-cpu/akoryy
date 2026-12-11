-- =====================================================================
-- akoryy · 0002 · Роли, защита и админ-панель
-- =====================================================================

-- Эффективная роль = максимум из базовой роли и активного буста.
create or replace function public.effective_role(p_uid uuid)
returns public.user_role
language sql
stable
security definer
set search_path = public
as $$
  select case
           when p.boost_role is not null and p.boost_until > now() and p.boost_role > p.role
             then p.boost_role
           else p.role
         end
  from public.profiles p
  where p.id = p_uid;
$$;

create or replace function public.has_min_role(p_required public.user_role)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(public.effective_role(auth.uid()) >= p_required, false);
$$;

-- Админ определяется ТОЛЬКО по базовой роли (буст не даёт админку).
create or replace function public.is_admin()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (select 1 from public.profiles where id = auth.uid() and role = 'admin');
$$;

grant execute on function public.effective_role(uuid) to authenticated;
grant execute on function public.has_min_role(public.user_role) to authenticated;
grant execute on function public.is_admin() to authenticated;

-- ---------------------------------------------------------------------
-- Второй рубеж защиты: триггер запрещает клиенту менять служебные поля
-- и проверяет привилегии для кастомизации, даже если колоночные права
-- когда-нибудь случайно расширят.
-- Внутри security definer RPC current_user = владелец функции, поэтому
-- легитимные изменения из RPC и из SQL Editor проходят.
-- ---------------------------------------------------------------------
create or replace function public.guard_profile_update()
returns trigger
language plpgsql
set search_path = public
as $$
declare
  eff public.user_role;
begin
  if current_user not in ('authenticated', 'anon') then
    return new;
  end if;

  if new.role is distinct from old.role
     or new.boost_role is distinct from old.boost_role
     or new.boost_until is distinct from old.boost_until
     or new.xp is distinct from old.xp
     or new.coins is distinct from old.coins
     or new.streak_days is distinct from old.streak_days
     or new.last_streak_date is distinct from old.last_streak_date
     or new.created_at is distinct from old.created_at then
    raise exception 'Изменение этого поля запрещено' using errcode = '42501';
  end if;

  eff := public.effective_role(old.id);

  if new.accent_color is distinct from old.accent_color
     and new.accent_color is not null and eff < 'vibe' then
    raise exception 'Акцентный цвет доступен с роли Vibe' using errcode = '42501';
  end if;

  if new.banner_url is distinct from old.banner_url
     and new.banner_url is not null and eff < 'legend' then
    raise exception 'Баннер профиля доступен с роли Legend' using errcode = '42501';
  end if;

  if new.avatar_url is distinct from old.avatar_url
     and new.avatar_url ilike '%.gif%' and eff < 'legend' then
    raise exception 'Анимированный аватар доступен с роли Legend' using errcode = '42501';
  end if;

  return new;
end;
$$;

drop trigger if exists guard_profile_update on public.profiles;
create trigger guard_profile_update
  before update on public.profiles
  for each row execute function public.guard_profile_update();

-- ---------------------------------------------------------------------
-- Storage-политики: писать можно только в свою папку; GIF — только legend+
-- ---------------------------------------------------------------------
drop policy if exists "avatars public read" on storage.objects;
create policy "avatars public read"
  on storage.objects for select
  using (bucket_id = 'avatars');

drop policy if exists "avatars own insert" on storage.objects;
create policy "avatars own insert"
  on storage.objects for insert
  to authenticated
  with check (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = auth.uid()::text
    and (lower(storage.extension(name)) <> 'gif' or public.has_min_role('legend'))
  );

drop policy if exists "avatars own update" on storage.objects;
create policy "avatars own update"
  on storage.objects for update
  to authenticated
  using (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text);

drop policy if exists "avatars own delete" on storage.objects;
create policy "avatars own delete"
  on storage.objects for delete
  to authenticated
  using (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text);

-- ---------------------------------------------------------------------
-- Админ-RPC
-- ---------------------------------------------------------------------
create or replace function public.admin_search_users(p_query text default '', p_limit int default 50)
returns table (
  id uuid,
  username text,
  avatar_url text,
  role public.user_role,
  boost_role public.user_role,
  boost_until timestamptz,
  xp int,
  coins int,
  streak_days int,
  created_at timestamptz,
  listens_total bigint,
  last_active timestamptz
)
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  if not public.is_admin() then
    raise exception 'Доступ только для администратора' using errcode = '42501';
  end if;

  return query
  select p.id, p.username, p.avatar_url, p.role, p.boost_role, p.boost_until,
         p.xp, p.coins, p.streak_days, p.created_at,
         coalesce(h.cnt, 0) as listens_total,
         h.last_at as last_active
  from public.profiles p
  left join lateral (
    select count(*) filter (where lh.counted) as cnt, max(lh.updated_at) as last_at
    from public.listening_history lh
    where lh.user_id = p.id
  ) h on true
  where coalesce(p_query, '') = '' or p.username ilike '%' || p_query || '%'
  order by p.created_at desc
  limit least(greatest(p_limit, 1), 200);
end;
$$;

create or replace function public.admin_set_role(p_user_id uuid, p_role public.user_role)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.is_admin() then
    raise exception 'Доступ только для администратора' using errcode = '42501';
  end if;
  if p_user_id = auth.uid() and p_role <> 'admin' then
    raise exception 'Нельзя снять роль admin с самого себя' using errcode = '42501';
  end if;
  update public.profiles set role = p_role where id = p_user_id;
end;
$$;

create or replace function public.admin_stats()
returns json
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  today date := (now() at time zone 'Europe/Moscow')::date;
  result json;
begin
  if not public.is_admin() then
    raise exception 'Доступ только для администратора' using errcode = '42501';
  end if;

  select json_build_object(
    'users_total',      (select count(*) from public.profiles),
    'users_new_7d',     (select count(*) from public.profiles where created_at > now() - interval '7 days'),
    'by_role',          (select coalesce(json_object_agg(role, cnt), '{}'::json)
                         from (select role, count(*) cnt from public.profiles group by role) r),
    'active_today',     (select count(distinct user_id) from public.listening_history
                         where (updated_at at time zone 'Europe/Moscow')::date = today),
    'listens_today',    (select count(*) from public.listening_history
                         where counted and (updated_at at time zone 'Europe/Moscow')::date = today),
    'quests_done_today',(select count(*) from public.user_quests
                         where quest_date = today and completed_at is not null),
    'active_rooms',     (select count(*) from public.rooms where not closed)
  ) into result;

  return result;
end;
$$;

grant execute on function public.admin_search_users(text, int) to authenticated;
grant execute on function public.admin_set_role(uuid, public.user_role) to authenticated;
grant execute on function public.admin_stats() to authenticated;
