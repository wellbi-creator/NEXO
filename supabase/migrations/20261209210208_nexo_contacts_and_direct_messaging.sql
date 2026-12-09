-- NEXO contacts and direct messaging foundation.
-- v1 message bodies are server-readable plain text, not end-to-end encrypted.

create schema if not exists private;
revoke all on schema private from public, anon;
grant usage on schema private to authenticated;

create table public.contact_requests (
  id uuid primary key default gen_random_uuid(),
  sender_id uuid not null references auth.users(id) on delete cascade,
  recipient_id uuid not null references auth.users(id) on delete cascade,
  status text not null default 'pending',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint contact_requests_not_self check (sender_id <> recipient_id),
  constraint contact_requests_status check (status in ('pending', 'accepted', 'declined')),
  constraint contact_requests_pair_unique unique (sender_id, recipient_id)
);
create index contact_requests_recipient_status_idx
  on public.contact_requests(recipient_id, status, created_at desc);
create index contact_requests_sender_status_idx
  on public.contact_requests(sender_id, status, created_at desc);

create table public.conversations (
  id uuid primary key default gen_random_uuid(),
  type text not null default 'direct',
  direct_key text,
  created_by uuid not null references auth.users(id) on delete restrict,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint conversations_type check (type in ('direct', 'group')),
  constraint conversations_direct_key_shape check (
    (type = 'direct' and direct_key is not null) or
    (type = 'group' and direct_key is null)
  )
);
create unique index conversations_direct_key_unique
  on public.conversations(direct_key) where type = 'direct';

