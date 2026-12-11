-- Cloud library sync table for cross-device playlists, likes, recent tracks, and blacklist.
create table if not exists public.user_libraries (
  user_id uuid primary key references auth.users (id) on delete cascade,
  data jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now()
);

alter table public.user_libraries enable row level security;

grant select, insert, update, delete on public.user_libraries to authenticated;

drop policy if exists "user_libraries_select_own" on public.user_libraries;
create policy "user_libraries_select_own"
  on public.user_libraries
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

drop policy if exists "user_libraries_insert_own" on public.user_libraries;
create policy "user_libraries_insert_own"
  on public.user_libraries
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

drop policy if exists "user_libraries_update_own" on public.user_libraries;
create policy "user_libraries_update_own"
  on public.user_libraries
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

drop policy if exists "user_libraries_delete_own" on public.user_libraries;
create policy "user_libraries_delete_own"
  on public.user_libraries
  for delete
  to authenticated
  using ((select auth.uid()) = user_id);
