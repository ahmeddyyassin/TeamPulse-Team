-- =============================================================================
-- Tests for migration 2: functions_and_triggers
-- (DATABASE_DESIGN.md sections 9–11; test numbers refer to section 17).
-- Run with: supabase test db
--
-- The story: Owner creates a project, adds Leader, Member and Sam, and they
-- work through the task and proof workflow. Each step checks one rule.
--
-- "Logging in" sets the user id that auth.uid() returns. These tests run as
-- postgres, so RLS does not apply; the RLS tests (3, 6, 8, 22, 26, 27, 28)
-- are in 03_security.test.sql. Everything is rolled back at the end.
-- =============================================================================

begin;

create extension if not exists pgtap with schema extensions;

select plan(104);


-- -----------------------------------------------------------------------------
-- Test helpers (temporary: they disappear at the end of the session)
-- -----------------------------------------------------------------------------

-- Pretend to be this user: auth.uid() now returns p_user.
create function pg_temp.login_as(p_user uuid) returns void
language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', p_user)::text, true);
$$;

-- The storage path the app would build for a proof photo in the test project.
create function pg_temp.path(p_task uuid, p_user uuid, p_file text) returns text
language sql as $$
  select 'aaaaaaaa-0000-0000-0000-000000000001/' || p_task || '/' || p_user || '/' || p_file;
$$;

-- Pretend a photo was uploaded p_age ago (the Storage API is not used in SQL tests).
create function pg_temp.upload(p_task uuid, p_user uuid, p_file text,
                               p_age interval default '0 seconds') returns text
language sql as $$
  insert into storage.objects (bucket_id, name, created_at)
  values ('proof-images', pg_temp.path(p_task, p_user, p_file), now() - p_age)
  returning name;
$$;

-- Submit proof the way the app does, with a fixed GPS position.
create function pg_temp.submit(p_task uuid, p_path text) returns uuid
language sql as $$
  select public.submit_proof(p_task, p_path, 30.0444, 31.2357, now(), 'Done');
$$;

-- The pending proof of a task.
create function pg_temp.pending_proof(p_task uuid) returns uuid
language sql as $$
  select id from public.proofs_of_work where task_id = p_task and status = 'pending';
$$;


-- -----------------------------------------------------------------------------
-- Test data
-- -----------------------------------------------------------------------------
-- Users: Owner 1111, Leader 2222, Member 3333, Sam 4444, Outsider 5555,
-- and 6666 who signed up without a name.
insert into auth.users (id, email, raw_user_meta_data) values
  ('11111111-1111-1111-1111-111111111111', 'owner@example.test',    '{"full_name": "Owner"}'),
  ('22222222-2222-2222-2222-222222222222', 'leader@example.test',   '{"full_name": "Leader"}'),
  ('33333333-3333-3333-3333-333333333333', 'member@example.test',   '{"full_name": "Member"}'),
  ('44444444-4444-4444-4444-444444444444', 'sam@example.test',      '{"full_name": "Sam"}'),
  ('55555555-5555-5555-5555-555555555555', 'outsider@example.test', '{"full_name": "Outsider"}'),
  ('66666666-6666-6666-6666-666666666666', 'noname@example.test',   '{}');


-- =============================================================================
-- Who may call the functions (11.9; test 25)
-- =============================================================================
select ok(not has_function_privilege('anon', 'public.start_task(uuid)', 'execute'),
  'privileges: anon (not logged in) cannot call app functions');
select ok(has_function_privilege('authenticated',
  'public.submit_proof(uuid, text, double precision, double precision, timestamptz, text)', 'execute'),
  'privileges: logged-in users can call app functions');
select ok(not has_function_privilege('authenticated', 'public.claim_proof_images_for_cleanup(int)', 'execute'),
  'privileges: logged-in users cannot call cleanup functions (test 25)');
select ok(has_function_privilege('service_role', 'public.claim_proof_images_for_cleanup(int)', 'execute'),
  'privileges: service_role can call cleanup functions');
select ok(not has_function_privilege('authenticated', 'public.guard_task_update()', 'execute'),
  'privileges: nobody can call trigger functions directly');
select ok(not has_function_privilege('anon', 'public.is_project_member(uuid)', 'execute'),
  'privileges: anon cannot call helper functions');