create table public.conversation_members (
  conversation_id uuid not null references public.conversations(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  member_role text not null default 'member',
  joined_at timestamptz not null default now(),
  last_read_at timestamptz,
  primary key (conversation_id, user_id),
  constraint conversation_members_role check (member_role in ('member', 'admin'))
);
create index conversation_members_user_idx
  on public.conversation_members(user_id, joined_at desc);

create table public.messages (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null,
  sender_id uuid not null,
  content text not null,
  created_at timestamptz not null default now(),
  constraint messages_content_length check (char_length(content) between 1 and 4000),
  constraint messages_sender_is_member
    foreign key (conversation_id, sender_id)
    references public.conversation_members(conversation_id, user_id)
    on delete cascade
);
create index messages_conversation_created_idx
  on public.messages(conversation_id, created_at desc, id desc);

alter table public.contact_requests enable row level security;
alter table public.conversations enable row level security;
alter table public.conversation_members enable row level security;
alter table public.messages enable row level security;

revoke all on table public.contact_requests, public.conversations,
  public.conversation_members, public.messages from public, anon, authenticated;
grant select on public.contact_requests, public.conversations,
  public.conversation_members, public.messages to authenticated;
grant update (last_read_at) on public.conversation_members to authenticated;
grant insert on public.messages to authenticated;

create or replace function private.is_conversation_member(p_conversation_id uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
  select auth.uid() is not null and exists (
    select 1 from public.conversation_members cm
    where cm.conversation_id = p_conversation_id and cm.user_id = auth.uid()
  );
$$;

create or replace function private.is_contact(p_other_user_id uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
  select auth.uid() is not null and exists (
    select 1 from public.contact_requests cr
    where cr.status = 'accepted' and (
      (cr.sender_id = auth.uid() and cr.recipient_id = p_other_user_id)
      or (cr.recipient_id = auth.uid() and cr.sender_id = p_other_user_id)
    )
  );
$$;

revoke all on function private.is_conversation_member(uuid) from public, anon;
revoke all on function private.is_contact(uuid) from public, anon;
grant execute on function private.is_conversation_member(uuid) to authenticated;
grant execute on function private.is_contact(uuid) to authenticated;

create policy contact_requests_select_participant
  on public.contact_requests for select to authenticated
  using ((select auth.uid()) in (sender_id, recipient_id));
create policy conversations_select_member
  on public.conversations for select to authenticated
  using (private.is_conversation_member(id));
create policy conversation_members_select_member
  on public.conversation_members for select to authenticated
  using (private.is_conversation_member(conversation_id));
create policy conversation_members_update_own_read_marker
  on public.conversation_members for update to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);
create policy messages_select_member
  on public.messages for select to authenticated
  using (private.is_conversation_member(conversation_id));
create policy messages_insert_as_member
  on public.messages for insert to authenticated
  with check (sender_id = (select auth.uid())
    and private.is_conversation_member(conversation_id));

-- Initial RPC definitions are replaced by SECURITY INVOKER wrappers in the
-- following migration; privileged implementations live in the unexposed schema.
create or replace function public.search_users(p_query text)
returns table (user_id uuid, username text, display_name text)
language plpgsql stable security definer set search_path = ''
as $$
declare v_query text := lower(trim(coalesce(p_query, '')));
begin
  if auth.uid() is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  if char_length(v_query) < 3 or char_length(v_query) > 24
     or v_query !~ '^[a-z0-9_]+$' then return; end if;
  return query
    select p.id, p.username, p.display_name
    from public.profiles p
    left join public.user_privacy_settings ups on ups.id = p.id
    where p.id <> auth.uid()
      and p.username is not null
      and left(p.username, char_length(v_query)) = v_query
      and (
        coalesce(ups.profile_visibility, 'contacts') = 'everyone'
        or (coalesce(ups.profile_visibility, 'contacts') = 'contacts'
            and private.is_contact(p.id))
      )
    order by p.username limit 20;
end;
$$;

create or replace function public.request_contact_by_username(p_username text)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  v_user_id uuid;
  v_request_id uuid;
  v_username text := lower(trim(coalesce(p_username, '')));
begin
  if auth.uid() is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  if v_username !~ '^[a-z0-9_]{3,24}$' then
    raise exception 'Invalid username' using errcode = '22023';
  end if;
  select p.id into v_user_id from public.profiles p where p.username = v_username;
  if v_user_id is null or v_user_id = auth.uid() then
    raise exception 'User not found' using errcode = 'P0002';
  end if;
  insert into public.contact_requests(sender_id, recipient_id)
  values (auth.uid(), v_user_id)
  on conflict (sender_id, recipient_id)
  do update set updated_at = public.contact_requests.updated_at
  returning id into v_request_id;
  return v_request_id;
end;
$$;

create or replace function public.respond_contact_request(p_request_id uuid, p_accept boolean)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare v_request_id uuid;
begin
  if auth.uid() is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  update public.contact_requests
  set status = case when p_accept then 'accepted' else 'declined' end, updated_at = now()
  where id = p_request_id and recipient_id = auth.uid() and status = 'pending'
  returning id into v_request_id;
  if v_request_id is null then
    raise exception 'Request not found or already handled' using errcode = 'P0002';
  end if;
  return v_request_id;
end;
$$;

create or replace function public.create_direct_conversation(p_other_user_id uuid)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_direct_key text;
  v_conversation_id uuid;
begin
  if v_user_id is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  if p_other_user_id is null or p_other_user_id = v_user_id then
    raise exception 'Invalid conversation participant' using errcode = '22023';
  end if;
  if not private.is_contact(p_other_user_id) then
    raise exception 'A contact relationship is required' using errcode = '42501';
  end if;
  v_direct_key := least(v_user_id::text, p_other_user_id::text)
    || ':' || greatest(v_user_id::text, p_other_user_id::text);
  insert into public.conversations(type, direct_key, created_by)
  values ('direct', v_direct_key, v_user_id)
  on conflict (direct_key) where type = 'direct'
  do update set updated_at = public.conversations.updated_at
  returning id into v_conversation_id;
  insert into public.conversation_members(conversation_id, user_id, member_role)
  values (v_conversation_id, v_user_id, 'member'),
         (v_conversation_id, p_other_user_id, 'member')
  on conflict (conversation_id, user_id) do nothing;
  return v_conversation_id;
end;
$$;

revoke all on function public.search_users(text) from public, anon;
revoke all on function public.request_contact_by_username(text) from public, anon;
revoke all on function public.respond_contact_request(uuid, boolean) from public, anon;
revoke all on function public.create_direct_conversation(uuid) from public, anon;
grant execute on function public.search_users(text) to authenticated;
grant execute on function public.request_contact_by_username(text) to authenticated;
grant execute on function public.respond_contact_request(uuid, boolean) to authenticated;
grant execute on function public.create_direct_conversation(uuid) to authenticated;

comment on table public.messages is
  'NEXO message records. Current v1 content is server-readable and is not end-to-end encrypted.';
comment on column public.messages.content is
  'Plain text v1 message body. Replace with an audited E2EE envelope before claiming end-to-end encryption.';

do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'messages'
  ) then
    alter publication supabase_realtime add table public.messages;
  end if;
end;
$$;
