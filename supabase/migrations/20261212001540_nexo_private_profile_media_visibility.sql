-- Keep profile media private and grant access only when the profile is visible.
update storage.buckets
set public = false
where id = 'profile-media';

create policy "nexo_profile_media_select_visible_profiles"
on storage.objects
for select
to authenticated
using (
  bucket_id = 'profile-media'
  and exists (
    select 1
    from public.profiles p
    where p.id::text = (storage.foldername(name))[1]
      and (
        p.id = (select auth.uid())
        or coalesce(
          (select ups.profile_visibility
           from public.user_privacy_settings ups
           where ups.id = p.id),
          'contacts'
        ) = 'everyone'
        or (
          coalesce(
            (select ups.profile_visibility
             from public.user_privacy_settings ups
             where ups.id = p.id),
            'contacts'
          ) = 'contacts'
          and private.is_contact(p.id)
        )
      )
  )
);
