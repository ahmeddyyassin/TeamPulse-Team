-- =============================================================================
-- Tests for migration 4: storage
-- (DATABASE_DESIGN.md 14.1 and 14.2; test numbers refer to section 17).
-- Run with: supabase test db
--
-- The Storage API is not used in SQL tests. Instead, each test does what the
-- Storage API does in the database, as the logged-in user:
--   upload  = insert into storage.objects
--   view    = select from storage.objects (needed for a signed URL)
--   replace = update storage.objects (what upsert: true would do)
--   delete  = delete from storage.objects, after setting
--             storage.allow_delete_query (Supabase blocks direct deletes otherwise)
-- File size and file type limits are checked by the Storage API itself, so
-- they are only checked here as bucket settings (manual test 11 covers the rest).
--
-- The story: Project A (Owner, Leader, Member, Sam) and Project B (Outsider).
-- Member works on task T1 and uploads proof photos. Everything is rolled back.
-- =============================================================================

begin;

create extension if not exists pgtap with schema extensions;

select plan(40);


-- -----------------------------------------------------------------------------
-- Test helpers (temporary: they disappear at the end of the session)
-- -----------------------------------------------------------------------------

-- Log in as this user: role authenticated, and auth.uid() returns p_user.
create function pg_temp.login_as(p_user uuid) returns void
language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', p_user)::text, true);
  select set_config('role', 'authenticated', true);
$$;

-- Not logged in: role anon, no user id.
create function pg_temp.logout() returns void
language sql as $$
  select set_config('request.jwt.claims', '', true);
  select set_config('role', 'anon', true);
$$;

-- A proof photo path: {project_id}/{task_id}/{user_id}/{file}
create function pg_temp.path(p_project uuid, p_task uuid, p_user uuid, p_file text) returns text
language sql as $$
  select p_project || '/' || p_task || '/' || p_user || '/' || p_file;
$$;

-- Upload a file, as the current user.
create function pg_temp.upload(p_name text) returns void
language sql as $$
  insert into storage.objects (bucket_id, name) values ('proof-images', p_name);
$$;

-- Lets the next deletes through Supabase's delete guard, as the Storage API does.
-- RLS still decides which rows can be deleted.
create function pg_temp.allow_storage_delete() returns void
language sql as $$
  select set_config('storage.allow_delete_query', 'true', true);
$$;


-- -----------------------------------------------------------------------------
-- Test data (created as postgres)
-- -----------------------------------------------------------------------------
-- Users: Owner 1111, Leader 2222, Member 3333, Sam 4444, Outsider 5555.
insert into auth.users (id, email, raw_user_meta_data) values
  ('11111111-1111-1111-1111-111111111111', 'owner@example.test',    '{"full_name": "Owner"}'),
  ('22222222-2222-2222-2222-222222222222', 'leader@example.test',   '{"full_name": "Leader"}'),
  ('33333333-3333-3333-3333-333333333333', 'member@example.test',   '{"full_name": "Member"}'),
  ('44444444-4444-4444-4444-444444444444', 'sam@example.test',      '{"full_name": "Sam"}'),
  ('55555555-5555-5555-5555-555555555555', 'outsider@example.test', '{"full_name": "Outsider"}');

insert into public.projects (id, name, owner_id) values
  ('aaaaaaaa-0000-0000-0000-000000000001', 'Project A', '11111111-1111-1111-1111-111111111111'),
  ('aaaaaaaa-0000-0000-0000-000000000002', 'Project B', '55555555-5555-5555-5555-555555555555');

insert into public.project_members (project_id, user_id, role) values
  ('aaaaaaaa-0000-0000-0000-000000000001', '22222222-2222-2222-2222-222222222222', 'leader'),
  ('aaaaaaaa-0000-0000-0000-000000000001', '33333333-3333-3333-3333-333333333333', 'member'),
  ('aaaaaaaa-0000-0000-0000-000000000001', '44444444-4444-4444-4444-444444444444', 'member');

-- T1: Member's task (will be started). T2: Member's task, still todo.
-- T3: Sam's task (will be started). T4: Outsider's task in Project B (will be started).
insert into public.tasks (id, project_id, title, assignee_id, due_date) values
  ('c0000000-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000001', 'T1',
   '33333333-3333-3333-3333-333333333333', now() + interval '7 days'),
  ('c0000000-0000-0000-0000-000000000002', 'aaaaaaaa-0000-0000-0000-000000000001', 'T2',
   '33333333-3333-3333-3333-333333333333', now() + interval '7 days'),
  ('c0000000-0000-0000-0000-000000000003', 'aaaaaaaa-0000-0000-0000-000000000001', 'T3',
   '44444444-4444-4444-4444-444444444444', now() + interval '7 days'),
  ('c0000000-0000-0000-0000-000000000004', 'aaaaaaaa-0000-0000-0000-000000000002', 'T4',
   '55555555-5555-5555-5555-555555555555', now() + interval '7 days');

