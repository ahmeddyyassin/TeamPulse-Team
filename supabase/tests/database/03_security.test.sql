-- =============================================================================
-- Tests for migration 3: security
-- (DATABASE_DESIGN.md sections 12, 13 and 15.1; test numbers refer to section 17).
-- Run with: supabase test db
--
-- Unlike file 02, these tests run as a real app user: role `authenticated`
-- (logged in) or `anon` (not logged in), so privileges and RLS apply.
-- `reset role` goes back to postgres to check results or prepare data.
--
-- How a blocked action shows up:
--   - a column or table the role has no privilege on: "permission denied"
--   - inserting a row RLS doesn't allow: "violates row-level security policy"
--   - reading, updating or deleting a row RLS hides: 0 rows, no error
--
-- The story: Project A (Owner, Leader, Member, Sam) and Project B (Outsider).
-- Everyone tries to reach data they shouldn't. Everything is rolled back.
-- =============================================================================

begin;

create extension if not exists pgtap with schema extensions;

select plan(88);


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


-- -----------------------------------------------------------------------------
-- Test data (created as postgres, which RLS does not apply to)
-- -----------------------------------------------------------------------------
-- Users: Owner 1111, Leader 2222, Member 3333, Sam 4444, Outsider 5555.
insert into auth.users (id, email, raw_user_meta_data) values
  ('11111111-1111-1111-1111-111111111111', 'owner@example.test',    '{"full_name": "Owner"}'),
  ('22222222-2222-2222-2222-222222222222', 'leader@example.test',   '{"full_name": "Leader"}'),
  ('33333333-3333-3333-3333-333333333333', 'member@example.test',   '{"full_name": "Member"}'),
  ('44444444-4444-4444-4444-444444444444', 'sam@example.test',      '{"full_name": "Sam"}'),
  ('55555555-5555-5555-5555-555555555555', 'outsider@example.test', '{"full_name": "Outsider"}');

-- Project A belongs to Owner, Project B to Outsider (the trigger makes each owner a leader).
insert into public.projects (id, name, owner_id) values
  ('aaaaaaaa-0000-0000-0000-000000000001', 'Project A', '11111111-1111-1111-1111-111111111111'),
  ('aaaaaaaa-0000-0000-0000-000000000002', 'Project B', '55555555-5555-5555-5555-555555555555');

insert into public.project_members (project_id, user_id, role) values
  ('aaaaaaaa-0000-0000-0000-000000000001', '22222222-2222-2222-2222-222222222222', 'leader'),
  ('aaaaaaaa-0000-0000-0000-000000000001', '33333333-3333-3333-3333-333333333333', 'member'),
  ('aaaaaaaa-0000-0000-0000-000000000001', '44444444-4444-4444-4444-444444444444', 'member');

-- One task, one proof and one chat message in each project.
insert into public.tasks (id, project_id, title, assignee_id, due_date) values
  ('c0000000-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000001',
   'Task in A', '33333333-3333-3333-3333-333333333333', now() + interval '7 days'),
  ('c0000000-0000-0000-0000-000000000002', 'aaaaaaaa-0000-0000-0000-000000000002',
   'Task in B', null, now() + interval '7 days');

insert into public.proofs_of_work (task_id, user_id, image_path, latitude, longitude, captured_at) values
  ('c0000000-0000-0000-0000-000000000001', '33333333-3333-3333-3333-333333333333',
   'aaaaaaaa-0000-0000-0000-000000000001/c0000000-0000-0000-0000-000000000001/33333333-3333-3333-3333-333333333333/a.jpg',
   30.0444, 31.2357, now()),
  ('c0000000-0000-0000-0000-000000000002', '55555555-5555-5555-5555-555555555555',
   'aaaaaaaa-0000-0000-0000-000000000002/c0000000-0000-0000-0000-000000000002/55555555-5555-5555-5555-555555555555/b.jpg',
   30.0444, 31.2357, now());

