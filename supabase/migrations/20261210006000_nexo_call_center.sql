create table public.call_sessions (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.conversations(id) on delete cascade,
  caller_id uuid not null references auth.users(id) on delete cascade,
  callee_id uuid not null references auth.users(id) on delete cascade,
  call_type text not null check (call_type in ('audio', 'video')),
  status text not null default 'ringing'
    check (status in ('ringing', 'accepted', 'rejected', 'cancelled', 'ended', 'missed', 'failed')),
  created_at timestamptz not null default now(),
  answered_at timestamptz,
  ended_at timestamptz,
  ended_by uuid references auth.users(id) on delete set null,
  constraint call_sessions_distinct_users check (caller_id <> callee_id)
);

create index call_sessions_caller_created_idx
  on public.call_sessions(caller_id, created_at desc);
create index call_sessions_callee_created_idx
  on public.call_sessions(callee_id, created_at desc);
create index call_sessions_active_idx
  on public.call_sessions(status, created_at desc)
  where status in ('ringing', 'accepted');

alter table public.call_sessions enable row level security;

create policy "Call participants can read their call history"
  on public.call_sessions for select
  to authenticated
  using ((select auth.uid()) in (caller_id, callee_id));

grant select on public.call_sessions to authenticated;
revoke insert, update, delete on public.call_sessions from anon, authenticated;

create or replace function private.start_call(p_conversation_id uuid, p_call_type text)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_caller uuid := auth.uid();
  v_callee uuid;
  v_call_id uuid;
  v_member_count integer;
begin
  if v_caller is null then
    raise exception 'Authentication required';
  end if;
  if p_call_type not in ('audio', 'video') then
    raise exception 'Unsupported call type';
  end if;

  select count(*), (array_agg(cm.user_id) filter (where cm.user_id <> v_caller))[1]
    into v_member_count, v_callee
    from public.conversation_members cm
    join public.conversations c on c.id = cm.conversation_id
   where cm.conversation_id = p_conversation_id
     and c.type = 'direct'
     and coalesce(c.kind, '') <> 'personal_storage';

  if v_member_count <> 2 or v_callee is null then
    raise exception 'Calls are available only in direct conversations';
  end if;

  if not exists (
    select 1
      from public.contact_requests cr
     where cr.status = 'accepted'
       and ((cr.sender_id = v_caller and cr.recipient_id = v_callee)
         or (cr.sender_id = v_callee and cr.recipient_id = v_caller))
  ) then
    raise exception 'Calls require an accepted contact';
  end if;

  if exists (
    select 1 from public.call_sessions cs
     where cs.status in ('ringing', 'accepted')
       and (cs.caller_id in (v_caller, v_callee) or cs.callee_id in (v_caller, v_callee))
  ) then
    raise exception 'One of the participants is already in a call';
  end if;

  insert into public.call_sessions(conversation_id, caller_id, callee_id, call_type)
  values (p_conversation_id, v_caller, v_callee, p_call_type)
  returning id into v_call_id;

  return v_call_id;
end;
$$;

create or replace function private.respond_to_call(p_call_id uuid, p_accept boolean)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_updated_id uuid;
begin
  if v_user is null then
    raise exception 'Authentication required';
  end if;

  update public.call_sessions
     set status = case when p_accept then 'accepted' else 'rejected' end,
         answered_at = case when p_accept then now() else null end,
         ended_at = case when p_accept then null else now() end,
         ended_by = case when p_accept then null else v_user end
   where id = p_call_id
     and callee_id = v_user
     and status = 'ringing'
  returning id into v_updated_id;

  if v_updated_id is null then
    raise exception 'Call is no longer available';
  end if;
  return v_updated_id;
end;
$$;

create or replace function private.end_call(p_call_id uuid)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_updated_id uuid;
begin
  if v_user is null then
    raise exception 'Authentication required';
  end if;

  update public.call_sessions
     set status = case
           when status = 'ringing' and caller_id = v_user then 'cancelled'
           when status = 'ringing' then 'missed'
           else 'ended'
         end,
         ended_at = now(),
         ended_by = v_user
   where id = p_call_id
     and v_user in (caller_id, callee_id)
     and status in ('ringing', 'accepted')
  returning id into v_updated_id;

  if v_updated_id is null then
    raise exception 'Call is no longer active';
  end if;
  return v_updated_id;
end;
$$;

revoke all on function private.start_call(uuid, text) from public, anon, authenticated;
revoke all on function private.respond_to_call(uuid, boolean) from public, anon, authenticated;
revoke all on function private.end_call(uuid) from public, anon, authenticated;

create or replace function public.start_call(p_conversation_id uuid, p_call_type text)
returns uuid
language sql
security invoker
set search_path = ''
as $$ select private.start_call(p_conversation_id, p_call_type); $$;

create or replace function public.respond_to_call(p_call_id uuid, p_accept boolean)
returns uuid
language sql
security invoker
set search_path = ''
as $$ select private.respond_to_call(p_call_id, p_accept); $$;

create or replace function public.end_call(p_call_id uuid)
returns uuid
language sql
security invoker
set search_path = ''
as $$ select private.end_call(p_call_id); $$;

revoke all on function public.start_call(uuid, text) from public, anon;
revoke all on function public.respond_to_call(uuid, boolean) from public, anon;
revoke all on function public.end_call(uuid) from public, anon;
grant execute on function public.start_call(uuid, text) to authenticated;
grant execute on function public.respond_to_call(uuid, boolean) to authenticated;
grant execute on function public.end_call(uuid) to authenticated;

alter publication supabase_realtime add table public.call_sessions;
