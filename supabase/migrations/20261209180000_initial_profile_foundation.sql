-- NEXO: first identity/profile foundation.
-- This migration intentionally excludes messages and encryption-sensitive schemas.
-- Profile rows are created by the authenticated iOS client after sign-in.

create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  username text unique,
  display_name text not null default 'NEXO user',
  bio text not null default '',
  avatar_storage_path text,
  banner_storage_path text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),

  constraint profiles_username_format
    check (
      username is null
      or (
        username = lower(username)
        and username ~ '^[a-z0-9_]{3,24}$'
      )
    ),
  constraint profiles_display_name_length
    check (char_length(display_name) between 1 and 40),
  constraint profiles_bio_length
    check (char_length(bio) <= 160)
);

comment on table public.profiles is
  'NEXO user profile. Until contact-aware profile access is implemented, rows are visible only to their owner.';
comment on column public.profiles.avatar_storage_path is
  'Path in a future private Supabase Storage bucket; never store a public URL here.';
comment on column public.profiles.banner_storage_path is
  'Path in a future private Supabase Storage bucket; never store a public URL here.';

create table public.user_preferences (
  id uuid primary key references auth.users (id) on delete cascade,
  language_code text not null default 'ru',
  theme_mode text not null default 'system',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),

  constraint user_preferences_language_code_format
    check (language_code ~ '^[a-z]{2}(-[A-Z]{2})?$'),
  constraint user_preferences_theme_mode
    check (theme_mode in ('system', 'light', 'dark'))
);

create table public.user_privacy_settings (
  id uuid primary key references auth.users (id) on delete cascade,
  profile_visibility text not null default 'contacts',
  online_status_visibility text not null default 'contacts',
  last_seen_visibility text not null default 'contacts',
  activity_visibility text not null default 'nobody',
  show_profile_visitors boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),

  constraint user_privacy_profile_visibility
    check (profile_visibility in ('everyone', 'contacts', 'nobody')),
  constraint user_privacy_online_visibility
    check (online_status_visibility in ('everyone', 'contacts', 'nobody')),
  constraint user_privacy_last_seen_visibility
    check (last_seen_visibility in ('everyone', 'contacts', 'nobody')),
  constraint user_privacy_activity_visibility
    check (activity_visibility in ('everyone', 'contacts', 'nobody'))
);

-- Every table in the exposed public schema must enforce row-level security.
alter table public.profiles enable row level security;
alter table public.user_preferences enable row level security;
alter table public.user_privacy_settings enable row level security;

-- Remove inherited/default table access, then grant only the operations needed
-- by signed-in users. No access is granted to the anon role.
revoke all on table public.profiles from public, anon, authenticated;
revoke all on table public.user_preferences from public, anon, authenticated;
revoke all on table public.user_privacy_settings from public, anon, authenticated;

grant usage on schema public to authenticated;
grant select, insert, update on table public.profiles to authenticated;
grant select, insert, update on table public.user_preferences to authenticated;
grant select, insert, update on table public.user_privacy_settings to authenticated;

-- Profiles remain owner-only until contact-aware visibility policies are added.
create policy "profiles_select_own"
  on public.profiles
  for select
  to authenticated
  using ((select auth.uid()) = id);

create policy "profiles_insert_own"
  on public.profiles
  for insert
  to authenticated
  with check ((select auth.uid()) = id);

create policy "profiles_update_own"
  on public.profiles
  for update
  to authenticated
  using ((select auth.uid()) = id)
  with check ((select auth.uid()) = id);

create policy "user_preferences_select_own"
  on public.user_preferences
  for select
  to authenticated
  using ((select auth.uid()) = id);

create policy "user_preferences_insert_own"
  on public.user_preferences
  for insert
  to authenticated
  with check ((select auth.uid()) = id);

create policy "user_preferences_update_own"
  on public.user_preferences
  for update
  to authenticated
  using ((select auth.uid()) = id)
  with check ((select auth.uid()) = id);

create policy "user_privacy_settings_select_own"
  on public.user_privacy_settings
  for select
  to authenticated
  using ((select auth.uid()) = id);

create policy "user_privacy_settings_insert_own"
  on public.user_privacy_settings
  for insert
  to authenticated
  with check ((select auth.uid()) = id);

create policy "user_privacy_settings_update_own"
  on public.user_privacy_settings
  for update
  to authenticated
  using ((select auth.uid()) = id)
  with check ((select auth.uid()) = id);
