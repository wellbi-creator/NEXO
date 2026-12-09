-- Move privileged messaging RPC implementations out of the exposed public schema.
-- Public RPC endpoints are SECURITY INVOKER wrappers only.

create or replace function private.search_users(p_query text)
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

create or replace function private.request_contact_by_username(p_username text)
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

create or replace function private.respond_contact_request(p_request_id uuid, p_accept boolean)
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

create or replace function private.create_direct_conversation(p_other_user_id uuid)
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

revoke all on function private.search_users(text) from public, anon;
revoke all on function private.request_contact_by_username(text) from public, anon;
revoke all on function private.respond_contact_request(uuid, boolean) from public, anon;
revoke all on function private.create_direct_conversation(uuid) from public, anon;
grant execute on function private.search_users(text) to authenticated;
grant execute on function private.request_contact_by_username(text) to authenticated;
grant execute on function private.respond_contact_request(uuid, boolean) to authenticated;
grant execute on function private.create_direct_conversation(uuid) to authenticated;

create or replace function public.search_users(p_query text)
returns table (user_id uuid, username text, display_name text)
language sql stable security invoker set search_path = ''
as $$ select * from private.search_users(p_query); $$;

create or replace function public.request_contact_by_username(p_username text)
returns uuid language sql security invoker set search_path = ''
as $$ select private.request_contact_by_username(p_username); $$;

create or replace function public.respond_contact_request(p_request_id uuid, p_accept boolean)
returns uuid language sql security invoker set search_path = ''
as $$ select private.respond_contact_request(p_request_id, p_accept); $$;

create or replace function public.create_direct_conversation(p_other_user_id uuid)
returns uuid language sql security invoker set search_path = ''
as $$ select private.create_direct_conversation(p_other_user_id); $$;
