-- Preserve messages authored by members who leave or are removed from a group.
-- Membership is checked by the messages INSERT RLS policy; message history should
-- not be deleted merely because the sender's membership row is removed.

alter table public.messages
  drop constraint if exists messages_sender_is_member;

alter table public.messages
  add constraint messages_sender_user_fk
  foreign key (sender_id)
  references auth.users(id)
  on delete cascade;

comment on constraint messages_sender_user_fk on public.messages is
  'Message authors must be real accounts; group membership is enforced by INSERT RLS, while history survives member removal.';