-- =============================================================================
-- Sign-up (10.1; test 1, database part)
-- =============================================================================
select is((select full_name from public.profiles where id = '11111111-1111-1111-1111-111111111111'),
  'Owner', 'sign-up: a profile is created with the name given at sign-up');
select is((select full_name from public.profiles where id = '66666666-6666-6666-6666-666666666666'),
  'New user', 'sign-up: without a name, the profile is called "New user"');


-- =============================================================================
-- Creating a project (10.2; test 2)
-- =============================================================================
select pg_temp.login_as('11111111-1111-1111-1111-111111111111');   -- Owner
insert into public.projects (id, name) values ('aaaaaaaa-0000-0000-0000-000000000001', 'Survey');

select is((select role::text from public.project_members
           where project_id = 'aaaaaaaa-0000-0000-0000-000000000001'
             and user_id = '11111111-1111-1111-1111-111111111111'),
  'leader', 'project: the creator becomes owner and leader automatically (test 2)');


-- =============================================================================
-- Members and roles (11.1, 11.2; test 4)
-- =============================================================================
select is((select added_full_name from public.add_member_by_email(
             'aaaaaaaa-0000-0000-0000-000000000001', '  LEADER@example.test ')),
  'Leader', 'members: adding by email returns the name; case and spaces are ignored (test 4)');
select lives_ok($$ select public.add_member_by_email('aaaaaaaa-0000-0000-0000-000000000001', 'member@example.test') $$,
  'members: Owner adds Member');
select lives_ok($$ select public.add_member_by_email('aaaaaaaa-0000-0000-0000-000000000001', 'sam@example.test') $$,
  'members: Owner adds Sam');
select throws_ok($$ select public.add_member_by_email('aaaaaaaa-0000-0000-0000-000000000001', 'nobody@example.test') $$,
  'P0002', 'No TeamPulse account uses this email', 'members: an unknown email is reported (test 4)');
select lives_ok($$ select public.add_member_by_email('aaaaaaaa-0000-0000-0000-000000000001', 'member@example.test') $$,
  'members: adding someone twice does not fail');
select is((select count(*)::int from public.project_members
           where project_id = 'aaaaaaaa-0000-0000-0000-000000000001'
             and user_id = '33333333-3333-3333-3333-333333333333'),
  1, 'members: ...and does not create a second membership');
select lives_ok($$ select public.set_member_role('aaaaaaaa-0000-0000-0000-000000000001',
                                                 '22222222-2222-2222-2222-222222222222', 'leader') $$,
  'roles: Owner promotes Leader');
select is((select role::text from public.project_members
           where project_id = 'aaaaaaaa-0000-0000-0000-000000000001'
             and user_id = '22222222-2222-2222-2222-222222222222'),
  'leader', 'roles: Leader is now a leader');
select throws_ok($$ select public.set_member_role('aaaaaaaa-0000-0000-0000-000000000001',
                                                  '11111111-1111-1111-1111-111111111111', 'member') $$,
  '42501', 'The project owner always stays a leader', 'roles: the owner cannot be demoted');

select pg_temp.login_as('22222222-2222-2222-2222-222222222222');   -- Leader
select throws_ok($$ select public.set_member_role('aaaaaaaa-0000-0000-0000-000000000001',
                                                  '33333333-3333-3333-3333-333333333333', 'leader') $$,
  '42501', 'Only the project owner can change roles', 'roles: a leader who is not the owner cannot change roles');

select pg_temp.login_as('33333333-3333-3333-3333-333333333333');   -- Member
select throws_ok($$ select public.add_member_by_email('aaaaaaaa-0000-0000-0000-000000000001', 'outsider@example.test') $$,
  '42501', 'Only project leaders can add members', 'members: a plain member cannot add members');


-- =============================================================================
-- Helper functions (section 9)
-- =============================================================================
select pg_temp.login_as('22222222-2222-2222-2222-222222222222');   -- Leader
select ok(public.is_project_member('aaaaaaaa-0000-0000-0000-000000000001'), 'helpers: Leader is a member');
select ok(public.is_project_leader('aaaaaaaa-0000-0000-0000-000000000001'), 'helpers: Leader is a leader');
select ok(not public.is_project_owner('aaaaaaaa-0000-0000-0000-000000000001'), 'helpers: Leader is not the owner');
select ok(public.shares_project_with('11111111-1111-1111-1111-111111111111'), 'helpers: Leader shares a project with Owner');

