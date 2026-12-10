-- Ephemeral typing state. Rows are retained but ignored after a short freshness window.
create table public.conversation_typing (
  conversation_id uuid not null references public.conversations(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  is_typing boolean not null default false,
  updated_at timestamptz not null default now(),
  primary key (conversation_id, user_id)
);

alter table public.conversation_typing enable row level security;
revoke all on table public.conversation_typing from public, anon, authenticated;
grant select, insert, update on table public.conversation_typing to authenticated;

create policy conversation_typing_select_members
  on public.conversation_typing for select to authenticated
  using (private.is_conversation_member(conversation_id));

create policy conversation_typing_insert_self
  on public.conversation_typing for insert to authenticated
  with check (
    user_id = (select auth.uid())
    and private.is_conversation_member(conversation_id)
  );

create policy conversation_typing_update_self
  on public.conversation_typing for update to authenticated
  using (
    user_id = (select auth.uid())
    and private.is_conversation_member(conversation_id)
  )
  with check (
    user_id = (select auth.uid())
    and private.is_conversation_member(conversation_id)
  );

do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'conversation_typing'
  ) then
    alter publication supabase_realtime add table public.conversation_typing;
  end if;
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'conversation_members'
  ) then
    alter publication supabase_realtime add table public.conversation_members;
  end if;
end;
$$;