-- Each assignee starts their task, the way the app does.
select pg_temp.login_as('33333333-3333-3333-3333-333333333333');
select public.start_task('c0000000-0000-0000-0000-000000000001');
select pg_temp.login_as('44444444-4444-4444-4444-444444444444');
select public.start_task('c0000000-0000-0000-0000-000000000003');
select pg_temp.login_as('55555555-5555-5555-5555-555555555555');
select public.start_task('c0000000-0000-0000-0000-000000000004');
reset role;

-- One photo already in Project B.
insert into storage.objects (bucket_id, name) values ('proof-images',
  'aaaaaaaa-0000-0000-0000-000000000002/c0000000-0000-0000-0000-000000000004/55555555-5555-5555-5555-555555555555/b.jpg');


-- =============================================================================
-- Bucket settings (14.1)
-- =============================================================================
select is((select public from storage.buckets where id = 'proof-images'), false,
  'bucket: proof-images is private (photos only through signed URLs)');
select is((select file_size_limit from storage.buckets where id = 'proof-images'), 5242880::bigint,
  'bucket: files are limited to 5 MB');
select is((select allowed_mime_types from storage.buckets where id = 'proof-images'),
  array['image/jpeg', 'image/png', 'image/webp'],
  'bucket: only JPEG, PNG and WebP images are accepted');
select is(
  (select count(*)::int from pg_policies
   where schemaname = 'storage' and tablename = 'objects' and cmd in ('UPDATE', 'DELETE', 'ALL')),
  0, 'bucket: there is no update or delete policy (photos cannot be replaced or deleted by users)');


-- =============================================================================
-- Not logged in
-- =============================================================================
select pg_temp.logout();

select is_empty($$ select 1 from storage.objects where bucket_id = 'proof-images' $$,
  'anon: cannot see any proof photo');
select throws_like($$ select pg_temp.upload(pg_temp.path(
                      'aaaaaaaa-0000-0000-0000-000000000001', 'c0000000-0000-0000-0000-000000000001',
                      '33333333-3333-3333-3333-333333333333', 'anon.jpg')) $$,
  '%row-level security%', 'anon: cannot upload');

reset role;


-- =============================================================================
-- Uploading: Member, the assignee of T1 (in progress)
-- =============================================================================
select pg_temp.login_as('33333333-3333-3333-3333-333333333333');   -- Member

select lives_ok($$ select pg_temp.upload(pg_temp.path(
                   'aaaaaaaa-0000-0000-0000-000000000001', 'c0000000-0000-0000-0000-000000000001',
                   '33333333-3333-3333-3333-333333333333', 'photo1.jpg')) $$,
  'upload: the assignee can upload to their own folder of their in-progress task');
select throws_like($$ select pg_temp.upload(pg_temp.path(
                      'aaaaaaaa-0000-0000-0000-000000000001', 'c0000000-0000-0000-0000-000000000001',
                      '33333333-3333-3333-3333-333333333333', 'photo1.jpg')) $$,
  '%duplicate key%', 'upload: a photo cannot be overwritten by uploading the same name again');

select throws_like($$ select pg_temp.upload(pg_temp.path(
                      'aaaaaaaa-0000-0000-0000-000000000001', 'c0000000-0000-0000-0000-000000000002',
                      '33333333-3333-3333-3333-333333333333', 'early.jpg')) $$,
  '%row-level security%', 'upload: not for a task that has not been started (todo)');
select throws_like($$ select pg_temp.upload(pg_temp.path(
                      'aaaaaaaa-0000-0000-0000-000000000001', 'c0000000-0000-0000-0000-000000000001',
                      '44444444-4444-4444-4444-444444444444', 'fake.jpg')) $$,
  '%row-level security%', 'upload: not into another user''s folder (test 11, database part)');
select throws_like($$ select pg_temp.upload(pg_temp.path(
                      'aaaaaaaa-0000-0000-0000-000000000001', 'c0000000-0000-0000-0000-000000000003',
                      '33333333-3333-3333-3333-333333333333', 'not-mine.jpg')) $$,
  '%row-level security%', 'upload: not for a task assigned to someone else');
