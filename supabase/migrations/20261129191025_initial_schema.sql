-- =============================================================================
-- Migration 1 of 5: initial_schema
--
-- Creates the enums, the 7 tables (including the internal
-- storage_cleanup_queue), their constraints and indexes, and the
-- project_progress view. Source: DATABASE_DESIGN.md sections 5, 6 and 7.
--
-- Not in this file (later migrations):
--   2. functions_and_triggers: helpers, triggers, RPC and cleanup functions
--   3. security: grants, Row Level Security and policies, Realtime
--   4. storage: proof-images bucket and its policies
--   5. cleanup_schedule: pg_cron job
--
-- Until migration 3 runs, these tables have Supabase's default access and
-- no RLS. The migrations are only pushed to the real project together.
--
-- Never edit this file after it has been pushed: write a new migration.
-- =============================================================================


-- -----------------------------------------------------------------------------
-- Enums (section 5). The same values are used as Dart enums in core/models/.
-- -----------------------------------------------------------------------------

create type public.member_role   as enum ('leader', 'member');
create type public.task_status   as enum ('todo', 'in_progress', 'submitted', 'done');
create type public.task_priority as enum ('low', 'medium', 'high');
create type public.proof_status  as enum ('pending', 'approved', 'rejected');


-- -----------------------------------------------------------------------------
-- profiles (6.1): the shareable part of a user account.
-- One row per auth.users row, created by a trigger in migration 2.
-- -----------------------------------------------------------------------------

create table public.profiles (
  id          uuid primary key references auth.users (id) on delete cascade,
  full_name   text not null check (char_length(btrim(full_name)) between 1 and 100),
  avatar_url  text,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);


-- -----------------------------------------------------------------------------
-- projects (6.2): one team workspace.
-- on delete restrict: an account can't be deleted while it owns a project.
-- -----------------------------------------------------------------------------

create table public.projects (
  id          uuid primary key default gen_random_uuid(),
  name        text not null check (char_length(btrim(name)) between 1 and 100),
  description text check (char_length(description) <= 1000),
  owner_id    uuid not null default auth.uid()
              references public.profiles (id) on delete restrict,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

create index projects_owner_id_idx on public.projects (owner_id);


-- -----------------------------------------------------------------------------
-- project_members (6.3): who is in which project, and their role.
-- The two-column primary key stops duplicate memberships.
-- -----------------------------------------------------------------------------

create table public.project_members (
  project_id  uuid not null references public.projects (id) on delete cascade,
  user_id     uuid not null references public.profiles (id) on delete cascade,
  role        public.member_role not null default 'member',
  joined_at   timestamptz not null default now(),
  primary key (project_id, user_id)
);

-- The primary key already indexes project_id first.
-- This index makes "which projects am I in?" and every permission check fast.
create index project_members_user_id_idx on public.project_members (user_id);


-- -----------------------------------------------------------------------------
-- tasks (6.4): work in a project, with a required deadline.
-- "Deadline in the future" and the status workflow are triggers (migration 2).
-- -----------------------------------------------------------------------------

create table public.tasks (
  id           uuid primary key default gen_random_uuid(),
  project_id   uuid not null references public.projects (id) on delete cascade,
  title        text not null check (char_length(btrim(title)) between 1 and 200),
  description  text check (char_length(description) <= 2000),
  assignee_id  uuid references public.profiles (id) on delete set null,
  status       public.task_status   not null default 'todo',
  priority     public.task_priority not null default 'medium',
  due_date     timestamptz not null,
  created_by   uuid default auth.uid()
               references public.profiles (id) on delete set null,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),

  -- Someone must be working on a task that is in progress or submitted.
  constraint tasks_active_needs_assignee check (
    status not in ('in_progress', 'submitted') or assignee_id is not null
  )
);

create index tasks_project_status_idx on public.tasks (project_id, status);
create index tasks_assignee_due_idx   on public.tasks (assignee_id, due_date)
  where assignee_id is not null;   -- "My tasks, sorted by deadline" and reminders
create index tasks_project_due_idx    on public.tasks (project_id, due_date);
create index tasks_created_by_idx     on public.tasks (created_by);


