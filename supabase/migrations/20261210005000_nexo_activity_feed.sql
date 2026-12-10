create table public.user_activity (
  id uuid primary key default gen_random_uuid(),
  recipient_id uuid not null references auth.users(id) on delete cascade,
  actor_id uuid references auth.users(id) on delete set null,
  event_type text not null check (event_type in ('contact_added', 'contact_request_accepted', 'group_added')),
  conversation_id uuid references public.conversations(id) on delete cascade,
  created_at timestamptz not null default now(),
  read_at timestamptz
);

create index user_activity_recipient_created_idx
  on public.user_activity(recipient_id, created_at desc);

alter table public.user_activity enable row level security;

create policy "Users can read their own activity"
  on public.user_activity for select
  to authenticated
  using ((select auth.uid()) = recipient_id);

create policy "Users can mark their own activity read"
  on public.user_activity for update
  to authenticated
  using ((select auth.uid()) = recipient_id)
  with check ((select auth.uid()) = recipient_id);

grant select, update on public.user_activity to authenticated;

create or replace function private.log_contact_activity()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if old.status is distinct from new.status and new.status = 'accepted' then
    insert into public.user_activity(recipient_id, actor_id, event_type)
    values
      (new.sender_id, new.recipient_id, 'contact_request_accepted'),
      (new.recipient_id, new.sender_id, 'contact_added');
  end if;
  return new;
end;
$$;

revoke all on function private.log_contact_activity() from public, anon, authenticated;

create trigger contact_request_activity_after_update
after update of status on public.contact_requests
for each row execute function private.log_contact_activity();

create or replace function private.log_group_added_activity()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_creator_id uuid;
  v_kind text;
begin
  select c.created_by, c.kind
    into v_creator_id, v_kind
    from public.conversations c
   where c.id = new.conversation_id;

  if v_kind is distinct from 'personal_storage'
     and v_creator_id is not null
     and new.user_id <> v_creator_id then
    insert into public.user_activity(recipient_id, actor_id, event_type, conversation_id)
    values (new.user_id, v_creator_id, 'group_added', new.conversation_id);
  end if;
  return new;
end;
$$;

revoke all on function private.log_group_added_activity() from public, anon, authenticated;

create trigger group_member_activity_after_insert
after insert on public.conversation_members
for each row execute function private.log_group_added_activity();
