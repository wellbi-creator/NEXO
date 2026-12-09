-- Keep the conversation list ordered by the latest message.
create or replace function private.touch_conversation_updated_at()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.conversations
  set updated_at = new.created_at
  where id = new.conversation_id;
  return new;
end;
$$;

revoke all on function private.touch_conversation_updated_at() from public, anon, authenticated;

create trigger messages_touch_conversation_updated_at
after insert on public.messages
for each row
execute function private.touch_conversation_updated_at();
