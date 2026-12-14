-- =============================================================================
-- Tests for migration 1: initial_schema (DATABASE_DESIGN.md sections 5–7).
-- Run with: supabase test db
--
-- Part A checks the structure: enums, tables, columns, keys and indexes.
-- Part B checks that the constraints and cascades behave as designed.
--
-- Everything runs inside one transaction and is rolled back at the end,
-- so the local database is left unchanged.
--
-- Part B inserts rows directly as the database owner. Since migration 2,
-- triggers create profiles and owner memberships automatically. Two
-- tasks (one 'done', one overdue) are inserted with the new-task trigger
-- switched off, to test the progress view. That trigger is tested in
-- 02_functions_and_triggers.test.sql.
-- =============================================================================

begin;

create extension if not exists pgtap with schema extensions;

select plan(84);


-- =============================================================================
-- Part A: structure
-- =============================================================================

-- Enums --------------------------------------------------------------------
select enum_has_labels('public', 'member_role',   array['leader', 'member'],
  'member_role has leader, member');
select enum_has_labels('public', 'task_status',   array['todo', 'in_progress', 'submitted', 'done'],
  'task_status has todo, in_progress, submitted, done');
select enum_has_labels('public', 'task_priority', array['low', 'medium', 'high'],
  'task_priority has low, medium, high');
select enum_has_labels('public', 'proof_status',  array['pending', 'approved', 'rejected'],
  'proof_status has pending, approved, rejected');

-- Tables and view ----------------------------------------------------------
select tables_are('public', array[
  'profiles', 'projects', 'project_members', 'tasks',
  'proofs_of_work', 'messages', 'storage_cleanup_queue'],
  'public has exactly the 7 planned tables');
select views_are('public', array['project_progress'],
  'public has exactly the project_progress view');

-- Columns ------------------------------------------------------------------
select columns_are('public', 'profiles',
  array['id', 'full_name', 'avatar_url', 'created_at', 'updated_at'],
  'profiles columns');
select columns_are('public', 'projects',
  array['id', 'name', 'description', 'owner_id', 'created_at', 'updated_at'],
  'projects columns');
select columns_are('public', 'project_members',
  array['project_id', 'user_id', 'role', 'joined_at'],
  'project_members columns');
select columns_are('public', 'tasks',
  array['id', 'project_id', 'title', 'description', 'assignee_id', 'status',
        'priority', 'due_date', 'created_by', 'created_at', 'updated_at'],
  'tasks columns');
select columns_are('public', 'proofs_of_work',
  array['id', 'task_id', 'user_id', 'image_path', 'latitude', 'longitude', 'note',
        'captured_at', 'status', 'reviewed_by', 'reviewed_at', 'review_note', 'created_at'],
  'proofs_of_work columns');
select columns_are('public', 'messages',
  array['id', 'project_id', 'sender_id', 'content', 'created_at'],
  'messages columns');
select columns_are('public', 'storage_cleanup_queue',
  array['path', 'bucket_id', 'reason', 'queued_at', 'attempts', 'last_error'],
  'storage_cleanup_queue columns');
select columns_are('public', 'project_progress',
  array['project_id', 'total_tasks', 'done_tasks', 'overdue_tasks', 'next_due_date', 'percent_done'],
  'project_progress columns');

-- Primary keys -------------------------------------------------------------
select col_is_pk('public', 'profiles',              array['id'],                    'profiles PK');
select col_is_pk('public', 'projects',              array['id'],                    'projects PK');
select col_is_pk('public', 'project_members',       array['project_id', 'user_id'], 'project_members PK (project_id, user_id)');
select col_is_pk('public', 'tasks',                 array['id'],                    'tasks PK');
select col_is_pk('public', 'proofs_of_work',        array['id'],                    'proofs_of_work PK');
select col_is_pk('public', 'messages',              array['id'],                    'messages PK');
select col_is_pk('public', 'storage_cleanup_queue', array['path'],                  'storage_cleanup_queue PK');

