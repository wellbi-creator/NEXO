create table public.call_signals (
  id uuid primary key default gen_random_uuid(),
  call_id uuid not null references public.call_sessions(id) on delete cascade,
  sender_id uuid not null references auth.users(id) on delete cascade,
  recipient_id uuid not null references auth.users(id) on delete cascade,
  signal_type text not null check (signal_type in ('offer', 'answer', 'ice_candidate')),
  payload jsonb not null,
  created_at timestamptz not null default now(),
  constraint call_signals_distinct_users check (sender_id <> recipient_id),
  constraint call_signals_payload_size check (octet_length(payload::text) <= 65536)
);

create index call_signals_recipient_call_created_idx
  on public.call_signals(recipient_id, call_id, created_at);

alter table public.call_signals enable row level security;

create policy "Call participants can read their signaling messages"
  on public.call_signals for select
  to authenticated
  using (
    (select auth.uid()) in (sender_id, recipient_id)
    and exists (
      select 1 from public.call_sessions cs
      where cs.id = call_signals.call_id
        and (select auth.uid()) in (cs.caller_id, cs.callee_id)
    )
  );

create policy "Active call participants can send signaling messages"
  on public.call_signals for insert
  to authenticated
  with check (
    sender_id = (select auth.uid())
    and exists (
      select 1
      from public.call_sessions cs
      where cs.id = call_signals.call_id
        and cs.status in ('ringing', 'accepted')
        and (
          (cs.caller_id = sender_id and cs.callee_id = recipient_id)
          or
          (cs.callee_id = sender_id and cs.caller_id = recipient_id)
        )
    )
  );

grant select, insert on public.call_signals to authenticated;
revoke update, delete on public.call_signals from anon, authenticated;

alter publication supabase_realtime add table public.call_signals;