select throws_like($$ select pg_temp.upload(pg_temp.path(
                      'aaaaaaaa-0000-0000-0000-000000000002', 'c0000000-0000-0000-0000-000000000001',
                      '33333333-3333-3333-3333-333333333333', 'wrong-project.jpg')) $$,
  '%row-level security%', 'upload: not when the project folder does not match the task');
select throws_like($$ select pg_temp.upload('photo.jpg') $$,
  '%row-level security%', 'upload: not at a path without the three folders');
select throws_like($$ select pg_temp.upload('not-a-uuid/c0000000-0000-0000-0000-000000000001/33333333-3333-3333-3333-333333333333/x.jpg') $$,
  '%row-level security%', 'upload: not when a folder is not a valid id');


-- =============================================================================
-- Replacing and deleting: nobody in the app can (14.2)
-- =============================================================================
select is_empty($$ update storage.objects set name = name || '.old'
                   where bucket_id = 'proof-images' returning id $$,
  'replace: the assignee cannot replace or rename their own photo');

select pg_temp.allow_storage_delete();
select is_empty($$ delete from storage.objects where bucket_id = 'proof-images' returning id $$,
  'delete: the assignee cannot delete their own photo');

reset role;
select is((select count(*)::int from storage.objects where bucket_id = 'proof-images'), 2,
  'delete: both photos still exist (checked as postgres)');


-- =============================================================================
-- Viewing (signed URLs need select permission)
-- =============================================================================
select pg_temp.login_as('33333333-3333-3333-3333-333333333333');   -- Member
select is((select array_agg(name) from storage.objects where bucket_id = 'proof-images'),
  array['aaaaaaaa-0000-0000-0000-000000000001/c0000000-0000-0000-0000-000000000001/33333333-3333-3333-3333-333333333333/photo1.jpg'],
  'view: the assignee sees their project''s photo, not Project B''s');

select pg_temp.login_as('44444444-4444-4444-4444-444444444444');   -- Sam
select is((select count(*)::int from storage.objects where bucket_id = 'proof-images'), 1,
  'view: a teammate (Sam) can view the photo');
select throws_like($$ select pg_temp.upload(pg_temp.path(
                      'aaaaaaaa-0000-0000-0000-000000000001', 'c0000000-0000-0000-0000-000000000001',
                      '44444444-4444-4444-4444-444444444444', 'sam.jpg')) $$,
  '%row-level security%', 'upload: a teammate cannot upload for someone else''s task');
select lives_ok($$ select pg_temp.upload(pg_temp.path(
                   'aaaaaaaa-0000-0000-0000-000000000001', 'c0000000-0000-0000-0000-000000000003',
                   '44444444-4444-4444-4444-444444444444', 'sam.jpg')) $$,
  'upload: Sam can upload for his own in-progress task');

select pg_temp.login_as('22222222-2222-2222-2222-222222222222');   -- Leader
select is((select count(*)::int from storage.objects where bucket_id = 'proof-images'), 2,
  'view: a leader can view the photos to review them');
select throws_like($$ select pg_temp.upload(pg_temp.path(
                      'aaaaaaaa-0000-0000-0000-000000000001', 'c0000000-0000-0000-0000-000000000001',
                      '22222222-2222-2222-2222-222222222222', 'leader.jpg')) $$,
  '%row-level security%', 'upload: a leader cannot upload for a task assigned to someone else');
select pg_temp.allow_storage_delete();
select is_empty($$ delete from storage.objects where bucket_id = 'proof-images' returning id $$,
  'delete: a leader cannot delete photos');

select pg_temp.login_as('11111111-1111-1111-1111-111111111111');   -- Owner
select pg_temp.allow_storage_delete();
select is_empty($$ delete from storage.objects where bucket_id = 'proof-images' returning id $$,
  'delete: the owner cannot delete photos either');


-- =============================================================================
-- Outsider (test 3, photos)
-- =============================================================================
select pg_temp.login_as('55555555-5555-5555-5555-555555555555');   -- Outsider

select is((select array_agg(name) from storage.objects where bucket_id = 'proof-images'),
  array['aaaaaaaa-0000-0000-0000-000000000002/c0000000-0000-0000-0000-000000000004/55555555-5555-5555-5555-555555555555/b.jpg'],
  'outsider: sees only their own project''s photo');
select is_empty($$ select 1 from storage.objects
                   where name like 'aaaaaaaa-0000-0000-0000-000000000001/%' $$,
  'outsider: cannot view any photo of Project A (no signed URL possible)');
