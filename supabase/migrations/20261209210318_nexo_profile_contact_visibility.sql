-- Contact-aware profile visibility for NEXO.
-- A pending request can reveal the minimal profile card to its other participant.

create policy profiles_select_visible_to_contacts
  on public.profiles
  for select
  to authenticated
  using (
    id = (select auth.uid())
    or coalesce(
      (select ups.profile_visibility
       from public.user_privacy_settings ups
       where ups.id = public.profiles.id),
      'contacts'
    ) = 'everyone'
    or (
      coalesce(
        (select ups.profile_visibility
         from public.user_privacy_settings ups
         where ups.id = public.profiles.id),
        'contacts'
      ) = 'contacts'
      and (
        private.is_contact(public.profiles.id)
        or exists (
          select 1 from public.contact_requests cr
          where cr.status = 'pending'
            and cr.sender_id = public.profiles.id
            and cr.recipient_id = (select auth.uid())
        )
        or exists (
          select 1 from public.contact_requests cr
          where cr.status = 'pending'
            and cr.recipient_id = public.profiles.id
            and cr.sender_id = (select auth.uid())
        )
      )
    )
  );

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
  do update set status = 'pending', created_at = now(), updated_at = now()
  returning id into v_request_id;
  return v_request_id;
end;
$$;