select pg_temp.login_as('55555555-5555-5555-5555-555555555555');   -- Outsider
select ok(not public.is_project_member('aaaaaaaa-0000-0000-0000-000000000001'), 'helpers: Outsider is not a member');
select ok(not public.shares_project_with('11111111-1111-1111-1111-111111111111'),
  'helpers: Outsider shares no project with Owner (test 28, database part)');
select is(public.storage_path_uuid(pg_temp.path('c0000000-0000-0000-0000-000000000001',
                                                '33333333-3333-3333-3333-333333333333', 'a.jpg'), 1),
  'aaaaaaaa-0000-0000-0000-000000000001'::uuid, 'helpers: storage_path_uuid reads the project folder');
select is(public.storage_path_uuid('not-a-uuid/x/y/a.jpg', 1), null::uuid,
  'helpers: storage_path_uuid returns null for an invalid path');


-- =============================================================================
-- Task rules (10.3, 10.4; tests 5, 7, 9)
-- =============================================================================
select pg_temp.login_as('22222222-2222-2222-2222-222222222222');   -- Leader

select throws_ok($$ insert into public.tasks (project_id, title, due_date)
                    values ('aaaaaaaa-0000-0000-0000-000000000001', 'Late', now() - interval '1 hour') $$,
  '23514', 'The deadline must be in the future', 'tasks: a past deadline is rejected (test 5)');
select throws_ok($$ insert into public.tasks (project_id, title, status, due_date)
                    values ('aaaaaaaa-0000-0000-0000-000000000001', 'Done already', 'done', now() + interval '1 day') $$,
  '23514', 'A new task must start as to-do', 'tasks: a new task cannot start as done');
select throws_ok($$ insert into public.tasks (project_id, title, assignee_id, due_date)
                    values ('aaaaaaaa-0000-0000-0000-000000000001', 'Outside', '55555555-5555-5555-5555-555555555555',
                            now() + interval '1 day') $$,
  '23514', 'A task can only be assigned to a member of its project',
  'tasks: a task cannot be assigned to a non-member (test 7)');

-- T1: Member's main task. T2: Owner's own task. T3: Member's second task.
-- T4: Sam (reassigned later). T5: Sam (account deleted later).
insert into public.tasks (id, project_id, title, assignee_id, due_date) values
  ('c0000000-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000001', 'Task 1',
   '33333333-3333-3333-3333-333333333333', now() + interval '3 days'),
  ('c0000000-0000-0000-0000-000000000002', 'aaaaaaaa-0000-0000-0000-000000000001', 'Task 2',
   '11111111-1111-1111-1111-111111111111', now() + interval '3 days'),
  ('c0000000-0000-0000-0000-000000000003', 'aaaaaaaa-0000-0000-0000-000000000001', 'Task 3',
   '33333333-3333-3333-3333-333333333333', now() + interval '3 days'),
  ('c0000000-0000-0000-0000-000000000004', 'aaaaaaaa-0000-0000-0000-000000000001', 'Task 4',
   '44444444-4444-4444-4444-444444444444', now() + interval '3 days'),
  ('c0000000-0000-0000-0000-000000000005', 'aaaaaaaa-0000-0000-0000-000000000001', 'Task 5',
   '44444444-4444-4444-4444-444444444444', now() + interval '3 days');

select is((select created_by from public.tasks where id = 'c0000000-0000-0000-0000-000000000001'),
  '22222222-2222-2222-2222-222222222222'::uuid, 'tasks: created_by is filled in with the current user');
select throws_ok($$ update public.tasks set status = 'done' where id = 'c0000000-0000-0000-0000-000000000001' $$,
  '23514', 'A task cannot move from todo to done',
  'tasks: setting done directly is blocked by the trigger, even with full table rights (test 9)');
select throws_ok($$ update public.tasks set due_date = now() - interval '1 day'
                    where id = 'c0000000-0000-0000-0000-000000000001' $$,
  '23514', 'The deadline must be in the future', 'tasks: a deadline cannot be changed to the past');
