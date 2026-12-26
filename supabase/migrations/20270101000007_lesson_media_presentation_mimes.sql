-- Additive migration: allow PPT and PPTX presentation uploads in private
-- `lesson-media` bucket while preserving all existing limits and RLS policies.
-- Local only until staging/production deployment is explicitly authorized.

update storage.buckets
set allowed_mime_types = array[
  'image/png',
  'image/jpeg',
  'image/webp',
  'image/svg+xml',
  'audio/mpeg',
  'audio/mp4',
  'audio/ogg',
  'audio/wav',
  'audio/webm',
  'video/mp4',
  'video/webm',
  'application/pdf',
  'application/vnd.ms-powerpoint',
  'application/vnd.openxmlformats-officedocument.presentationml.presentation'
]
where id = 'lesson-media';