-- Foreign keys -------------------------------------------------------------
select fk_ok('public', 'profiles',        'id',          'auth',   'users',          'id', 'profiles.id -> auth.users');
select fk_ok('public', 'projects',        'owner_id',    'public', 'profiles',       'id', 'projects.owner_id -> profiles');
select fk_ok('public', 'project_members', 'project_id',  'public', 'projects',       'id', 'project_members.project_id -> projects');
select fk_ok('public', 'project_members', 'user_id',     'public', 'profiles',       'id', 'project_members.user_id -> profiles');
select fk_ok('public', 'tasks',           'project_id',  'public', 'projects',       'id', 'tasks.project_id -> projects');
select fk_ok('public', 'tasks',           'assignee_id', 'public', 'profiles',       'id', 'tasks.assignee_id -> profiles');
select fk_ok('public', 'tasks',           'created_by',  'public', 'profiles',       'id', 'tasks.created_by -> profiles');
select fk_ok('public', 'proofs_of_work',  'task_id',     'public', 'tasks',          'id', 'proofs_of_work.task_id -> tasks');
select fk_ok('public', 'proofs_of_work',  'user_id',     'public', 'profiles',       'id', 'proofs_of_work.user_id -> profiles');
select fk_ok('public', 'proofs_of_work',  'reviewed_by', 'public', 'profiles',       'id', 'proofs_of_work.reviewed_by -> profiles');
select fk_ok('public', 'messages',        'project_id',  'public', 'projects',       'id', 'messages.project_id -> projects');
select fk_ok('public', 'messages',        'sender_id',   'public', 'profiles',       'id', 'messages.sender_id -> profiles');

-- Indexes ------------------------------------------------------------------
select has_index('public', 'projects',              'projects_owner_id_idx',             'index projects_owner_id_idx');
select has_index('public', 'project_members',       'project_members_user_id_idx',       'index project_members_user_id_idx');
select has_index('public', 'tasks',                 'tasks_project_status_idx',          'index tasks_project_status_idx');
select has_index('public', 'tasks',                 'tasks_assignee_due_idx',            'index tasks_assignee_due_idx');
select has_index('public', 'tasks',                 'tasks_project_due_idx',             'index tasks_project_due_idx');
select has_index('public', 'tasks',                 'tasks_created_by_idx',              'index tasks_created_by_idx');
select has_index('public', 'proofs_of_work',        'proofs_task_created_idx',           'index proofs_task_created_idx');
select has_index('public', 'proofs_of_work',        'proofs_user_id_idx',                'index proofs_user_id_idx');
select has_index('public', 'proofs_of_work',        'proofs_reviewed_by_idx',            'index proofs_reviewed_by_idx');
select has_index('public', 'proofs_of_work',        'proofs_one_pending_per_task',       'index proofs_one_pending_per_task');
select has_index('public', 'messages',              'messages_project_created_idx',      'index messages_project_created_idx');
select has_index('public', 'messages',              'messages_sender_id_idx',            'index messages_sender_id_idx');
select has_index('public', 'storage_cleanup_queue', 'storage_cleanup_queue_queued_idx',  'index storage_cleanup_queue_queued_idx');
select index_is_unique('public', 'proofs_of_work', 'proofs_one_pending_per_task');
select col_is_unique('public', 'proofs_of_work', 'image_path', 'proofs_of_work.image_path is unique');

-- The view uses the reader's permissions --------------------------------------
select ok(
  (select 'security_invoker=true' = any (reloptions)
     from pg_class where oid = 'public.project_progress'::regclass),
  'project_progress is created with security_invoker = true');


-- =============================================================================
-- Part B: behaviour
-- =============================================================================

-- Test data. Owner and Member are fake auth accounts; their profiles are
-- created by the sign-up trigger. P1 has tasks, P2 is empty. The owner
-- becomes a leader of both projects automatically.
insert into auth.users (id, email, raw_user_meta_data) values
  ('11111111-1111-1111-1111-111111111111', 'owner@example.test',  '{"full_name": "Owner"}'),
  ('22222222-2222-2222-2222-222222222222', 'member@example.test', '{"full_name": "Member"}');

insert into public.projects (id, name, owner_id) values
  ('aaaaaaaa-0000-0000-0000-000000000001', 'Project 1', '11111111-1111-1111-1111-111111111111'),
  ('aaaaaaaa-0000-0000-0000-000000000002', 'Project 2', '11111111-1111-1111-1111-111111111111');

