-- Secure group conversations for NEXO.
-- Group membership and administration are enforced by private RPCs; clients cannot
-- directly mutate conversation metadata or membership rows.

alter table public.conversations
  add column group_name text,
  add column group_avatar_path text;

alter table public.conversations
  add constraint conversations_group_name_check
  check (
    (type <> 'group' or kind = 'personal_storage' or
      (group_name is not null and char_length(btrim(group_name)) between 1 and 48))
  );

create index conversations_group_type_updated_idx
  on public.conversations(type, updated_at desc)
  where type = 'group' and kind = 'regular';

create or replace function private.create_group(p_name text, p_member_ids uuid[])
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_name text := btrim(coalesce(p_name, ''));
  v_conversation_id uuid;
  v_member_count integer;
begin
  if v_user_id is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  if char_length(v_name) not between 1 and 48 then
    raise exception 'Group name must contain 1 to 48 characters' using errcode = '22023';
  end if;

  select count(distinct member_id) into v_member_count
  from unnest(coalesce(p_member_ids, array[]::uuid[])) as members(member_id)
  where member_id is not null and member_id <> v_user_id;
  if v_member_count < 1 or v_member_count > 49 then
    raise exception 'A group needs 1 to 49 other members' using errcode = '22023';
  end if;

  if exists (
    select 1
    from unnest(coalesce(p_member_ids, array[]::uuid[])) as members(member_id)
    where member_id is null or member_id = v_user_id
       or not private.is_contact(member_id)
  ) then
    raise exception 'Every group participant must be an accepted contact' using errcode = '42501';
  end if;

  insert into public.conversations(type, direct_key, created_by, kind, group_name)
  values ('group', null, v_user_id, 'regular', v_name)
  returning id into v_conversation_id;

  insert into public.conversation_members(conversation_id, user_id, member_role)
  values (v_conversation_id, v_user_id, 'admin');

  insert into public.conversation_members(conversation_id, user_id, member_role)
  select v_conversation_id, member_id, 'member'
  from (
    select distinct member_id from unnest(coalesce(p_member_ids, array[]::uuid[])) as members(member_id)
  ) selected_members
  where member_id <> v_user_id;

  return v_conversation_id;
end;
$$;

