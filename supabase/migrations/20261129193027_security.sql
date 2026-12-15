-- =============================================================================
-- Migration 3 of 5: security
--
-- Decides who can read and change what:
--   1. Table privileges: which columns each role may write (section 12).
--   2. Row Level Security: which rows each user may see or change (section 13).
--   3. Realtime for the chat (section 15.1).
-- Source: DATABASE_DESIGN.md sections 12, 13 and 15.1.
--
-- Two layers work together:
--   - Privileges stop writes to columns like tasks.status or projects.owner_id.
--     A blocked column gives "permission denied".
--   - RLS policies filter rows. A row the user can't see is simply not
--     returned, and an update or delete on it changes 0 rows (no error).
--
-- All writes to proofs_of_work and project_members go through the functions
-- in migration 2, which run with their own rights and check the rules.
--
-- Never edit this file after it has been pushed: write a new migration.
-- =============================================================================


-- -----------------------------------------------------------------------------
-- 1. Table privileges (section 12)
--
-- Supabase gives anon and authenticated every privilege on new tables, so we
-- remove them all and give back only what the app needs. anon (not logged in)
-- gets nothing. service_role (the server) is not changed.
-- -----------------------------------------------------------------------------

revoke all on
  public.profiles, public.projects, public.project_members,
  public.tasks, public.proofs_of_work, public.messages,
  public.storage_cleanup_queue, public.project_progress
from anon, authenticated;

-- Reading. RLS still filters the rows. storage_cleanup_queue is not readable.
grant select on
  public.profiles, public.projects, public.project_members,
  public.tasks, public.proofs_of_work, public.messages, public.project_progress
to authenticated;

-- profiles: edit your own name only. avatar_url is added when avatars are built.
grant update (full_name) on public.profiles to authenticated;

-- projects: owner_id comes from its default (auth.uid()) and can never change.
grant insert (name, description) on public.projects to authenticated;
grant update (name, description) on public.projects to authenticated;
grant delete                     on public.projects to authenticated;

-- project_members: rows are added by add_member_by_email and a trigger, and
-- roles change through set_member_role. Only delete (leave or remove) is direct.
grant delete on public.project_members to authenticated;

-- tasks: status is not writable. New tasks start as 'todo' and status only
-- changes through the workflow functions. project_id and created_by never change.
grant insert (project_id, title, description, assignee_id, priority, due_date)
  on public.tasks to authenticated;
grant update (title, description, assignee_id, priority, due_date)
  on public.tasks to authenticated;
grant delete on public.tasks to authenticated;

-- proofs_of_work: no direct writes. Use submit_proof, withdraw_proof, review_proof.

-- messages: sender_id comes from its default (auth.uid()). No edit or delete in v1.
grant insert (project_id, content) on public.messages to authenticated;


-- -----------------------------------------------------------------------------
-- 2. Row Level Security (section 13)
--
-- Once RLS is on, everything is blocked unless a policy allows it.
-- (select auth.uid()) is written in brackets so Postgres works it out once
-- per query instead of once per row.
-- -----------------------------------------------------------------------------

alter table public.profiles              enable row level security;
alter table public.projects              enable row level security;
alter table public.project_members       enable row level security;
alter table public.tasks                 enable row level security;
alter table public.proofs_of_work        enable row level security;
alter table public.messages              enable row level security;
alter table public.storage_cleanup_queue enable row level security;  -- no policies: the app can't use it


-- profiles (13.1) ---------------------------------------------------------------

create policy "Users can read their own profile and their teammates' profiles"
  on public.profiles for select to authenticated
  using (
    id = (select auth.uid())
    or public.shares_project_with(id)
  );

create policy "Users can update their own profile"
  on public.profiles for update to authenticated
  using      (id = (select auth.uid()))
  with check (id = (select auth.uid()));


-- projects (13.2) ---------------------------------------------------------------

-- The owner_id check lets the creator read the new row straight after the
-- insert, before the trigger's membership row is visible.
create policy "Members can read their projects"
  on public.projects for select to authenticated
  using (owner_id = (select auth.uid()) or public.is_project_member(id));

create policy "Logged-in users can create projects they own"
  on public.projects for insert to authenticated
  with check (owner_id = (select auth.uid()));

create policy "Leaders can edit their projects"
  on public.projects for update to authenticated
  using      (public.is_project_leader(id))
  with check (public.is_project_leader(id));

create policy "Only the owner can delete a project"
  on public.projects for delete to authenticated
  using (owner_id = (select auth.uid()));


-- project_members (13.3) --------------------------------------------------------
-- No insert or update policy on purpose (see the privileges above).

create policy "Members can see who is in their projects"
  on public.project_members for select to authenticated
  using (public.is_project_member(project_id));

create policy "Leave, or remove members you are allowed to remove"
  on public.project_members for delete to authenticated
  using (
    -- Anyone except the owner can leave.
    (user_id = (select auth.uid()) and not public.is_project_owner(project_id))
    -- The owner can remove anyone else, including leaders.
    or (public.is_project_owner(project_id) and user_id <> (select auth.uid()))
    -- Leaders can remove plain members (not other leaders, not the owner).
    or (public.is_project_leader(project_id) and role = 'member')
  );


-- tasks (13.4) ------------------------------------------------------------------
-- "Leaders can edit tasks" only covers the columns granted above, never status.

create policy "Members can read tasks in their projects"
  on public.tasks for select to authenticated
  using (public.is_project_member(project_id));

create policy "Leaders can create tasks"
  on public.tasks for insert to authenticated
  with check (public.is_project_leader(project_id));

create policy "Leaders can edit tasks"
  on public.tasks for update to authenticated
  using      (public.is_project_leader(project_id))
  with check (public.is_project_leader(project_id));

create policy "Leaders can delete tasks"
  on public.tasks for delete to authenticated
  using (public.is_project_leader(project_id));


-- proofs_of_work (13.5) ---------------------------------------------------------
-- Read only. All writes go through the functions in migration 2.

create policy "Members can read proofs in their projects"
  on public.proofs_of_work for select to authenticated
  using (
    exists (
      select 1 from public.tasks t
      where t.id = task_id
        and public.is_project_member(t.project_id)
    )
  );


-- messages (13.6) ---------------------------------------------------------------

create policy "Members can read their project chat"
  on public.messages for select to authenticated
  using (public.is_project_member(project_id));

create policy "Members can send messages as themselves"
  on public.messages for insert to authenticated
  with check (
    sender_id = (select auth.uid())
    and public.is_project_member(project_id)
  );


-- -----------------------------------------------------------------------------
-- 3. Realtime (section 15.1)
-- The chat gets live updates. Realtime follows the select policy above, so
-- users only receive messages from their own projects.
-- -----------------------------------------------------------------------------

alter publication supabase_realtime add table public.messages;