insert into public.project_members (project_id, user_id, role) values
  ('aaaaaaaa-0000-0000-0000-000000000001', '22222222-2222-2222-2222-222222222222', 'member');

-- T1: to-do, assigned to Member, due in 2 days.
insert into public.tasks (id, project_id, title, assignee_id, due_date) values
  ('c0000000-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000001', 'Task 1',
   '22222222-2222-2222-2222-222222222222', now() + interval '2 days');

-- T2: done, due in 5 days. T3: to-do, deadline passed yesterday (overdue).
-- The app can never create these directly, so the new-task trigger is
-- switched off just for this insert (undone by the rollback anyway).
alter table public.tasks disable trigger tasks_guard_insert;
insert into public.tasks (id, project_id, title, status, due_date) values
  ('c0000000-0000-0000-0000-000000000002', 'aaaaaaaa-0000-0000-0000-000000000001', 'Task 2',
   'done', now() + interval '5 days'),
  ('c0000000-0000-0000-0000-000000000003', 'aaaaaaaa-0000-0000-0000-000000000001', 'Task 3',
   'todo', now() - interval '1 day');
alter table public.tasks enable trigger tasks_guard_insert;

insert into public.messages (project_id, sender_id, content) values
  ('aaaaaaaa-0000-0000-0000-000000000001', '22222222-2222-2222-2222-222222222222', 'Hello team');

-- profiles -----------------------------------------------------------------
select throws_ok(
  $$ insert into public.profiles (id, full_name)
     values ('11111111-1111-1111-1111-111111111111', '   ') $$,
  '23514', null, 'profiles: a blank name is rejected');
select throws_ok(
  $$ update public.profiles set full_name = repeat('x', 101)
     where id = '11111111-1111-1111-1111-111111111111' $$,
  '23514', null, 'profiles: a name over 100 characters is rejected');

-- projects -----------------------------------------------------------------
select throws_ok(
  $$ insert into public.projects (name, owner_id)
     values ('', '11111111-1111-1111-1111-111111111111') $$,
  '23514', null, 'projects: an empty name is rejected');
select throws_ok(
  $$ insert into public.projects (name, description, owner_id)
     values ('P', repeat('x', 1001), '11111111-1111-1111-1111-111111111111') $$,
  '23514', null, 'projects: a description over 1000 characters is rejected');

-- project_members ----------------------------------------------------------
select throws_ok(
  $$ insert into public.project_members (project_id, user_id)
     values ('aaaaaaaa-0000-0000-0000-000000000001', '22222222-2222-2222-2222-222222222222') $$,
  '23505', null, 'project_members: the same user cannot join a project twice');
select throws_ok(
  $$ insert into public.project_members (project_id, user_id, role)
     values ('aaaaaaaa-0000-0000-0000-000000000002', '22222222-2222-2222-2222-222222222222', 'admin') $$,
  '22P02', null, 'project_members: an unknown role is rejected');

-- tasks --------------------------------------------------------------------
select throws_ok(
  $$ insert into public.tasks (project_id, title)
     values ('aaaaaaaa-0000-0000-0000-000000000001', 'No deadline') $$,
  '23502', null, 'tasks: a task without a deadline is rejected');
select throws_ok(
  $$ insert into public.tasks (project_id, title, status, due_date)
     values ('aaaaaaaa-0000-0000-0000-000000000001', 'Nobody', 'in_progress', now() + interval '1 day') $$,
  '23514', null, 'tasks: an in_progress task must have an assignee');
select throws_ok(
  $$ insert into public.tasks (project_id, title, status, due_date)
     values ('aaaaaaaa-0000-0000-0000-000000000001', 'Bad', 'finished', now() + interval '1 day') $$,
  '22P02', null, 'tasks: an unknown status is rejected');
select is(
  (select status::text || '/' || priority::text
     from public.tasks where id = 'c0000000-0000-0000-0000-000000000001'),
  'todo/medium',
  'tasks: status defaults to todo and priority to medium');