insert into public.messages (project_id, sender_id, content) values
  ('aaaaaaaa-0000-0000-0000-000000000001', '33333333-3333-3333-3333-333333333333', 'Hello A'),
  ('aaaaaaaa-0000-0000-0000-000000000002', '55555555-5555-5555-5555-555555555555', 'Hello B');


-- =============================================================================
-- Setup checks (as postgres)
-- =============================================================================
select is(
  (select count(*)::int from pg_class c join pg_namespace n on n.oid = c.relnamespace
   where n.nspname = 'public' and c.relkind = 'r' and c.relrowsecurity),
  7, 'setup: RLS is on for all 7 tables');

select is(
  (select array_agg(tablename::text) from pg_publication_tables
   where pubname = 'supabase_realtime' and schemaname = 'public'),
  array['messages'], 'setup: only messages is sent through Realtime (15.1)');

select ok(not has_table_privilege('anon', 'public.tasks', 'select'),
  'setup: anon has no privileges on the tables');
select ok(has_table_privilege('service_role', 'public.storage_cleanup_queue', 'select'),
  'setup: service_role (the server) still has full access');


-- =============================================================================
-- Not logged in (test 27)
-- =============================================================================
select pg_temp.logout();

select throws_like($$ select * from public.profiles $$,        '%permission denied%', 'anon: cannot read profiles');
select throws_like($$ select * from public.projects $$,        '%permission denied%', 'anon: cannot read projects');
select throws_like($$ select * from public.project_members $$, '%permission denied%', 'anon: cannot read project_members');
select throws_like($$ select * from public.tasks $$,           '%permission denied%', 'anon: cannot read tasks');
select throws_like($$ select * from public.proofs_of_work $$,  '%permission denied%', 'anon: cannot read proofs');
select throws_like($$ select * from public.messages $$,        '%permission denied%', 'anon: cannot read messages');
select throws_like($$ select * from public.project_progress $$,'%permission denied%', 'anon: cannot read the progress view');
select throws_like($$ insert into public.projects (name) values ('Anon project') $$,
  '%permission denied%', 'anon: cannot create a project');

reset role;


-- =============================================================================
-- Outsider: logged in, but not in Project A (tests 3 and 28)
-- =============================================================================
select pg_temp.login_as('55555555-5555-5555-5555-555555555555');   -- Outsider

-- Reading (test 3): only their own Project B is visible.
select is((select array_agg(name) from public.projects), array['Project B'],
  'outsider: sees only their own project');
select is_empty($$ select 1 from public.project_members where project_id = 'aaaaaaaa-0000-0000-0000-000000000001' $$,
  'outsider: cannot see the members of Project A');
select is_empty($$ select 1 from public.tasks where project_id = 'aaaaaaaa-0000-0000-0000-000000000001' $$,
  'outsider: cannot see the tasks of Project A');
select is_empty($$ select 1 from public.proofs_of_work where task_id = 'c0000000-0000-0000-0000-000000000001' $$,
  'outsider: cannot see the proofs (photos) of Project A');
select is_empty($$ select 1 from public.messages where project_id = 'aaaaaaaa-0000-0000-0000-000000000001' $$,
  'outsider: cannot read the chat of Project A');
select is_empty($$ select 1 from public.project_progress where project_id = 'aaaaaaaa-0000-0000-0000-000000000001' $$,
  'outsider: cannot see the progress of Project A');
select is((select count(*)::int from public.tasks), 1,
  'outsider: still sees the task of their own project');

-- Profiles (test 28): only their own, because they share no project with anyone.
select is((select array_agg(full_name) from public.profiles), array['Outsider'],
  'outsider: cannot list other users'' profiles (test 28)');

-- Writing into Project A.
select is_empty($$ update public.projects set name = 'Hacked' where id = 'aaaaaaaa-0000-0000-0000-000000000001' returning id $$,
  'outsider: cannot rename Project A');