select lives_ok($$ update public.tasks set title = 'Task 1 (edited)', updated_at = '2000-01-01'
                   where id = 'c0000000-0000-0000-0000-000000000001' $$,
  'tasks: a leader can edit the title');
select is((select updated_at from public.tasks where id = 'c0000000-0000-0000-0000-000000000001'),
  now(), 'tasks: updated_at is set automatically on every change');


-- =============================================================================
-- Starting a task (11.3; test 10)
-- =============================================================================
select pg_temp.login_as('44444444-4444-4444-4444-444444444444');   -- Sam
select throws_ok($$ select public.start_task('c0000000-0000-0000-0000-000000000001') $$,
  '42501', null, 'start: you cannot start someone else''s task (test 10)');

select pg_temp.login_as('33333333-3333-3333-3333-333333333333');   -- Member
select lives_ok($$ select public.start_task('c0000000-0000-0000-0000-000000000001') $$,
  'start: Member starts their own task (test 10)');
select is((select status::text from public.tasks where id = 'c0000000-0000-0000-0000-000000000001'),
  'in_progress', 'start: the task is now in_progress');
select throws_ok($$ select public.start_task('c0000000-0000-0000-0000-000000000001') $$,
  '42501', null, 'start: a task that is already started cannot be started again');


-- =============================================================================
-- Submitting proof (11.4; tests 12, 13, 14)
-- =============================================================================
select pg_temp.upload('c0000000-0000-0000-0000-000000000001', '33333333-3333-3333-3333-333333333333', 'photo1.jpg');
select pg_temp.upload('c0000000-0000-0000-0000-000000000001', '33333333-3333-3333-3333-333333333333', 'old.jpg', '13 hours');
select pg_temp.upload('c0000000-0000-0000-0000-000000000001', '44444444-4444-4444-4444-444444444444', 'sams.jpg');

select throws_ok($$ select pg_temp.submit('c0000000-0000-0000-0000-000000000001',
                     pg_temp.path('c0000000-0000-0000-0000-000000000001', '33333333-3333-3333-3333-333333333333', 'old.jpg')) $$,
  '23514', null, 'submit: a photo uploaded more than 12 hours ago is rejected (test 13)');
select throws_ok($$ select pg_temp.submit('c0000000-0000-0000-0000-000000000001',
                     pg_temp.path('c0000000-0000-0000-0000-000000000001', '33333333-3333-3333-3333-333333333333', 'missing.jpg')) $$,
  '23514', null, 'submit: a photo that was never uploaded is rejected');
select throws_ok($$ select pg_temp.submit('c0000000-0000-0000-0000-000000000001',
                     pg_temp.path('c0000000-0000-0000-0000-000000000001', '44444444-4444-4444-4444-444444444444', 'sams.jpg')) $$,
  '23514', null, 'submit: a photo from another user''s folder is rejected');

select pg_temp.login_as('44444444-4444-4444-4444-444444444444');   -- Sam
select throws_ok($$ select pg_temp.submit('c0000000-0000-0000-0000-000000000001',
                     pg_temp.path('c0000000-0000-0000-0000-000000000001', '33333333-3333-3333-3333-333333333333', 'photo1.jpg')) $$,
  '42501', null, 'submit: only the assignee can submit proof');

select pg_temp.login_as('33333333-3333-3333-3333-333333333333');   -- Member
select lives_ok($$ select pg_temp.submit('c0000000-0000-0000-0000-000000000001',
                    pg_temp.path('c0000000-0000-0000-0000-000000000001', '33333333-3333-3333-3333-333333333333', 'photo1.jpg')) $$,
  'submit: Member submits a valid proof (test 12)');
select is((select status::text from public.tasks where id = 'c0000000-0000-0000-0000-000000000001'),
  'submitted', 'submit: the task is now submitted (test 12)');
select pg_temp.upload('c0000000-0000-0000-0000-000000000001', '33333333-3333-3333-3333-333333333333', 'photo1b.jpg');
select throws_ok($$ select pg_temp.submit('c0000000-0000-0000-0000-000000000001',
                     pg_temp.path('c0000000-0000-0000-0000-000000000001', '33333333-3333-3333-3333-333333333333', 'photo1b.jpg')) $$,
  '23514', null, 'submit: a second proof while one is pending is rejected (test 12)');

