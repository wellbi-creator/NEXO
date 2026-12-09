-- Evaluate contact-aware profile visibility with a narrowly scoped private helper.
-- This avoids reading another user's privacy row through its owner-only RLS policy.
create or replace function private.can_view_profile(p_profile_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select auth.uid() is not null and (
    p_profile_id = auth.uid()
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
              private.is_contact(p.id)
              or exists (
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

revoke all on function private.can_view_profile(uuid) from public, anon;
grant execute on function private.can_view_profile(uuid) to authenticated;

drop policy profiles_select_visible_to_contacts on public.profiles;
create policy profiles_select_visible_to_contacts
  on public.profiles
  for select
  to authenticated
  using (private.can_view_profile(id));