select is_empty($$ delete from public.projects where id = 'aaaaaaaa-0000-0000-0000-000000000001' returning id $$,
  'outsider: cannot delete Project A');
select throws_like($$ insert into public.tasks (project_id, title, due_date)
                      values ('aaaaaaaa-0000-0000-0000-000000000001', 'Sneaky', now() + interval '1 day') $$,
  '%row-level security%', 'outsider: cannot create a task in Project A');
select is_empty($$ update public.tasks set title = 'Hacked' where id = 'c0000000-0000-0000-0000-000000000001' returning id $$,
  'outsider: cannot edit a task in Project A');
select is_empty($$ delete from public.tasks where id = 'c0000000-0000-0000-0000-000000000001' returning id $$,
  'outsider: cannot delete a task in Project A');
select throws_like($$ insert into public.messages (project_id, content)
                      values ('aaaaaaaa-0000-0000-0000-000000000001', 'Spam') $$,
  '%row-level security%', 'outsider: cannot post in the chat of Project A');
select is_empty($$ delete from public.project_members where project_id = 'aaaaaaaa-0000-0000-0000-000000000001' returning user_id $$,
  'outsider: cannot remove members of Project A');
select throws_like($$ insert into public.project_members (project_id, user_id)
                      values ('aaaaaaaa-0000-0000-0000-000000000001', '55555555-5555-5555-5555-555555555555') $$,
  '%permission denied%', 'outsider: cannot add themselves to Project A');
select is_empty($$ update public.profiles set full_name = 'Hacked' where id = '33333333-3333-3333-3333-333333333333' returning id $$,
  'outsider: cannot change another user''s name');

reset role;
select is((select name from public.projects where id = 'aaaaaaaa-0000-0000-0000-000000000001'), 'Project A',
  'outsider: Project A is unchanged (checked as postgres)');
select is((select count(*)::int from public.tasks where project_id = 'aaaaaaaa-0000-0000-0000-000000000001'), 1,
  'outsider: the tasks of Project A are unchanged');


-- =============================================================================
-- Member of Project A (tests 6, 26, 28, 31)
-- =============================================================================
select pg_temp.login_as('33333333-3333-3333-3333-333333333333');   -- Member

-- Reading: everything in Project A, nothing in Project B.
select is((select array_agg(name) from public.projects), array['Project A'],
  'member: sees only Project A');
select is((select count(*)::int from public.project_members), 4,
  'member: sees all 4 members of Project A');
select is((select array_agg(title) from public.tasks), array['Task in A'],
  'member: sees the tasks of Project A only');
select is((select count(*)::int from public.proofs_of_work), 1,
  'member: sees the proofs of Project A only');
select is((select array_agg(content) from public.messages), array['Hello A'],
  'member: reads the chat of Project A only');
select is((select array_agg(project_id) from public.project_progress),
  array['aaaaaaaa-0000-0000-0000-000000000001'::uuid],
  'member: sees the progress of Project A only');

-- Profiles (test 28): teammates yes, Outsider no.
select is((select array_agg(full_name order by full_name) from public.profiles),
  array['Leader', 'Member', 'Owner', 'Sam'],
  'member: can read teammates'' profiles, but not Outsider''s (test 28)');

-- Tasks (test 6): members cannot create, edit or delete tasks directly.
select throws_like($$ insert into public.tasks (project_id, title, due_date)
                      values ('aaaaaaaa-0000-0000-0000-000000000001', 'My own task', now() + interval '1 day') $$,
  '%row-level security%', 'member: cannot create a task (test 6)');
select is_empty($$ update public.tasks set title = 'Changed' where id = 'c0000000-0000-0000-0000-000000000001' returning id $$,
  'member: cannot edit a task (test 6)');
select is_empty($$ delete from public.tasks where id = 'c0000000-0000-0000-0000-000000000001' returning id $$,
  'member: cannot delete a task');