select pg_temp.login_as('22222222-2222-2222-2222-222222222222');   -- Leader
select throws_ok($$ update public.tasks set assignee_id = '44444444-4444-4444-4444-444444444444'
                    where id = 'c0000000-0000-0000-0000-000000000001' $$,
  '23514', 'A proof is waiting for review. Review it before reassigning the task.',
  'reassign: blocked while a proof waits for review (test 14)');


-- =============================================================================
-- Reviewing proof: reject (11.6; tests 15, 17)
-- =============================================================================
select pg_temp.login_as('33333333-3333-3333-3333-333333333333');   -- Member
select throws_ok($$ select public.review_proof(pg_temp.pending_proof('c0000000-0000-0000-0000-000000000001'), true) $$,
  '42501', 'Only project leaders can review proofs', 'review: a member cannot approve their own proof (test 15)');

select pg_temp.login_as('22222222-2222-2222-2222-222222222222');   -- Leader
select throws_ok($$ select public.review_proof(pg_temp.pending_proof('c0000000-0000-0000-0000-000000000001'), false, '   ') $$,
  '23514', 'Please explain why the proof was rejected', 'review: rejecting without a note is refused (test 17)');
select lives_ok($$ select public.review_proof(pg_temp.pending_proof('c0000000-0000-0000-0000-000000000001'), false, 'Too blurry') $$,
  'review: Leader rejects with a note (test 17)');
select is((select status::text from public.tasks where id = 'c0000000-0000-0000-0000-000000000001'),
  'in_progress', 'review: after rejection the task is back in_progress (test 17)');
select is((select status::text from public.proofs_of_work
           where image_path = pg_temp.path('c0000000-0000-0000-0000-000000000001', '33333333-3333-3333-3333-333333333333', 'photo1.jpg')),
  'rejected', 'review: the proof is kept as rejected (history)');
select throws_ok($$ select public.review_proof(
                     (select id from public.proofs_of_work where status = 'rejected'), true) $$,
  '23514', 'This proof has already been reviewed', 'review: a reviewed proof cannot be reviewed again');


-- =============================================================================
-- Withdrawing proof (11.5; test 20)
-- =============================================================================
select pg_temp.login_as('33333333-3333-3333-3333-333333333333');   -- Member
select pg_temp.upload('c0000000-0000-0000-0000-000000000001', '33333333-3333-3333-3333-333333333333', 'photo2.jpg');
select lives_ok($$ select pg_temp.submit('c0000000-0000-0000-0000-000000000001',
                    pg_temp.path('c0000000-0000-0000-0000-000000000001', '33333333-3333-3333-3333-333333333333', 'photo2.jpg')) $$,
  'withdraw: Member submits a new proof');

select pg_temp.login_as('44444444-4444-4444-4444-444444444444');   -- Sam
select throws_ok($$ select public.withdraw_proof(pg_temp.pending_proof('c0000000-0000-0000-0000-000000000001')) $$,
  '42501', null, 'withdraw: you cannot withdraw someone else''s proof');

select pg_temp.login_as('33333333-3333-3333-3333-333333333333');   -- Member
select lives_ok($$ select public.withdraw_proof(pg_temp.pending_proof('c0000000-0000-0000-0000-000000000001')) $$,
  'withdraw: Member withdraws their pending proof (test 20)');
select is((select status::text from public.tasks where id = 'c0000000-0000-0000-0000-000000000001'),
  'in_progress', 'withdraw: the task is back in_progress (test 20)');
select ok(exists (select 1 from public.storage_cleanup_queue
                  where path = pg_temp.path('c0000000-0000-0000-0000-000000000001', '33333333-3333-3333-3333-333333333333', 'photo2.jpg')
                    and reason = 'proof_deleted'),
  'withdraw: the photo is queued for deletion (test 20)');
select throws_ok($$ select pg_temp.submit('c0000000-0000-0000-0000-000000000001',
                     pg_temp.path('c0000000-0000-0000-0000-000000000001', '33333333-3333-3333-3333-333333333333', 'photo2.jpg')) $$,
  '23514', null, 'withdraw: a photo waiting to be deleted cannot be submitted again');