-- proofs_of_work -----------------------------------------------------------
select throws_ok(
  $$ insert into public.proofs_of_work (task_id, user_id, image_path, latitude, longitude, captured_at)
     values ('c0000000-0000-0000-0000-000000000001', '22222222-2222-2222-2222-222222222222',
             'x/lat.jpg', 91, 0, now()) $$,
  '23514', null, 'proofs: latitude above 90 is rejected');
select throws_ok(
  $$ insert into public.proofs_of_work (task_id, user_id, image_path, latitude, longitude, captured_at)
     values ('c0000000-0000-0000-0000-000000000001', '22222222-2222-2222-2222-222222222222',
             'x/lng.jpg', 0, -181, now()) $$,
  '23514', null, 'proofs: longitude below -180 is rejected');
select throws_ok(
  $$ insert into public.proofs_of_work (task_id, user_id, image_path, latitude, longitude, captured_at, status)
     values ('c0000000-0000-0000-0000-000000000001', '22222222-2222-2222-2222-222222222222',
             'x/a.jpg', 0, 0, now(), 'approved') $$,
  '23514', null, 'proofs: an approved proof needs reviewed_at');
select throws_ok(
  $$ insert into public.proofs_of_work (task_id, user_id, image_path, latitude, longitude, captured_at, reviewed_at)
     values ('c0000000-0000-0000-0000-000000000001', '22222222-2222-2222-2222-222222222222',
             'x/b.jpg', 0, 0, now(), now()) $$,
  '23514', null, 'proofs: a pending proof cannot have a review time');
select throws_ok(
  $$ insert into public.proofs_of_work (task_id, user_id, image_path, latitude, longitude, captured_at, status, reviewed_at)
     values ('c0000000-0000-0000-0000-000000000001', '22222222-2222-2222-2222-222222222222',
             'x/c.jpg', 0, 0, now(), 'rejected', now()) $$,
  '23514', null, 'proofs: a rejection without a note is rejected');
select throws_ok(
  $$ insert into public.proofs_of_work (task_id, user_id, image_path, latitude, longitude, captured_at, status, reviewed_at, review_note)
     values ('c0000000-0000-0000-0000-000000000001', '22222222-2222-2222-2222-222222222222',
             'x/d.jpg', 0, 0, now(), 'rejected', now(), '   ') $$,
  '23514', null, 'proofs: a rejection with a blank note is rejected');
select lives_ok(
  $$ insert into public.proofs_of_work (task_id, user_id, image_path, latitude, longitude, captured_at)
     values ('c0000000-0000-0000-0000-000000000001', '22222222-2222-2222-2222-222222222222',
             'p1/t1/u2/first.jpg', 30.0444, 31.2357, now()) $$,
  'proofs: a valid pending proof is accepted');
select throws_ok(
  $$ insert into public.proofs_of_work (task_id, user_id, image_path, latitude, longitude, captured_at)
     values ('c0000000-0000-0000-0000-000000000001', '22222222-2222-2222-2222-222222222222',
             'p1/t1/u2/second.jpg', 0, 0, now()) $$,
  '23505', null, 'proofs: a second pending proof for the same task is rejected');
select throws_ok(
  $$ insert into public.proofs_of_work (task_id, user_id, image_path, latitude, longitude, captured_at, status, reviewed_at)
     values ('c0000000-0000-0000-0000-000000000002', '22222222-2222-2222-2222-222222222222',
             'p1/t1/u2/first.jpg', 0, 0, now(), 'approved', now()) $$,
  '23505', null, 'proofs: the same image_path cannot be used twice');
select lives_ok(
  $$ insert into public.proofs_of_work (task_id, user_id, image_path, latitude, longitude, captured_at,
                                        status, reviewed_by, reviewed_at, review_note)
     values ('c0000000-0000-0000-0000-000000000001', '22222222-2222-2222-2222-222222222222',
             'p1/t1/u2/old.jpg', 0, 0, now() - interval '1 day',
             'rejected', '11111111-1111-1111-1111-111111111111', now(), 'Photo is blurry') $$,
  'proofs: a reviewed proof can exist next to the pending one (history)');

-- storage_cleanup_queue ----------------------------------------------------
select throws_ok(
  $$ insert into public.storage_cleanup_queue (path, bucket_id, reason)
     values ('x/1.jpg', 'avatars', 'proof_deleted') $$,
  '23514', null, 'queue: only the proof-images bucket is accepted');
