-- Allow compressed AAC voice notes in the existing private conversation media bucket.
update storage.buckets
set allowed_mime_types = array_append(allowed_mime_types, 'audio/mp4')
where id = 'conversation-media'
  and not ('audio/mp4' = any(allowed_mime_types));