-- -----------------------------------------------------------------------------
-- proofs_of_work (6.5): photo + GPS evidence, and the leader's review.
-- -----------------------------------------------------------------------------

create table public.proofs_of_work (
  id           uuid primary key default gen_random_uuid(),
  task_id      uuid not null references public.tasks (id) on delete cascade,
  user_id      uuid not null references public.profiles (id) on delete cascade,
  image_path   text not null unique,
  latitude     double precision not null check (latitude  between -90  and 90),
  longitude    double precision not null check (longitude between -180 and 180),
  note         text check (char_length(note) <= 500),
  captured_at  timestamptz not null,
  status       public.proof_status not null default 'pending',
  reviewed_by  uuid references public.profiles (id) on delete set null,
  reviewed_at  timestamptz,
  review_note  text check (char_length(review_note) <= 500),
  -- clock_timestamp() is the exact time of the insert (now() is the start of
  -- the transaction). The workflow guard uses this to find a task's newest
  -- proof, so two proofs must never share a time.
  created_at   timestamptz not null default clock_timestamp(),

  -- A pending proof has no review yet; a reviewed proof has a review time.
  constraint proofs_review_consistent check (
       (status = 'pending'  and reviewed_at is null and reviewed_by is null)
    or (status <> 'pending' and reviewed_at is not null)
  ),
  -- A rejection must explain why.
  constraint proofs_rejection_needs_note check (
    status <> 'rejected'
    or (review_note is not null and char_length(btrim(review_note)) > 0)
  )
);

create index proofs_task_created_idx on public.proofs_of_work (task_id, created_at desc);
create index proofs_user_id_idx      on public.proofs_of_work (user_id);
create index proofs_reviewed_by_idx  on public.proofs_of_work (reviewed_by);

-- Only one pending proof per task at a time.
create unique index proofs_one_pending_per_task
  on public.proofs_of_work (task_id)
  where status = 'pending';


-- -----------------------------------------------------------------------------
-- messages (6.6): the group chat, one per project.
-- sender_id becomes null when the sender's account is deleted.
-- -----------------------------------------------------------------------------

create table public.messages (
  id          uuid primary key default gen_random_uuid(),
  project_id  uuid not null references public.projects (id) on delete cascade,
  sender_id   uuid default auth.uid()
              references public.profiles (id) on delete set null,
  content     text not null check (char_length(btrim(content)) between 1 and 2000),
  created_at  timestamptz not null default now()
);

create index messages_project_created_idx on public.messages (project_id, created_at desc);
create index messages_sender_id_idx       on public.messages (sender_id);


-- -----------------------------------------------------------------------------
-- storage_cleanup_queue (6.7): internal list of proof photos to delete.
-- Created here (not with the storage settings) because functions in
-- migration 2 use it. The app can never read or write it (migration 3).
-- -----------------------------------------------------------------------------

create table public.storage_cleanup_queue (
  path        text primary key,
  bucket_id   text not null default 'proof-images' check (bucket_id = 'proof-images'),
  reason      text not null check (reason in ('proof_deleted', 'unused_upload')),
  queued_at   timestamptz not null default now(),
  attempts    int  not null default 0,
  last_error  text
);

create index storage_cleanup_queue_queued_idx on public.storage_cleanup_queue (queued_at);


-- -----------------------------------------------------------------------------
-- project_progress (section 7): progress calculated from tasks, never stored.
-- security_invoker: the view uses the reader's permissions, so members only
-- see their own projects once RLS is on (migration 3).
-- -----------------------------------------------------------------------------

create view public.project_progress
with (security_invoker = true)
as
select
  p.id                                                                  as project_id,
  count(t.id)                                                           as total_tasks,
  count(t.id) filter (where t.status = 'done')                          as done_tasks,
  count(t.id) filter (where t.status <> 'done' and t.due_date < now())  as overdue_tasks,
  min(t.due_date) filter (where t.status <> 'done')                     as next_due_date,
  case
    when count(t.id) = 0 then 0
    else round(100.0 * count(t.id) filter (where t.status = 'done') / count(t.id))::int
  end                                                                   as percent_done
from public.projects p
left join public.tasks t on t.project_id = p.id
group by p.id;
