-- Make contact invitations idempotent and preserve already accepted contacts.
-- Reciprocal pending invitations are accepted by the second invitation.
create or replace function private.request_contact_by_username(p_username text)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  v_user_id uuid;
  v_request_id uuid;
begin
  if auth.uid() is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  if lower(trim(coalesce(p_username, ''))) !~ '^[a-z0-9_]{3,24}$' then
    raise exception 'Invalid username' using errcode = '22023';
  end if;
  select p.id into v_user_id from public.profiles p
  where p.username = lower(trim(p_username));
  if v_user_id is null or v_user_id = auth.uid() then
    raise exception 'User not found' using errcode = 'P0002';
  end if;

  update public.contact_requests
  set status = 'accepted', updated_at = now()
  where sender_id = v_user_id and recipient_id = auth.uid() and status = 'pending'
  returning id into v_request_id;
  if v_request_id is not null then return v_request_id; end if;

  insert into public.contact_requests(sender_id, recipient_id)
  values (auth.uid(), v_user_id)
  on conflict (sender_id, recipient_id)
  do update set
    status = case when public.contact_requests.status = 'declined'
      then 'pending' else public.contact_requests.status end,
    created_at = case when public.contact_requests.status = 'declined'
      then now() else public.contact_requests.created_at end,
    updated_at = case when public.contact_requests.status = 'declined'
      then now() else public.contact_requests.updated_at end
  returning id into v_request_id;
  return v_request_id;
end;
$$;

-- Accepted contacts can still see each other's contact card even if the owner
-- hides their profile from non-contacts.
create or replace function private.can_view_profile(p_profile_id uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
  select auth.uid() is not null and (
    p_profile_id = auth.uid()
    or private.is_contact(p_profile_id)
    or exists (
      select 1
      from public.profiles p
      left join public.user_privacy_settings ups on ups.id = p.id
      where p.id = p_profile_id
        and (
          coalesce(ups.profile_visibility, 'contacts') = 'everyone'
          or (
            coalesce(ups.profile_visibility, 'contacts') = 'contacts'
            and (
              exists (
                select 1 from public.contact_requests cr
                where cr.status = 'pending'
                  and cr.sender_id = p.id
                  and cr.recipient_id = auth.uid()
              )
              or exists (
                select 1 from public.contact_requests cr
                where cr.status = 'pending'
                  and cr.recipient_id = p.id
                  and cr.sender_id = auth.uid()
              )
            )
          )
        )
    )
  );
$$;