select throws_like($$ update public.tasks set status = 'done' where id = 'c0000000-0000-0000-0000-000000000001' $$,
  '%permission denied%', 'member: cannot set a task''s status directly');

-- Project: members cannot edit or delete it.
select is_empty($$ update public.projects set name = 'Renamed' where id = 'aaaaaaaa-0000-0000-0000-000000000001' returning id $$,
  'member: cannot rename the project');
select is_empty($$ delete from public.projects where id = 'aaaaaaaa-0000-0000-0000-000000000001' returning id $$,
  'member: cannot delete the project');

-- Membership: no promoting yourself, no removing others.
select throws_like($$ update public.project_members set role = 'leader'
                      where user_id = '33333333-3333-3333-3333-333333333333' $$,
  '%permission denied%', 'member: cannot make themselves a leader');
select is_empty($$ delete from public.project_members where user_id = '44444444-4444-4444-4444-444444444444' returning user_id $$,
  'member: cannot remove another member');

-- Proofs: no direct writes (only through the functions).
select throws_like($$ update public.proofs_of_work set status = 'approved' $$,
  '%permission denied%', 'member: cannot approve a proof directly');
select throws_like($$ delete from public.proofs_of_work $$,
  '%permission denied%', 'member: cannot delete proofs directly');
select throws_like($$ insert into public.proofs_of_work (task_id, user_id, image_path, latitude, longitude, captured_at)
                      values ('c0000000-0000-0000-0000-000000000001', '33333333-3333-3333-3333-333333333333',
                              'x.jpg', 0, 0, now()) $$,
  '%permission denied%', 'member: cannot insert a proof directly');

-- Chat (test 26).
with m as (
  insert into public.messages (project_id, content)
  values ('aaaaaaaa-0000-0000-0000-000000000001', 'Hi team') returning sender_id)
select is((select sender_id from m), '33333333-3333-3333-3333-333333333333'::uuid,
  'member: can send a chat message, saved as themselves');
select throws_like($$ insert into public.messages (project_id, sender_id, content)
                      values ('aaaaaaaa-0000-0000-0000-000000000001', '22222222-2222-2222-2222-222222222222', 'Fake') $$,
  '%permission denied%', 'member: cannot send a message as someone else (test 26)');
select throws_like($$ insert into public.messages (project_id, content)
                      values ('aaaaaaaa-0000-0000-0000-000000000002', 'Wrong chat') $$,
  '%row-level security%', 'member: cannot post in another project''s chat');
select throws_like($$ update public.messages set content = 'Edited' $$,
  '%permission denied%', 'member: cannot edit messages');
select throws_like($$ delete from public.messages $$,
  '%permission denied%', 'member: cannot delete messages');

-- Own profile (test 31).
with p as (
  update public.profiles set full_name = 'Member Renamed'
  where id = '33333333-3333-3333-3333-333333333333' returning full_name)
select is((select full_name from p), 'Member Renamed', 'member: can change their own name');
select is_empty($$ update public.profiles set full_name = 'Hacked' where id = '22222222-2222-2222-2222-222222222222' returning id $$,
  'member: cannot change a teammate''s name');
select throws_like($$ update public.profiles set avatar_url = 'https://example.com/a.png'
                      where id = '33333333-3333-3333-3333-333333333333' $$,
  '%permission denied%', 'member: cannot change their avatar_url (test 31)');

-- Internal table (test 25).
select throws_like($$ select * from public.storage_cleanup_queue $$,
  '%permission denied%', 'member: cannot read storage_cleanup_queue (test 25)');

reset role;


-- =============================================================================
-- Leader of Project A (tests 8, 9, 22)
-- =============================================================================
select pg_temp.login_as('22222222-2222-2222-2222-222222222222');   -- Leader