select throws_ok(
  $$ insert into public.storage_cleanup_queue (path, reason)
     values ('x/2.jpg', 'because') $$,
  '23514', null, 'queue: an unknown reason is rejected');
insert into public.storage_cleanup_queue (path, reason) values ('x/3.jpg', 'unused_upload');
select is(
  (select bucket_id || '/' || attempts from public.storage_cleanup_queue where path = 'x/3.jpg'),
  'proof-images/0',
  'queue: bucket_id defaults to proof-images and attempts to 0');

-- messages -----------------------------------------------------------------
select throws_ok(
  $$ insert into public.messages (project_id, sender_id, content)
     values ('aaaaaaaa-0000-0000-0000-000000000001', '22222222-2222-2222-2222-222222222222', '  ') $$,
  '23514', null, 'messages: a blank message is rejected');
select throws_ok(
  $$ insert into public.messages (project_id, sender_id, content)
     values ('aaaaaaaa-0000-0000-0000-000000000001', '22222222-2222-2222-2222-222222222222', repeat('x', 2001)) $$,
  '23514', null, 'messages: a message over 2000 characters is rejected');

-- project_progress ---------------------------------------------------------
-- P1: 3 tasks, 1 done, 1 overdue -> 33%. Next deadline = earliest not-done task (T3).
select is(
  (select total_tasks || '/' || done_tasks || '/' || overdue_tasks || '/' || percent_done
          || '/' || (next_due_date = (select due_date from public.tasks
                                      where id = 'c0000000-0000-0000-0000-000000000003'))
     from public.project_progress where project_id = 'aaaaaaaa-0000-0000-0000-000000000001'),
  '3/1/1/33/true',
  'progress: Project 1 shows 3 tasks, 1 done, 1 overdue, 33%, and the earliest open deadline');
select is(
  (select total_tasks || '/' || done_tasks || '/' || overdue_tasks || '/' || percent_done
          || '/' || coalesce(next_due_date::text, 'none')
     from public.project_progress where project_id = 'aaaaaaaa-0000-0000-0000-000000000002'),
  '0/0/0/0/none',
  'progress: an empty project shows 0% and no next deadline');

-- Deleting accounts and projects -------------------------------------------
select throws_ok(
  $$ delete from public.profiles where id = '11111111-1111-1111-1111-111111111111' $$,
  '23503', null, 'delete: a profile that owns a project cannot be deleted (restrict)');

select lives_ok(
  $$ delete from auth.users where id = '22222222-2222-2222-2222-222222222222' $$,
  'delete: deleting the Member account works');
select is(
  (select count(*)::int from public.proofs_of_work
    where user_id = '22222222-2222-2222-2222-222222222222'),
  0, 'delete: the deleted account''s proofs are deleted (cascade)');
select is(
  (select assignee_id from public.tasks where id = 'c0000000-0000-0000-0000-000000000001'),
  null, 'delete: tasks assigned to the deleted account become unassigned (set null)');
select is(
  (select count(*)::int from public.project_members
    where user_id = '22222222-2222-2222-2222-222222222222'),
  0, 'delete: the deleted account''s memberships are deleted (cascade)');
select is(
  (select count(*)::int from public.messages
    where project_id = 'aaaaaaaa-0000-0000-0000-000000000001' and sender_id is null),
  1, 'delete: the deleted account''s messages stay, with no sender (set null)');

select lives_ok(
  $$ delete from public.projects where id = 'aaaaaaaa-0000-0000-0000-000000000001' $$,
  'delete: the owner''s project can be deleted');
select is(
  (select (select count(*) from public.tasks           where project_id = 'aaaaaaaa-0000-0000-0000-000000000001')
        + (select count(*) from public.project_members where project_id = 'aaaaaaaa-0000-0000-0000-000000000001')
        + (select count(*) from public.messages        where project_id = 'aaaaaaaa-0000-0000-0000-000000000001')
        + (select count(*) from public.proofs_of_work)
   )::int,
  0, 'delete: deleting a project removes its tasks, members, messages and proofs (cascade)');


select * from finish();

rollback;
