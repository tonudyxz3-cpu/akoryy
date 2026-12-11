-- =====================================================================
-- akoryy · 0001 · Профили и аккаунты
-- Применять в Supabase → SQL Editor по порядку (0001 → 0004).
-- =====================================================================

-- Роли по возрастанию доступа. Порядок значений enum = порядок сравнения,
-- поэтому `role >= 'hifi'` работает напрямую.
do $$ begin
  create type public.user_role as enum ('listener', 'vibe', 'hifi', 'legend', 'admin');
exception when duplicate_object then null; end $$;

create table if not exists public.profiles (
  id               uuid primary key references auth.users (id) on delete cascade,
  username         text not null,
  avatar_url       text,
  banner_url       text,
  accent_color     text,                                   -- '#RRGGBB', доступно с vibe
  role             public.user_role not null default 'listener',
  boost_role       public.user_role,                       -- временный буст (награда за задания)
  boost_until      timestamptz,
  xp               integer not null default 0,
  coins            integer not null default 0,
  streak_days      integer not null default 0,
  last_streak_date date,
  created_at       timestamptz not null default now(),
  constraint username_format check (username ~ '^[A-Za-z0-9_.]{3,24}$'),
  constraint accent_format check (accent_color is null or accent_color ~ '^#[0-9A-Fa-f]{6}$')
);

-- Уникальность логина без учёта регистра
create unique index if not exists profiles_username_lower_idx
  on public.profiles (lower(username));

-- ---------------------------------------------------------------------
-- Автосоздание профиля при регистрации (username из user metadata)
-- ---------------------------------------------------------------------
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.profiles (id, username)
  values (new.id, coalesce(new.raw_user_meta_data ->> 'username', 'user_' || substr(new.id::text, 1, 8)));
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- ---------------------------------------------------------------------
-- Вспомогательные функции для входа/регистрации
-- ---------------------------------------------------------------------
create or replace function public.username_available(p_username text)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select not exists (select 1 from public.profiles where lower(username) = lower(trim(p_username)));
$$;

-- Вход по логину: возвращает email, привязанный к логину (нужен для signInWithPassword).
create or replace function public.email_for_login(p_login text)
returns text
language sql
stable
security definer
set search_path = public, auth
as $$
  select u.email
  from public.profiles p
  join auth.users u on u.id = p.id
  where lower(p.username) = lower(trim(p_login))
  limit 1;
$$;

revoke all on function public.username_available(text) from public;
revoke all on function public.email_for_login(text) from public;
grant execute on function public.username_available(text) to anon, authenticated;
grant execute on function public.email_for_login(text) to anon, authenticated;

-- ---------------------------------------------------------------------
-- RLS
-- ---------------------------------------------------------------------
alter table public.profiles enable row level security;

drop policy if exists "profiles readable by authenticated" on public.profiles;
create policy "profiles readable by authenticated"
  on public.profiles for select
  to authenticated
  using (true);

drop policy if exists "users update own profile" on public.profiles;
create policy "users update own profile"
  on public.profiles for update
  to authenticated
  using (id = auth.uid())
  with check (id = auth.uid());

-- Колоночные права: клиент может менять ТОЛЬКО эти поля.
-- role / xp / coins / boost_* / streak_* меняются исключительно через RPC.
revoke insert, update, delete on public.profiles from anon, authenticated;
grant select on public.profiles to authenticated;
grant update (username, avatar_url, banner_url, accent_color) on public.profiles to authenticated;

-- ---------------------------------------------------------------------
-- Storage: аватары и баннеры (bucket `avatars`, путь <uid>/<file>)
-- ---------------------------------------------------------------------
insert into storage.buckets (id, name, public)
values ('avatars', 'avatars', true)
on conflict (id) do nothing;