-- Tasks: leaders can create and edit, but never the status (tests 8 and 9).
-- The id is not given: the app can't choose it, the database does.
with t as (
  insert into public.tasks (project_id, title, due_date)
  values ('aaaaaaaa-0000-0000-0000-000000000001', 'New task', now() + interval '3 days')
  returning status, created_by)
select is((select status::text || ' by ' || created_by from t),
  'todo by 22222222-2222-2222-2222-222222222222',
  'leader: can create a task; it starts as todo, created by them');
select throws_like($$ insert into public.tasks (id, project_id, title, due_date)
                      values (gen_random_uuid(), 'aaaaaaaa-0000-0000-0000-000000000001', 'Own id', now() + interval '1 day') $$,
  '%permission denied%', 'leader: cannot choose a task''s id');
with t as (
  update public.tasks set title = 'Renamed task' where title = 'New task' returning title)
select is((select title from t), 'Renamed task', 'leader: can edit a task');
select throws_like($$ update public.tasks set status = 'done' where title = 'Renamed task' $$,
  '%permission denied%', 'leader: cannot set a task straight to done (test 9)');
select throws_like($$ update public.tasks set project_id = 'aaaaaaaa-0000-0000-0000-000000000002'
                      where title = 'Renamed task' $$,
  '%permission denied%', 'leader: cannot move a task to another project (test 8)');
select throws_like($$ update public.tasks set created_by = '22222222-2222-2222-2222-222222222222' $$,
  '%permission denied%', 'leader: cannot change who created a task');
select throws_like($$ insert into public.tasks (project_id, title, due_date, status)
                      values ('aaaaaaaa-0000-0000-0000-000000000001', 'Already done', now() + interval '1 day', 'done') $$,
  '%permission denied%', 'leader: cannot create a task with a status');
select throws_like($$ insert into public.tasks (project_id, title, due_date)
                      values ('aaaaaaaa-0000-0000-0000-000000000002', 'Into B', now() + interval '1 day') $$,
  '%row-level security%', 'leader: cannot create a task in another project');
select is_empty($$ delete from public.tasks where id = 'c0000000-0000-0000-0000-000000000002' returning id $$,
  'leader: cannot delete a task in another project');

-- Project: leaders can edit it, but not change the owner or delete it (test 8).
with p as (
  update public.projects set name = 'Project A (renamed)'
  where id = 'aaaaaaaa-0000-0000-0000-000000000001' returning name)
select is((select name from p), 'Project A (renamed)', 'leader: can rename the project');
select throws_like($$ update public.projects set owner_id = '22222222-2222-2222-2222-222222222222'
                      where id = 'aaaaaaaa-0000-0000-0000-000000000001' $$,
  '%permission denied%', 'leader: cannot change the project owner (test 8)');
select is_empty($$ delete from public.projects where id = 'aaaaaaaa-0000-0000-0000-000000000001' returning id $$,
  'leader: cannot delete the project (owner only)');

-- Members (test 22): leaders remove plain members, not the owner.
select is_empty($$ delete from public.project_members
                   where project_id = 'aaaaaaaa-0000-0000-0000-000000000001'
                     and user_id = '11111111-1111-1111-1111-111111111111' returning user_id $$,
  'leader: cannot remove the owner (test 22)');
with d as (
  delete from public.project_members
  where project_id = 'aaaaaaaa-0000-0000-0000-000000000001'
    and user_id = '44444444-4444-4444-4444-444444444444' returning user_id)
select is((select count(*)::int from d), 1, 'leader: can remove a plain member (Sam)');

-- Leader 2 is the owner's second leader: another leader can't remove them.
reset role;
insert into auth.users (id, email, raw_user_meta_data) values
  ('66666666-6666-6666-6666-666666666666', 'leader2@example.test', '{"full_name": "Leader 2"}');
insert into public.project_members (project_id, user_id, role) values
  ('aaaaaaaa-0000-0000-0000-000000000001', '66666666-6666-6666-6666-666666666666', 'leader');
