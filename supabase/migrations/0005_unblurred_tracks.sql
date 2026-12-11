-- Community cache for Anti-Blur (uncensored audio stream mappings)
create table if not exists public.unblurred_tracks (
  id                  bigint generated always as identity primary key,
  source_platform     text not null,
  source_track_id     text not null,
  target_platform     text not null,
  target_track_id     text not null,
  target_title        text,
  target_artist       text,
  target_duration_sec int,
  target_stream_url   text,
  confirmations_count int not null default 1,
  created_at          timestamptz not null default now(),
  updated_at          timestamptz not null default now(),
  constraint unblurred_tracks_unique_pair
    unique (source_platform, source_track_id, target_platform, target_track_id)
);

-- Fast lookup by source track ordered by highest community confirmations
create index if not exists idx_unblurred_tracks_lookup
  on public.unblurred_tracks (
    source_platform,
    source_track_id,
    confirmations_count desc,
    updated_at desc
  );

alter table public.unblurred_tracks enable row level security;

-- Everyone can read verified community mappings
drop policy if exists "Anyone can read unblurred_tracks" on public.unblurred_tracks;
create policy "Anyone can read unblurred_tracks"
  on public.unblurred_tracks
  for select
  to anon, authenticated
  using (true);

-- Safe upsert RPC that increments confirmations_count without exposing raw writes
create or replace function public.confirm_unblurred_track(
  p_source_platform     text,
  p_source_track_id     text,
  p_target_platform     text,
  p_target_track_id     text,
  p_target_title        text default null,
  p_target_artist       text default null,
  p_target_duration_sec int default null,
  p_target_stream_url   text default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if coalesce(trim(p_source_platform), '') = ''
     or coalesce(trim(p_source_track_id), '') = ''
     or coalesce(trim(p_target_platform), '') = ''
     or coalesce(trim(p_target_track_id), '') = '' then
    return;
  end if;

  insert into public.unblurred_tracks (
    source_platform,
    source_track_id,
    target_platform,
    target_track_id,
    target_title,
    target_artist,
    target_duration_sec,
    target_stream_url,
    confirmations_count,
    created_at,
    updated_at
  )
  values (
    left(trim(p_source_platform), 40),
    left(trim(p_source_track_id), 160),
    left(trim(p_target_platform), 40),
    left(trim(p_target_track_id), 160),
    left(coalesce(p_target_title, ''), 300),
    left(coalesce(p_target_artist, ''), 300),
    p_target_duration_sec,
    left(coalesce(p_target_stream_url, ''), 1000),
    1,
    now(),
    now()
  )
  on conflict (source_platform, source_track_id, target_platform, target_track_id)
  do update set
    confirmations_count = public.unblurred_tracks.confirmations_count + 1,
    target_title        = coalesce(nullif(excluded.target_title, ''), public.unblurred_tracks.target_title),
    target_artist       = coalesce(nullif(excluded.target_artist, ''), public.unblurred_tracks.target_artist),
    target_duration_sec = coalesce(excluded.target_duration_sec, public.unblurred_tracks.target_duration_sec),
    target_stream_url   = coalesce(nullif(excluded.target_stream_url, ''), public.unblurred_tracks.target_stream_url),
    updated_at          = now();
end;
$$;

grant execute on function public.confirm_unblurred_track(
  text, text, text, text, text, text, int, text
) to anon, authenticated;