select throws_like($$ select pg_temp.upload(pg_temp.path(
                      'aaaaaaaa-0000-0000-0000-000000000001', 'c0000000-0000-0000-0000-000000000001',
                      '55555555-5555-5555-5555-555555555555', 'outsider.jpg')) $$,
  '%row-level security%', 'outsider: cannot upload into Project A, even into a folder with their own id');
select throws_like($$ select pg_temp.upload(pg_temp.path(
                      'aaaaaaaa-0000-0000-0000-000000000002', 'c0000000-0000-0000-0000-000000000001',
                      '55555555-5555-5555-5555-555555555555', 'trick.jpg')) $$,
  '%row-level security%', 'outsider: cannot upload for a Project A task by naming their own project');
select is_empty($$ update storage.objects set name = 'aaaaaaaa-0000-0000-0000-000000000002/moved.jpg'
                   where name like 'aaaaaaaa-0000-0000-0000-000000000001/%' returning id $$,
  'outsider: cannot move a Project A photo');
select pg_temp.allow_storage_delete();
select is_empty($$ delete from storage.objects where name like 'aaaaaaaa-0000-0000-0000-000000000001/%' returning id $$,
  'outsider: cannot delete a Project A photo');
select lives_ok($$ select pg_temp.upload(pg_temp.path(
                   'aaaaaaaa-0000-0000-0000-000000000002', 'c0000000-0000-0000-0000-000000000004',
                   '55555555-5555-5555-5555-555555555555', 'b2.jpg')) $$,
  'outsider: can upload for their own task in their own project');


-- =============================================================================
-- Workflow: the full upload → submit path, and uploads stop after submitting
-- =============================================================================
select pg_temp.login_as('33333333-3333-3333-3333-333333333333');   -- Member

select isnt(public.submit_proof('c0000000-0000-0000-0000-000000000001',
              pg_temp.path('aaaaaaaa-0000-0000-0000-000000000001', 'c0000000-0000-0000-0000-000000000001',
                           '33333333-3333-3333-3333-333333333333', 'photo1.jpg'),
              30.0444, 31.2357, now(), 'Done'),
            null, 'workflow: the uploaded photo can be submitted as proof');
select throws_like($$ select pg_temp.upload(pg_temp.path(
                      'aaaaaaaa-0000-0000-0000-000000000001', 'c0000000-0000-0000-0000-000000000001',
                      '33333333-3333-3333-3333-333333333333', 'photo2.jpg')) $$,
  '%row-level security%', 'workflow: no more uploads once the task is submitted');


-- =============================================================================
-- A removed member loses access to the photos
-- =============================================================================
select pg_temp.login_as('22222222-2222-2222-2222-222222222222');   -- Leader
delete from public.project_members
where project_id = 'aaaaaaaa-0000-0000-0000-000000000001'
  and user_id = '44444444-4444-4444-4444-444444444444';            -- removes Sam

select pg_temp.login_as('44444444-4444-4444-4444-444444444444');   -- Sam
select is_empty($$ select 1 from storage.objects where bucket_id = 'proof-images' $$,
  'removed member: can no longer view the project''s photos');
select throws_like($$ select pg_temp.upload(pg_temp.path(
                      'aaaaaaaa-0000-0000-0000-000000000001', 'c0000000-0000-0000-0000-000000000003',
                      '44444444-4444-4444-4444-444444444444', 'after.jpg')) $$,
  '%row-level security%', 'removed member: can no longer upload (their task was unassigned)');

reset role;


-- =============================================================================
-- The cleanup job (service_role) is the only one that deletes photos
-- =============================================================================
select is((select count(*)::int from storage.objects where bucket_id = 'proof-images'), 4,
  'cleanup: all 4 photos are still there before cleanup');

select set_config('role', 'service_role', true);
select pg_temp.allow_storage_delete();
select is((select count(*)::int from storage.objects where bucket_id = 'proof-images'), 4,
  'cleanup: service_role can see every photo');
with d as (
  delete from storage.objects
  where name = 'aaaaaaaa-0000-0000-0000-000000000001/c0000000-0000-0000-0000-000000000003/44444444-4444-4444-4444-444444444444/sam.jpg'
  returning name)
select is((select count(*)::int from d), 1, 'cleanup: service_role can delete a photo (as the Edge Function does)');

reset role;
select is((select count(*)::int from storage.objects where bucket_id = 'proof-images'), 3,
  'cleanup: exactly one photo was deleted');


select * from finish();
rollback;