-- =============================================================================
-- Reviewing proof: approve (11.6; tests 16, 18)
-- =============================================================================
select pg_temp.upload('c0000000-0000-0000-0000-000000000001', '33333333-3333-3333-3333-333333333333', 'photo3.jpg');
select lives_ok($$ select pg_temp.submit('c0000000-0000-0000-0000-000000000001',
                    pg_temp.path('c0000000-0000-0000-0000-000000000001', '33333333-3333-3333-3333-333333333333', 'photo3.jpg')) $$,
  'approve: Member submits again');

select pg_temp.login_as('22222222-2222-2222-2222-222222222222');   -- Leader
select lives_ok($$ select public.review_proof(pg_temp.pending_proof('c0000000-0000-0000-0000-000000000001'), true) $$,
  'approve: Leader approves (test 18)');
select is((select status::text from public.tasks where id = 'c0000000-0000-0000-0000-000000000001'),
  'done', 'approve: the task is done (test 18)');
select is((select status::text from public.proofs_of_work
           where image_path = pg_temp.path('c0000000-0000-0000-0000-000000000001', '33333333-3333-3333-3333-333333333333', 'photo3.jpg')),
  'approved', 'approve: the proof is approved (test 18)');
select is((select done_tasks::int from public.project_progress
           where project_id = 'aaaaaaaa-0000-0000-0000-000000000001'),
  1, 'approve: the progress view counts the done task (test 18)');

-- Temporary behaviour: a leader may approve their own proof (test 16).
select pg_temp.login_as('11111111-1111-1111-1111-111111111111');   -- Owner
select pg_temp.upload('c0000000-0000-0000-0000-000000000002', '11111111-1111-1111-1111-111111111111', 'own.jpg');
select lives_ok($$ select public.start_task('c0000000-0000-0000-0000-000000000002') $$,
  'self-approval: Owner starts their own task');
select lives_ok($$ select pg_temp.submit('c0000000-0000-0000-0000-000000000002',
                    pg_temp.path('c0000000-0000-0000-0000-000000000002', '11111111-1111-1111-1111-111111111111', 'own.jpg')) $$,
  'self-approval: Owner submits proof');
select lives_ok($$ select public.review_proof(pg_temp.pending_proof('c0000000-0000-0000-0000-000000000002'), true) $$,
  'self-approval: Owner approves their own proof (test 16, temporarily allowed)');
select is((select status::text from public.tasks where id = 'c0000000-0000-0000-0000-000000000002'),
  'done', 'self-approval: the task is done');


-- =============================================================================
-- Reopening (11.7; test 19) and reassigning (10.4)
-- =============================================================================
select pg_temp.login_as('33333333-3333-3333-3333-333333333333');   -- Member
select throws_ok($$ select public.reopen_task('c0000000-0000-0000-0000-000000000001') $$,
  '42501', 'Only project leaders can reopen tasks', 'reopen: a member cannot reopen tasks');

select pg_temp.login_as('22222222-2222-2222-2222-222222222222');   -- Leader
select throws_ok($$ select public.reopen_task('c0000000-0000-0000-0000-000000000004') $$,
  '23514', 'Only finished tasks can be reopened', 'reopen: only done tasks can be reopened');
select lives_ok($$ select public.reopen_task('c0000000-0000-0000-0000-000000000001') $$,
  'reopen: Leader reopens Task 1 (test 19)');
select is((select status::text || '/' || assignee_id from public.tasks where id = 'c0000000-0000-0000-0000-000000000001'),
  'in_progress/33333333-3333-3333-3333-333333333333',
  'reopen: the task is back in_progress with the same assignee (test 19)');

select pg_temp.login_as('44444444-4444-4444-4444-444444444444');   -- Sam
select lives_ok($$ select public.start_task('c0000000-0000-0000-0000-000000000004') $$,
  'reassign: Sam starts Task 4');
select pg_temp.login_as('22222222-2222-2222-2222-222222222222');   -- Leader
select lives_ok($$ update public.tasks set assignee_id = '22222222-2222-2222-2222-222222222222'
                   where id = 'c0000000-0000-0000-0000-000000000004' $$,
  'reassign: Leader gives Task 4 to themselves');
select is((select status::text from public.tasks where id = 'c0000000-0000-0000-0000-000000000004'),
  'todo', 'reassign: a reassigned in-progress task starts again as todo');
