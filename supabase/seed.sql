-- =============================================================================
-- Local test data (DATABASE_DESIGN.md 2.5)
--
-- Runs after the migrations on `supabase db reset`, on LOCAL databases only.
-- It never runs on the real Supabase project (`supabase db push` skips it).
--
-- Four accounts for testing the app by hand. They all use the password
-- below. It is not a secret: these accounts only exist on each developer's
-- own computer, and .test addresses can never receive real email.
--
--   owner@teampulse.test     Owner of "Sample Project" (leader)
--   leader@teampulse.test    Leader
--   member@teampulse.test    Member
--   outsider@teampulse.test  Not in the project
--
--   Password for all four: teampulse123
-- =============================================================================


-- Accounts. The sign-up trigger (migration 2) creates each profile from full_name.
-- The empty token columns must be '' (not null) or Supabase Auth can't log in.
insert into auth.users (
  instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
  confirmation_token, recovery_token, email_change, email_change_token_new
)
select
  '00000000-0000-0000-0000-000000000000', u.id, 'authenticated', 'authenticated', u.email,
  extensions.crypt('teampulse123', extensions.gen_salt('bf')), now(),
  '{"provider": "email", "providers": ["email"]}',
  jsonb_build_object('full_name', u.full_name), now(), now(),
  '', '', '', ''
from (values
  ('5eed0000-0000-0000-0000-000000000001'::uuid, 'owner@teampulse.test',    'Olivia Owner'),
  ('5eed0000-0000-0000-0000-000000000002'::uuid, 'leader@teampulse.test',   'Liam Leader'),
  ('5eed0000-0000-0000-0000-000000000003'::uuid, 'member@teampulse.test',   'Maya Member'),
  ('5eed0000-0000-0000-0000-000000000004'::uuid, 'outsider@teampulse.test', 'Omar Outsider')
) as u (id, email, full_name);

-- Email login identities (Supabase Auth needs one per account).
insert into auth.identities (provider_id, user_id, provider, identity_data, last_sign_in_at, created_at, updated_at)
select u.id::text, u.id, 'email',
       jsonb_build_object('sub', u.id::text, 'email', u.email, 'email_verified', true),
       now(), now(), now()
from auth.users u
where u.email like '%@teampulse.test';


-- Sample project. The project trigger makes Owner a leader automatically.
insert into public.projects (id, name, description, owner_id) values
  ('5eed0000-0000-0000-0000-0000000000a1', 'Sample Project',
   'Local test project for trying out TeamPulse.', '5eed0000-0000-0000-0000-000000000001');

insert into public.project_members (project_id, user_id, role) values
  ('5eed0000-0000-0000-0000-0000000000a1', '5eed0000-0000-0000-0000-000000000002', 'leader'),
  ('5eed0000-0000-0000-0000-0000000000a1', '5eed0000-0000-0000-0000-000000000003', 'member');

-- A few tasks. All start as 'todo' (the task rules in migration 2 require it).
insert into public.tasks (project_id, title, description, assignee_id, priority, due_date, created_by) values
  ('5eed0000-0000-0000-0000-0000000000a1', 'Survey the site',
   'Take a photo of the site entrance as proof.', '5eed0000-0000-0000-0000-000000000003',
   'high',   now() + interval '3 days', '5eed0000-0000-0000-0000-000000000002'),
  ('5eed0000-0000-0000-0000-0000000000a1', 'Write the weekly report',
   null, '5eed0000-0000-0000-0000-000000000002',
   'medium', now() + interval '7 days', '5eed0000-0000-0000-0000-000000000001'),
  ('5eed0000-0000-0000-0000-0000000000a1', 'Plan the team meeting',
   null, null,
   'low',    now() + interval '14 days', '5eed0000-0000-0000-0000-000000000001');

insert into public.messages (project_id, sender_id, content) values
  ('5eed0000-0000-0000-0000-0000000000a1', '5eed0000-0000-0000-0000-000000000001',
   'Welcome to the sample project!');