select pg_temp.login_as('22222222-2222-2222-2222-222222222222');   -- Leader
select is_empty($$ delete from public.project_members
                   where user_id = '66666666-6666-6666-6666-666666666666' returning user_id $$,
  'leader: cannot remove another leader (test 22)');

-- Proofs: reviewing only through review_proof.
select throws_like($$ update public.proofs_of_work set status = 'approved', reviewed_at = now() $$,
  '%permission denied%', 'leader: cannot approve a proof directly');

reset role;


-- =============================================================================
-- Owner of Project A
-- =============================================================================
select pg_temp.login_as('11111111-1111-1111-1111-111111111111');   -- Owner

-- Creating a project: owner_id always comes from auth.uid().
with p as (
  insert into public.projects (name) values ('Owner''s second project') returning owner_id)
select is((select owner_id from p), '11111111-1111-1111-1111-111111111111'::uuid,
  'owner: a new project belongs to the user who creates it, and they can read it back');
select throws_like($$ insert into public.projects (name, owner_id)
                      values ('Fake owner', '55555555-5555-5555-5555-555555555555') $$,
  '%permission denied%', 'owner: cannot create a project in someone else''s name');

-- The owner can't leave their own project, but can remove a leader.
select is_empty($$ delete from public.project_members
                   where project_id = 'aaaaaaaa-0000-0000-0000-000000000001'
                     and user_id = '11111111-1111-1111-1111-111111111111' returning user_id $$,
  'owner: cannot leave their own project');
with d as (
  delete from public.project_members
  where user_id = '66666666-6666-6666-6666-666666666666' returning user_id)
select is((select count(*)::int from d), 1, 'owner: can remove a leader');

-- Another user's project.
select is_empty($$ delete from public.projects where id = 'aaaaaaaa-0000-0000-0000-000000000002' returning id $$,
  'owner: cannot delete someone else''s project');

reset role;


-- =============================================================================
-- Member leaves Project A: they lose access at once
-- =============================================================================
select pg_temp.login_as('33333333-3333-3333-3333-333333333333');   -- Member

with d as (
  delete from public.project_members
  where project_id = 'aaaaaaaa-0000-0000-0000-000000000001'
    and user_id = '33333333-3333-3333-3333-333333333333' returning user_id)
select is((select count(*)::int from d), 1, 'leaving: a member can leave a project');
select is_empty($$ select 1 from public.projects $$,    'leaving: the project is no longer visible');
select is_empty($$ select 1 from public.tasks $$,       'leaving: its tasks are no longer visible');
select is_empty($$ select 1 from public.messages $$,    'leaving: its chat is no longer visible');
select is((select array_agg(full_name) from public.profiles), array['Member Renamed'],
  'leaving: former teammates'' profiles are no longer visible (13.1)');

reset role;


-- =============================================================================
-- Owner deletes Project A (test 23 with RLS on)
-- =============================================================================
select pg_temp.login_as('11111111-1111-1111-1111-111111111111');   -- Owner

with d as (
  delete from public.projects where id = 'aaaaaaaa-0000-0000-0000-000000000001' returning id)
select is((select count(*)::int from d), 1, 'deleting: the owner can delete their project');

reset role;
select is((select count(*)::int from public.tasks where project_id = 'aaaaaaaa-0000-0000-0000-000000000001'), 0,
  'deleting: its tasks are deleted too (checked as postgres)');
select ok(exists (select 1 from public.storage_cleanup_queue
                  where path like 'aaaaaaaa-0000-0000-0000-000000000001/%'),
  'deleting: its proof photos are queued for cleanup, even though the owner can''t write the queue');
select is((select name from public.projects where id = 'aaaaaaaa-0000-0000-0000-000000000002'), 'Project B',
  'deleting: other projects are untouched');


select * from finish();
rollback;