select throws_ok($$ update public.tasks set assignee_id = '22222222-2222-2222-2222-222222222222'
                    where id = 'c0000000-0000-0000-0000-000000000002' $$,
  '23514', 'Reopen the task before reassigning it', 'reassign: a done task must be reopened first');


-- =============================================================================
-- Removing a member (10.5; test 21)
-- =============================================================================
-- Task 3 gets finished by Member, then Member submits proof for Task 1.
select pg_temp.login_as('33333333-3333-3333-3333-333333333333');   -- Member
select pg_temp.upload('c0000000-0000-0000-0000-000000000003', '33333333-3333-3333-3333-333333333333', 'photo5.jpg');
select pg_temp.upload('c0000000-0000-0000-0000-000000000001', '33333333-3333-3333-3333-333333333333', 'photo4.jpg');
select lives_ok($$ select public.start_task('c0000000-0000-0000-0000-000000000003') $$,
  'removal setup: Member starts Task 3');
select lives_ok($$ select pg_temp.submit('c0000000-0000-0000-0000-000000000003',
                    pg_temp.path('c0000000-0000-0000-0000-000000000003', '33333333-3333-3333-3333-333333333333', 'photo5.jpg')) $$,
  'removal setup: Member submits proof for Task 3');
select pg_temp.login_as('22222222-2222-2222-2222-222222222222');   -- Leader
select lives_ok($$ select public.review_proof(pg_temp.pending_proof('c0000000-0000-0000-0000-000000000003'), true) $$,
  'removal setup: Leader approves Task 3');
select pg_temp.login_as('33333333-3333-3333-3333-333333333333');   -- Member
select lives_ok($$ select pg_temp.submit('c0000000-0000-0000-0000-000000000001',
                    pg_temp.path('c0000000-0000-0000-0000-000000000001', '33333333-3333-3333-3333-333333333333', 'photo4.jpg')) $$,
  'removal setup: Member submits proof for Task 1 (now submitted)');

select lives_ok($$ delete from public.project_members
                   where project_id = 'aaaaaaaa-0000-0000-0000-000000000001'
                     and user_id = '33333333-3333-3333-3333-333333333333' $$,
  'removal: Member is removed from the project (test 21)');
select ok(pg_temp.pending_proof('c0000000-0000-0000-0000-000000000001') is null,
  'removal: their pending proof is withdrawn (test 21)');
select ok(exists (select 1 from public.storage_cleanup_queue
                  where path = pg_temp.path('c0000000-0000-0000-0000-000000000001', '33333333-3333-3333-3333-333333333333', 'photo4.jpg')),
  'removal: its photo is queued for deletion (test 21)');
select is((select status::text || '/' || coalesce(assignee_id::text, 'nobody')
           from public.tasks where id = 'c0000000-0000-0000-0000-000000000001'),
  'todo/nobody', 'removal: their unfinished task becomes an unassigned todo task (test 21)');
select is((select status::text || '/' || assignee_id from public.tasks where id = 'c0000000-0000-0000-0000-000000000003'),
  'done/33333333-3333-3333-3333-333333333333', 'removal: their finished task keeps them, for history (test 21)');


-- =============================================================================
-- Deleting accounts (10.8; tests 29, 30)
-- =============================================================================
select pg_temp.login_as('44444444-4444-4444-4444-444444444444');   -- Sam
select pg_temp.upload('c0000000-0000-0000-0000-000000000005', '44444444-4444-4444-4444-444444444444', 'photo6.jpg');
select lives_ok($$ select public.start_task('c0000000-0000-0000-0000-000000000005') $$,
  'account setup: Sam starts Task 5');
select lives_ok($$ select pg_temp.submit('c0000000-0000-0000-0000-000000000005',
                    pg_temp.path('c0000000-0000-0000-0000-000000000005', '44444444-4444-4444-4444-444444444444', 'photo6.jpg')) $$,
  'account setup: Sam submits proof (Task 5 is now submitted)');

select lives_ok($$ delete from auth.users where id = '44444444-4444-4444-4444-444444444444' $$,
  'account: deleting Sam''s account works although Sam has a submitted task (test 29)');
select is((select status::text || '/' || coalesce(assignee_id::text, 'nobody')
           from public.tasks where id = 'c0000000-0000-0000-0000-000000000005'),
  'todo/nobody', 'account: Sam''s submitted task becomes an unassigned todo task (test 29)');
