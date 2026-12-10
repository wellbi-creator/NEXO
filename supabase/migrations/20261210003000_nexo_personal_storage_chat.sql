-- One private, persistent self-chat per authenticated NEXO account.
alter table public.conversations
  add column kind text not null default 'regular',
  add constraint conversations_kind_check
    check (kind in ('regular', 'personal_storage'));

create unique index conversations_personal_storage_owner_unique
  on public.conversations(created_by)
  where kind = 'personal_storage';

create or replace function private.ensure_personal_storage_conversation()
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_conversation_id uuid;
begin
  if v_user_id is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;

  insert into public.conversations(type, direct_key, created_by, kind)
  values ('group', null, v_user_id, 'personal_storage')
  on conflict (created_by) where kind = 'personal_storage'
  do update set updated_at = public.conversations.updated_at
  returning id into v_conversation_id;

  insert into public.conversation_members(conversation_id, user_id, member_role)
  values (v_conversation_id, v_user_id, 'admin')
  on conflict (conversation_id, user_id) do nothing;

  return v_conversation_id;
end;
$$;

revoke all on function private.ensure_personal_storage_conversation() from public, anon;
grant execute on function private.ensure_personal_storage_conversation() to authenticated;

create or replace function public.ensure_personal_storage_conversation()
returns uuid
language sql
security invoker
set search_path = ''
as $$
  select private.ensure_personal_storage_conversation();
$$;

revoke all on function public.ensure_personal_storage_conversation() from public, anon;
grant execute on function public.ensure_personal_storage_conversation() to authenticated;

comment on column public.conversations.kind is
  'Conversation purpose. personal_storage is the owner-only NEXO self-chat.';
