-- Private per-conversation media storage for NEXO.
-- Files are visible only to authenticated members of the conversation.

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'conversation-media',
  'conversation-media',
  false,
  26214400,
  array[
    'image/jpeg', 'image/png', 'image/webp', 'image/heic',
    'video/mp4', 'video/quicktime',
    'application/pdf',
    'text/plain',
    'application/msword',
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'application/vnd.ms-excel',
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    'application/vnd.ms-powerpoint',
    'application/vnd.openxmlformats-officedocument.presentationml.presentation'
  ]
)
on conflict (id) do update
set public = false,
    file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

alter table public.messages
  add column attachment_path text,
  add column attachment_mime_type text,
  add column attachment_file_name text,
  add column attachment_size_bytes bigint;

alter table public.messages
  add constraint messages_attachment_metadata_complete check (
    (
      attachment_path is null
      and attachment_mime_type is null
      and attachment_file_name is null
      and attachment_size_bytes is null
    )
    or
    (
      attachment_path is not null
      and attachment_mime_type is not null
      and attachment_file_name is not null
      and attachment_size_bytes between 1 and 26214400
    )
  );

create policy conversation_media_select_members
  on storage.objects for select to authenticated
  using (
    bucket_id = 'conversation-media'
    and (storage.foldername(name))[1] ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
    and private.is_conversation_member(((storage.foldername(name))[1])::uuid)
  );

create policy conversation_media_insert_member_own_folder
  on storage.objects for insert to authenticated
  with check (
    bucket_id = 'conversation-media'
    and (storage.foldername(name))[1] ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
    and (storage.foldername(name))[2] = (select auth.uid())::text
    and private.is_conversation_member(((storage.foldername(name))[1])::uuid)
  );
