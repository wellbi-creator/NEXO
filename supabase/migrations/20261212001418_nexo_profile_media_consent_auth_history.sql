-- NEXO profile media, legal consent records, and authorization history.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'profile-media',
  'profile-media',
  true,
  8388608,
  array['image/jpeg', 'image/png', 'image/webp']
)
on conflict (id) do update
set public = excluded.public,
    file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

create policy "nexo_profile_media_insert_own_folder"
on storage.objects
for insert
to authenticated
with check (
  bucket_id = 'profile-media'
  and (storage.foldername(name))[1] = (select auth.uid())::text
);

create policy "nexo_profile_media_delete_own_folder"
on storage.objects
for delete
to authenticated
using (
  bucket_id = 'profile-media'
  and (storage.foldername(name))[1] = (select auth.uid())::text
);

create table public.user_consents (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  privacy_version text not null,
  processing_version text not null,
  accepted_at timestamptz not null default now()
);

alter table public.user_consents enable row level security;
revoke all on table public.user_consents from public, anon, authenticated;
grant select, insert on table public.user_consents to authenticated;

create policy "user_consents_select_own"
on public.user_consents
for select
to authenticated
using ((select auth.uid()) = user_id);

create policy "user_consents_insert_own"
on public.user_consents
for insert
to authenticated
with check (
  (select auth.uid()) = user_id
  and length(privacy_version) > 0
  and length(processing_version) > 0
);

create table public.user_auth_events (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  provider text not null,
  device_name text not null,
  os_version text not null,
  created_at timestamptz not null default now(),
  constraint user_auth_events_device_name_length check (char_length(device_name) between 1 and 80),
  constraint user_auth_events_os_version_length check (char_length(os_version) between 1 and 40)
);

create index user_auth_events_user_created_idx
on public.user_auth_events (user_id, created_at desc);

alter table public.user_auth_events enable row level security;
revoke all on table public.user_auth_events from public, anon, authenticated;
grant select, insert on table public.user_auth_events to authenticated;

create policy "user_auth_events_select_own"
on public.user_auth_events
for select
to authenticated
using ((select auth.uid()) = user_id);

create policy "user_auth_events_insert_own"
on public.user_auth_events
for insert
to authenticated
with check ((select auth.uid()) = user_id);