select ok(exists (select 1 from public.storage_cleanup_queue
                  where path = pg_temp.path('c0000000-0000-0000-0000-000000000005', '44444444-4444-4444-4444-444444444444', 'photo6.jpg')),
  'account: Sam''s pending photo is queued for deletion (test 29)');
select throws_ok($$ delete from auth.users where id = '11111111-1111-1111-1111-111111111111' $$,
  '23503', null, 'account: the account of a project owner cannot be deleted (test 30)');
select is((select count(*)::int from public.project_members
           where user_id = '11111111-1111-1111-1111-111111111111'),
  1, 'account: ...and nothing was changed by the failed attempt (test 30)');


-- =============================================================================
-- Cleanup functions (11.8; test 24, database part)
-- =============================================================================
-- An upload nobody used for 25 hours, and a path wrongly queued although an
-- approved proof still uses it.
select pg_temp.upload('c0000000-0000-0000-0000-000000000001', '22222222-2222-2222-2222-222222222222', 'orphan.jpg', '25 hours');
insert into public.storage_cleanup_queue (path, reason)
values (pg_temp.path('c0000000-0000-0000-0000-000000000001', '33333333-3333-3333-3333-333333333333', 'photo3.jpg'), 'proof_deleted')
on conflict (path) do nothing;

create temp table claimed as
  select public.claim_proof_images_for_cleanup(100) as path;

select ok(pg_temp.path('c0000000-0000-0000-0000-000000000001', '22222222-2222-2222-2222-222222222222', 'orphan.jpg')
            in (select path from claimed),
  'cleanup: an upload unused for over 24 hours is handed out for deletion');
select ok(pg_temp.path('c0000000-0000-0000-0000-000000000001', '33333333-3333-3333-3333-333333333333', 'photo2.jpg')
            in (select path from claimed),
  'cleanup: the withdrawn photo is handed out for deletion');
select ok(pg_temp.path('c0000000-0000-0000-0000-000000000001', '33333333-3333-3333-3333-333333333333', 'photo3.jpg')
            not in (select path from claimed union all select path from public.storage_cleanup_queue),
  'cleanup: a photo used by a proof is never handed out, and is removed from the queue');
select ok(pg_temp.path('c0000000-0000-0000-0000-000000000001', '33333333-3333-3333-3333-333333333333', 'photo1b.jpg')
            not in (select path from claimed),
  'cleanup: a recent unused upload is left alone (it may still be submitted)');
select lives_ok($$ select public.fail_proof_image_cleanup(
                     array[pg_temp.path('c0000000-0000-0000-0000-000000000001', '22222222-2222-2222-2222-222222222222', 'orphan.jpg')],
                     'Storage timeout') $$,
  'cleanup: a failed delete can be recorded');
select is((select attempts || '/' || last_error from public.storage_cleanup_queue
           where path = pg_temp.path('c0000000-0000-0000-0000-000000000001', '22222222-2222-2222-2222-222222222222', 'orphan.jpg')),
  '1/Storage timeout', 'cleanup: the attempt count and error are saved');
select lives_ok($$ select public.complete_proof_image_cleanup(
                     array[pg_temp.path('c0000000-0000-0000-0000-000000000001', '22222222-2222-2222-2222-222222222222', 'orphan.jpg')]) $$,
  'cleanup: a successful delete can be recorded');
select ok(not exists (select 1 from public.storage_cleanup_queue
                      where path = pg_temp.path('c0000000-0000-0000-0000-000000000001', '22222222-2222-2222-2222-222222222222', 'orphan.jpg')),
  'cleanup: the deleted path leaves the queue');


-- =============================================================================
-- Deleting the project (test 23)
-- =============================================================================
create temp table photos_before as select image_path from public.proofs_of_work;

select ok((select count(*) from photos_before) > 0, 'project delete: there are proofs before deleting');
select lives_ok($$ delete from public.projects where id = 'aaaaaaaa-0000-0000-0000-000000000001' $$,
  'project delete: the owner''s project is deleted (test 23)');
select is((select count(*)::int from photos_before b
           where not exists (select 1 from public.storage_cleanup_queue q where q.path = b.image_path)),
  0, 'project delete: every proof photo of the project is queued for deletion (test 23)');


select * from finish();

rollback;
