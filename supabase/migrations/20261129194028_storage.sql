-- =============================================================================
-- Migration 4 of 5: storage
--
-- Creates the private proof-images bucket and the policies that decide who
-- can upload and view proof photos. Source: DATABASE_DESIGN.md 14.1 and 14.2.
--
-- File path (built only by the app's StorageService):
--   {project_id}/{task_id}/{user_id}/{timestamp}.jpg
--    folder 1     folder 2  folder 3
-- The policies read these folders, so a file at any other path is refused.
--
-- Who can do what:
--   upload : the assignee of an in_progress task, into their own folder
--   view   : members of the project (the app uses 1-hour signed URLs)
--   replace: nobody (no update policy; the app uploads with upsert: false)
--   delete : nobody in the app. Only the cleanup job (service_role) deletes
--            files, so evidence can't be removed by hand.
--
-- Never edit this file after it has been pushed: write a new migration.
-- =============================================================================


-- -----------------------------------------------------------------------------
-- Bucket (14.1): private, 5 MB per file, images only.
-- Size and type limits are checked by the Storage API when a file is uploaded.
-- -----------------------------------------------------------------------------

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('proof-images', 'proof-images', false, 5242880,
        array['image/jpeg', 'image/png', 'image/webp']);


-- -----------------------------------------------------------------------------
-- Policies on storage.objects (14.2)
-- Supabase already has RLS turned on for storage.objects, so anything not
-- allowed below is blocked. storage_path_uuid returns null for a badly formed
-- path, and a null never matches, so those uploads are refused too.
-- -----------------------------------------------------------------------------

create policy "Members can view proof images of their projects"
  on storage.objects for select to authenticated
  using (
    bucket_id = 'proof-images'
    and public.is_project_member(public.storage_path_uuid(name, 1))
  );

create policy "Assignees can upload proof images for their in-progress tasks"
  on storage.objects for insert to authenticated
  with check (
    bucket_id = 'proof-images'
    and public.storage_path_uuid(name, 3) = (select auth.uid())
    and exists (
      select 1 from public.tasks t
      where t.id          = public.storage_path_uuid(name, 2)
        and t.project_id  = public.storage_path_uuid(name, 1)
        and t.assignee_id = (select auth.uid())
        and t.status      = 'in_progress'
    )
  );