create or replace function private.update_group_info(
  p_conversation_id uuid,
  p_name text,
  p_avatar_path text default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_name text := btrim(coalesce(p_name, ''));
begin
  if v_user_id is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  if char_length(v_name) not between 1 and 48 then
    raise exception 'Group name must contain 1 to 48 characters' using errcode = '22023';
  end if;
  if not exists (
    select 1 from public.conversations c
    join public.conversation_members cm on cm.conversation_id = c.id
    where c.id = p_conversation_id and c.type = 'group' and c.kind = 'regular'
      and cm.user_id = v_user_id and cm.member_role = 'admin'
  ) then
    raise exception 'Group administrator permission required' using errcode = '42501';
  end if;
  if p_avatar_path is not null and
     p_avatar_path not like lower(p_conversation_id::text) || '/' || lower(v_user_id::text) || '/%' then
    raise exception 'Invalid group avatar path' using errcode = '22023';
  end if;

  update public.conversations
  set group_name = v_name,
      group_avatar_path = coalesce(p_avatar_path, group_avatar_path),
      updated_at = now()
  where id = p_conversation_id;
end;
$$;

create or replace function private.add_group_members(p_conversation_id uuid, p_member_ids uuid[])
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_added integer;
  v_requested integer;
  v_current integer;
begin
  if v_user_id is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  if not exists (
    select 1 from public.conversations c
    join public.conversation_members cm on cm.conversation_id = c.id
    where c.id = p_conversation_id and c.type = 'group' and c.kind = 'regular'
      and cm.user_id = v_user_id and cm.member_role = 'admin'
  ) then
    raise exception 'Group administrator permission required' using errcode = '42501';
  end if;

  select count(distinct member_id) into v_requested
  from unnest(coalesce(p_member_ids, array[]::uuid[])) as members(member_id)
  where member_id is not null and member_id <> v_user_id;
  if v_requested = 0 then return 0; end if;
  if exists (
    select 1 from unnest(coalesce(p_member_ids, array[]::uuid[])) as members(member_id)
    where member_id is null or member_id = v_user_id
       or not private.is_contact(member_id)
  ) then
    raise exception 'Every new participant must be an accepted contact' using errcode = '42501';
  end if;

  select count(*) into v_current
  from public.conversation_members where conversation_id = p_conversation_id;
  if v_current + v_requested > 50 then
    raise exception 'Group limit is 50 members' using errcode = '22023';
  end if;

  insert into public.conversation_members(conversation_id, user_id, member_role)
  select p_conversation_id, member_id, 'member'
  from (
    select distinct member_id from unnest(coalesce(p_member_ids, array[]::uuid[])) as members(member_id)
  ) selected_members
  where member_id <> v_user_id
  on conflict (conversation_id, user_id) do nothing;
  get diagnostics v_added = row_count;
  return v_added;
end;
$$;

create or replace function private.set_group_member_role(
  p_conversation_id uuid,
  p_member_id uuid,
  p_role text
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
begin
  if v_user_id is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  if p_role is null or p_role not in ('admin', 'member') or p_member_id = v_user_id then
    raise exception 'Invalid role change' using errcode = '22023';
  end if;
  if not exists (
    select 1 from public.conversations c
    join public.conversation_members cm on cm.conversation_id = c.id
    where c.id = p_conversation_id and c.type = 'group' and c.kind = 'regular'
      and cm.user_id = v_user_id and cm.member_role = 'admin'
  ) then
    raise exception 'Group administrator permission required' using errcode = '42501';
  end if;
  update public.conversation_members
  set member_role = p_role
  where conversation_id = p_conversation_id and user_id = p_member_id;
  if not found then
    raise exception 'Group member not found' using errcode = 'P0002';
  end if;
  if p_role = 'member' and not exists (
    select 1 from public.conversation_members
    where conversation_id = p_conversation_id and member_role = 'admin'
  ) then
    raise exception 'A group must have at least one administrator' using errcode = '23514';
  end if;
end;
$$;

create or replace function private.remove_group_member(p_conversation_id uuid, p_member_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
begin
  if v_user_id is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  if p_member_id = v_user_id then
    raise exception 'Use leave_group to leave your own group' using errcode = '22023';
  end if;
  if not exists (
    select 1 from public.conversations c
    join public.conversation_members cm on cm.conversation_id = c.id
    where c.id = p_conversation_id and c.type = 'group' and c.kind = 'regular'
      and cm.user_id = v_user_id and cm.member_role = 'admin'
  ) then
    raise exception 'Group administrator permission required' using errcode = '42501';
  end if;
  delete from public.conversation_members
  where conversation_id = p_conversation_id and user_id = p_member_id;
  if not found then
    raise exception 'Group member not found' using errcode = 'P0002';
  end if;
end;
$$;

create or replace function private.get_group_members(p_conversation_id uuid)
returns table (user_id uuid, member_role text, joined_at timestamptz, display_name text, username text)
language plpgsql
security definer
set search_path = ''
as $members$
begin
  if auth.uid() is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  if not exists (
    select 1 from public.conversation_members cm
    where cm.conversation_id = p_conversation_id and cm.user_id = auth.uid()
  ) then
    raise exception 'Group membership required' using errcode = '42501';
  end if;
  return query
    select cm.user_id, cm.member_role, cm.joined_at, p.display_name, p.username
    from public.conversation_members cm
    join public.profiles p on p.id = cm.user_id
    where cm.conversation_id = p_conversation_id
    order by cm.joined_at, cm.user_id;
end;
$members$;

create or replace function private.leave_group(p_conversation_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_role text;
  v_next_admin uuid;
begin
  if v_user_id is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  select cm.member_role into v_role
  from public.conversation_members cm
  join public.conversations c on c.id = cm.conversation_id
  where cm.conversation_id = p_conversation_id and cm.user_id = v_user_id
    and c.type = 'group' and c.kind = 'regular';
  if v_role is null then
    raise exception 'Group membership not found' using errcode = 'P0002';
  end if;

  if v_role = 'admin' and exists (
    select 1 from public.conversation_members
    where conversation_id = p_conversation_id and user_id <> v_user_id
  ) and not exists (
    select 1 from public.conversation_members
    where conversation_id = p_conversation_id and user_id <> v_user_id and member_role = 'admin'
  ) then
    select user_id into v_next_admin
    from public.conversation_members
    where conversation_id = p_conversation_id and user_id <> v_user_id
    order by joined_at, user_id limit 1;
    update public.conversation_members
    set member_role = 'admin'
    where conversation_id = p_conversation_id and user_id = v_next_admin;
  end if;

  delete from public.conversation_members
  where conversation_id = p_conversation_id and user_id = v_user_id;

  if not exists (
    select 1 from public.conversation_members where conversation_id = p_conversation_id
  ) then
    delete from public.conversations where id = p_conversation_id;
  end if;
end;
$$;

revoke all on function private.create_group(text, uuid[]) from public, anon;
revoke all on function private.update_group_info(uuid, text, text) from public, anon;
revoke all on function private.add_group_members(uuid, uuid[]) from public, anon;
revoke all on function private.set_group_member_role(uuid, uuid, text) from public, anon;
revoke all on function private.remove_group_member(uuid, uuid) from public, anon;
revoke all on function private.leave_group(uuid) from public, anon;
revoke all on function private.get_group_members(uuid) from public, anon;
grant execute on function private.create_group(text, uuid[]) to authenticated;
grant execute on function private.update_group_info(uuid, text, text) to authenticated;
grant execute on function private.add_group_members(uuid, uuid[]) to authenticated;
grant execute on function private.set_group_member_role(uuid, uuid, text) to authenticated;
grant execute on function private.remove_group_member(uuid, uuid) to authenticated;
grant execute on function private.leave_group(uuid) to authenticated;
grant execute on function private.get_group_members(uuid) to authenticated;

create or replace function public.create_group(p_name text, p_member_ids uuid[])
returns uuid language sql security invoker set search_path = ''
as $$ select private.create_group(p_name, p_member_ids); $$;

create or replace function public.update_group_info(p_conversation_id uuid, p_name text, p_avatar_path text default null)
returns void language sql security invoker set search_path = ''
as $$ select private.update_group_info(p_conversation_id, p_name, p_avatar_path); $$;

create or replace function public.add_group_members(p_conversation_id uuid, p_member_ids uuid[])
returns integer language sql security invoker set search_path = ''
as $$ select private.add_group_members(p_conversation_id, p_member_ids); $$;

create or replace function public.set_group_member_role(p_conversation_id uuid, p_member_id uuid, p_role text)
returns void language sql security invoker set search_path = ''
as $$ select private.set_group_member_role(p_conversation_id, p_member_id, p_role); $$;

create or replace function public.remove_group_member(p_conversation_id uuid, p_member_id uuid)
returns void language sql security invoker set search_path = ''
as $$ select private.remove_group_member(p_conversation_id, p_member_id); $$;

create or replace function public.get_group_members(p_conversation_id uuid)
returns table (user_id uuid, member_role text, joined_at timestamptz, display_name text, username text)
language sql security invoker set search_path = ''
as $members$ select * from private.get_group_members(p_conversation_id); $members$;

create or replace function public.leave_group(p_conversation_id uuid)
returns void language sql security invoker set search_path = ''
as $$ select private.leave_group(p_conversation_id); $$;

revoke all on function public.create_group(text, uuid[]) from public, anon;
revoke all on function public.update_group_info(uuid, text, text) from public, anon;
revoke all on function public.add_group_members(uuid, uuid[]) from public, anon;
revoke all on function public.set_group_member_role(uuid, uuid, text) from public, anon;
revoke all on function public.remove_group_member(uuid, uuid) from public, anon;
revoke all on function public.leave_group(uuid) from public, anon;
revoke all on function public.get_group_members(uuid) from public, anon;
grant execute on function public.create_group(text, uuid[]) to authenticated;
grant execute on function public.update_group_info(uuid, text, text) to authenticated;
grant execute on function public.add_group_members(uuid, uuid[]) to authenticated;
grant execute on function public.set_group_member_role(uuid, uuid, text) to authenticated;
grant execute on function public.remove_group_member(uuid, uuid) to authenticated;
grant execute on function public.leave_group(uuid) to authenticated;
grant execute on function public.get_group_members(uuid) to authenticated;

comment on column public.conversations.group_name is 'Display name for regular group conversations.';
comment on column public.conversations.group_avatar_path is 'Private Storage object path for the group avatar.';
