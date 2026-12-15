# TeamPulse database design

Status: **Working draft v3. Migrations 1–5 are deployed to the TeamPulse cloud project. Migration 6 pauses automatic photo cleanup for the MVP (section 14.4); the cleanup Edge Function is written but not deployed.**

This document turns ARCHITECTURE.md sections 3 and 4 into a concrete Supabase (PostgreSQL) schema. **For anything about the database, this document is the reference.** ARCHITECTURE.md only summarises it.

The SQL is turned into Supabase CLI migration files one at a time (section 2). Each must pass the tests in section 17 before anyone builds on it. DATABASE_REVIEW.md records the review that led to v3.

**Contents**
1. Decisions
2. Migrations with the Supabase CLI
3. Conventions
4. Overview and relationships
5. Enums
6. Tables
7. Progress view
8. Roles
9. Helper functions
10. Triggers and data rules
11. Database functions (RPC)
12. Table privileges (which columns can be changed)
13. Row Level Security policies
14. Storage and automatic photo cleanup
15. Realtime and authentication settings
16. Index summary
17. How to test the rules
18. AI feature: AI Task Distributor
19. Change history
20. Unresolved decisions

---

## 1. Decisions

| # | Topic | Decision | Where |
|---|---|---|---|
| 1 | Deadlines | **Every task must have a deadline.** `tasks.due_date` is `not null`, and a new or changed deadline must be in the future. | 6.4, 10.3 |
| 2 | Leaders approving their own proof | **Postponed.** Temporary behaviour: **allowed**. Changing it later is a one-line change. | 11.6 |
| 3 | Project ownership transfer | **Not implemented.** | 4, 20 |
| 4 | Deleted evidence photos | **Cleaned up automatically and safely** by a queue and a scheduled Edge Function | 14 |
| 5 | Email confirmation | **Disabled.** Users can log in right after registering. | 15.2 |
| 6 | Migrations | **Supabase CLI**, with migration files in `supabase/migrations/` | 2 |
| 7 | Task status | **Only changes through the workflow.** Leaders can't set a task to `done` directly. | 10.4, 12 |
| 8 | Removing a member | Their pending proofs are withdrawn, and their unfinished tasks become unassigned `todo` tasks. | 10.5 |
| 9 | Deleting an account | The member-removal rules run **before** the profile is deleted, so the deletion can't fail halfway | 10.8 |
| 10 | Who can see profiles | **Only yourself and people who share a project with you** | 9, 13.1 |
| 11 | Cleanup job on local databases | Scheduled by a migration; it **skips quietly** until a developer sets the local Vault values | 14.6 |
| 12 | Migrations and the AI decision | Migrations start now; AI tables come later in a new migration | 18 |
| 13 | Local test accounts | `supabase/seed.sql` creates four test accounts on local databases only | 2.5 |

---

## 2. Migrations with the Supabase CLI

All database changes are made with **migration files**: numbered SQL files kept in git. Running them in order always builds the same database, on every developer's computer and on the real Supabase project.

### 2.1 Folder layout (in the repository root)

```
supabase/
├── config.jsonc                     # local Supabase settings (includes auth settings, section 15.2)
├── seed.sql                         # local-only test accounts (section 2.5); never runs on the real project
├── migrations/                      # run in this order:
│   ├── <timestamp>_initial_schema.sql          # 1. enums, all 7 tables (incl. storage_cleanup_queue), indexes, view
│   ├── <timestamp>_functions_and_triggers.sql  # 2. helpers, triggers, RPC and cleanup functions, execute grants
│   ├── <timestamp>_security.sql                # 3. table/column grants, RLS policies, Realtime
│   ├── <timestamp>_storage.sql                 # 4. bucket + storage.objects policies
│   ├── <timestamp>_cleanup_schedule.sql        # 5. pg_cron, pg_net, hourly cleanup job
│   └── <timestamp>_pause_cleanup_schedule.sql  # 6. pauses the cleanup job (deferred for the MVP)
├── functions/
│   ├── .env                         # local Edge Function secrets (git-ignored, section 14.6)
│   └── cleanup-proof-images/
│       └── index.ts                 # Edge Function (section 14.4)
└── tests/
    └── database/                    # pgTAP tests for section 17, run with `supabase test db`
```

Timestamps are added by the CLI. The order matters: SQL functions are checked when they're created, so every table they use must already exist. That's why `storage_cleanup_queue` is created in migration 1, not with the storage settings.

Until migration 3 is applied, the new tables have Supabase's default access and no RLS. That's fine on a local database, but **the migrations are only ever pushed to the real project together**, after all of them pass their tests.

### 2.2 Setup on the database owner's computer

Only the database owner needs these tools. Everyone else develops against the shared cloud project and needs only Flutter (README.md).

| Requirement | Install | Note |
|---|---|---|
| Supabase CLI | `brew install supabase/tap/supabase` | Version 3 or later. It creates `config.jsonc` (older versions used `config.toml`). |
| Docker Desktop | from docker.com | The CLI runs a local copy of Supabase (Postgres 17) in Docker |

### 2.3 Everyday commands

| Command | What it does |
|---|---|
| `supabase start` | Starts a local Supabase (database, auth, storage) in Docker |
| `supabase migration new <name>` | Creates a new empty migration file |
| `supabase db reset` | Rebuilds the local database from all migrations. Run it after every change. |
| `supabase test db` | Runs the database tests in `supabase/tests/database/` |
| `supabase db lint` | Checks the database functions for mistakes |
| `supabase link --project-ref <ref>` | Connects the folder to the real Supabase project (once) |
| `supabase db push` | Applies new migrations to the real project |
| `supabase functions deploy cleanup-proof-images --no-verify-jwt` | Deploys the cleanup Edge Function |

### 2.4 Rules

1. **Never change the real database in the Supabase dashboard** (no tables, columns or policies made by clicking). Otherwise the migrations and the real database drift apart.
2. **Never edit a migration that has already been pushed.** Write a new migration that makes the change.
3. Migrations are shared files: every new migration needs approval, like `core/` (CLAUDE.md).
4. **Only one approved person runs `supabase db push`**, after `supabase db reset` and `supabase test db` pass locally.
5. Secrets (service role key, cleanup secret) are **never** in migration files or `seed.sql`. They go in Supabase Vault and Edge Function secrets (sections 14.5 and 14.6).

### 2.5 Local test accounts (`seed.sql`)

`supabase db reset` runs `supabase/seed.sql` after the migrations, **on local databases only**. It creates four accounts for testing the app by hand:

| Account | Email | Role in the sample project |
|---|---|---|
| Owner | `owner@teampulse.test` | Owner (leader) |
| Leader | `leader@teampulse.test` | Leader |
| Member | `member@teampulse.test` | Member |
| Outsider | `outsider@teampulse.test` | Not a member |

They all use one obvious local test password, written in `seed.sql`. It isn't a secret: these accounts only exist on each developer's own computer. `.test` addresses can never receive real email. The seed file is written after migration 3, because it relies on the sign-up and project triggers. It also creates a "Sample Project" (Owner, Leader and Member) with three tasks and a chat message.

The seed rows use their own ids (starting `5eed…`), and the automatic tests use `@example.test` emails, so the tests never clash with the seed data. `supabase/functions/.env` (the local `CLEANUP_SECRET`) is listed in `supabase/.gitignore`.

---

## 3. Conventions

| Rule | Why |
|---|---|
| All app tables live in the `public` schema. | That's what the Supabase client reads by default. |
| Table and column names use `snake_case`. | PostgreSQL convention. Dart models map them to `camelCase` in `fromJson` and in their write methods. |
| The app only sends the columns it's allowed to write (section 12). Models have `fromJson` for reading, plus static `insertJson` / `updateJson` methods with only the writable columns (ARCHITECTURE.md section 3), and no "send everything" `toJson`. | Sending `id`, `status`, `owner_id`, `created_by`, `sender_id` or `created_at` is refused with "permission denied". |
| Primary keys are `uuid`, generated with `gen_random_uuid()`. | Ids can't be guessed and are safe to create anywhere. |
| All times use `timestamptz`. | Stored in UTC, shown in the phone's local time. Needed for correct deadline reminders. |
| Short text fields have length limits (`check` constraints). | Stops empty names and huge texts reaching the database. |
| Every table has Row Level Security turned on. | Without RLS, anyone with the public anon key could read everything. |
| Every new table gets an explicit `revoke` / `grant` (section 12). | Supabase gives `anon` and `authenticated` full rights on new tables by default. |
| Every foreign key has an index. | Fast joins and deletes; this also silences Supabase's "unindexed foreign key" warning. |
| `security definer` functions use `set search_path = ''`, full names (`public.tasks`), and check permissions themselves. | Supabase's recommended protection against search-path attacks and permission bypass. |
| A function that locks an **existing** proof locks it before its task (`review_proof`). `submit_proof` locks the task first, which is safe because the new proof doesn't exist yet, so nobody else can hold it. | A fixed order prevents deadlocks. |

---

## 4. Overview and relationships

```mermaid
erDiagram
    AUTH_USERS ||--|| PROFILES : "has one"
    PROFILES ||--o{ PROJECTS : "owns"
    PROJECTS ||--o{ PROJECT_MEMBERS : "has"
    PROFILES ||--o{ PROJECT_MEMBERS : "joins"
    PROJECTS ||--o{ TASKS : "contains"
    PROFILES |o--o{ TASKS : "is assigned"
    TASKS ||--o{ PROOFS_OF_WORK : "has"
    PROFILES ||--o{ PROOFS_OF_WORK : "submits"
    PROJECTS ||--o{ MESSAGES : "has chat"
    PROFILES |o--o{ MESSAGES : "sends"
    PROOFS_OF_WORK ||--o| STORAGE_CLEANUP_QUEUE : "photo queued when deleted"
```

In words:

- Every **user** (`auth.users`, managed by Supabase Auth) has exactly one **profile**.
- A **project** has one **owner** (a profile) and many **members** through `project_members`. That table is a many-to-many link: one user can be in many projects, and one project has many users. Each link stores the user's **role** in that project.
- A project contains many **tasks**. Each task has a **deadline**, and can be assigned to **one member** of the same project, or to nobody.
- A task can have many **proofs of work** over time (for example, a rejected one and then an approved one), but only **one pending** proof at a time.
- A project has one **group chat**, which is all the **messages** with that `project_id`.
- **Progress** isn't stored. The `project_progress` view calculates it from tasks.
- When a proof is deleted, its photo path goes into **`storage_cleanup_queue`**, and a scheduled job deletes the file (section 14).

**What happens when something is deleted:**

| Deleted | Effect |
|---|---|
| A project (owner only) | Its members, tasks, proofs and messages are deleted (cascade). All its proof photos are queued and deleted automatically. |
| A task (leaders) | Its proofs are deleted, and their photos are queued and deleted automatically. |
| A pending proof is withdrawn | The task goes back to `in_progress`, and the photo is queued and deleted automatically. |
| A member leaves or is removed | Their **pending** proofs in that project are withdrawn (photos cleaned up). Their **unfinished** tasks become unassigned `todo` tasks. Their **finished** tasks keep them as assignee, for history. |
| A user account (admin only) | See the admin procedure below. Blocked while they still own a project; ownership transfer isn't implemented, so the owner must delete the project first. |

**Admin procedure for deleting a user account.** The app has no "delete my account" button; this is done by an admin in the dashboard:
1. Delete any project the user owns.
2. Delete the user in Authentication → Users.
   - Trigger 10.8 first removes them from every project, which runs the member-removal rules above.
   - Then their profile is deleted.
   - Their messages stay with no sender ("Deleted user"), and finished tasks lose their assignee.
   - If they still own a project, the whole deletion is cancelled and nothing changes.

---

## 5. Enums

Enums limit a column to a fixed list of values. The same values are used as Dart `enum`s in `core/models/`, for example `in_progress` ↔ `TaskStatus.inProgress`.

```sql
create type public.member_role   as enum ('leader', 'member');
create type public.task_status   as enum ('todo', 'in_progress', 'submitted', 'done');
create type public.task_priority as enum ('low', 'medium', 'high');
create type public.proof_status  as enum ('pending', 'approved', 'rejected');
```

---

## 6. Tables

### 6.1 `profiles`

**Purpose:** the shareable part of a user account: their name and picture. Supabase Auth keeps email and password in `auth.users`, which the app can't read. `profiles` holds only what other users are allowed to see, and only people who share a project with you can see your profile (13.1).

**Relationships:** one-to-one with `auth.users` (same `id`). Referenced by projects, members, tasks, proofs and messages.

| Column | Type | Rules | Meaning |
|---|---|---|---|
| `id` | `uuid` | **PK**, FK → `auth.users.id`, on delete cascade | Same id as the login account |
| `full_name` | `text` | not null, 1–100 characters | Name shown in the app |
| `avatar_url` | `text` | nullable | Profile picture. Not used in v1, so the app can't change it yet (section 12). |
| `created_at` | `timestamptz` | not null, default `now()` | |
| `updated_at` | `timestamptz` | not null, default `now()`, set by trigger | |

```sql
create table public.profiles (
  id          uuid primary key references auth.users (id) on delete cascade,
  full_name   text not null check (char_length(btrim(full_name)) between 1 and 100),
  avatar_url  text,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);
```

Rows are created automatically when someone signs up (10.1). Nobody inserts them by hand.

### 6.2 `projects`

**Purpose:** one university project or team workspace.

**Relationships:** belongs to one owner (`profiles`). Has many members, tasks and messages.

| Column | Type | Rules | Meaning |
|---|---|---|---|
| `id` | `uuid` | **PK**, default `gen_random_uuid()` | |
| `name` | `text` | not null, 1–100 characters | |
| `description` | `text` | nullable, max 1000 characters | |
| `owner_id` | `uuid` | not null, FK → `profiles.id`, **on delete restrict**, default `auth.uid()`, can't be changed | Creator; the only person who can delete the project |
| `created_at` | `timestamptz` | not null, default `now()` | |
| `updated_at` | `timestamptz` | not null, default `now()`, set by trigger | |

```sql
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
```

`on delete restrict` stops someone's account being deleted while they still own a project, which would otherwise wipe out the whole team's work. Because **ownership transfer is not implemented**, the owner of a project is fixed for its whole life.

### 6.3 `project_members`

**Purpose:** who belongs to which project, and their role (`leader` or `member`). This one table decides almost every permission in the app.

**Relationships:** links `projects` and `profiles` (many-to-many).

| Column | Type | Rules | Meaning |
|---|---|---|---|
| `project_id` | `uuid` | **PK (part 1)**, FK → `projects.id`, on delete cascade | |
| `user_id` | `uuid` | **PK (part 2)**, FK → `profiles.id`, on delete cascade | |
| `role` | `member_role` | not null, default `'member'` | |
| `joined_at` | `timestamptz` | not null, default `now()` | |

```sql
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
```

The two-column primary key means a user can't be added to the same project twice. The owner is added automatically as `leader` (10.2), and the rules in sections 11 and 13 stop the owner from being removed or demoted.

### 6.4 `tasks`

**Purpose:** a piece of work in a project, with a **required deadline** and an optional assignee. Used for task assignment, deadlines, reminders and progress.

**Relationships:** belongs to one project. Optionally assigned to one profile, who must be a member of that project. Has many proofs.

| Column | Type | Rules | Meaning |
|---|---|---|---|
| `id` | `uuid` | **PK** | |
| `project_id` | `uuid` | not null, FK → `projects.id`, on delete cascade, can't be changed | |
| `title` | `text` | not null, 1–200 characters | |
| `description` | `text` | nullable, max 2000 characters | |
| `assignee_id` | `uuid` | nullable, FK → `profiles.id`, on delete set null | Must be a project member (10.3) |
| `status` | `task_status` | not null, default `'todo'`; **only changed by workflow functions** | |
| `priority` | `task_priority` | not null, default `'medium'` | |
| `due_date` | `timestamptz` | **not null**; must be in the future when set or changed | The deadline |
| `created_by` | `uuid` | nullable, FK → `profiles.id`, on delete set null, default `auth.uid()`, can't be changed | |
| `created_at` | `timestamptz` | not null, default `now()` | |
| `updated_at` | `timestamptz` | not null, default `now()`, set by trigger | |

```sql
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
```

- **Why "in the future" is a trigger, not a `check`:** a `check (due_date > now())` would be re-checked on every edit, so fixing a typo in an overdue task's title would fail. The trigger (10.3) only checks the deadline when it's **set or changed**.
- **Overdue** isn't stored. It's worked out when needed: `due_date < now() and status <> 'done'`.

### 6.5 `proofs_of_work`

**Purpose:** evidence that a task was done: a photo, the GPS position where it was taken, and the leader's review.

**Relationships:** belongs to one task and to the profile who submitted it. Optionally reviewed by one profile (a leader).

| Column | Type | Rules | Meaning |
|---|---|---|---|
| `id` | `uuid` | **PK** | |
| `task_id` | `uuid` | not null, FK → `tasks.id`, on delete cascade | |
| `user_id` | `uuid` | not null, FK → `profiles.id`, on delete cascade | Who submitted it; always the task's assignee at the time |
| `image_path` | `text` | not null, **unique** | Path inside the `proof-images` bucket |
| `latitude` | `double precision` | not null, between -90 and 90 | |
| `longitude` | `double precision` | not null, between -180 and 180 | |
| `note` | `text` | nullable, max 500 characters | Submitter's comment |
| `captured_at` | `timestamptz` | not null | When the photo was taken |
| `status` | `proof_status` | not null, default `'pending'` | |
| `reviewed_by` | `uuid` | nullable, FK → `profiles.id`, on delete set null | Leader who reviewed it |
| `reviewed_at` | `timestamptz` | nullable | |
| `review_note` | `text` | nullable, max 500 characters; **required when rejected** | |
| `created_at` | `timestamptz` | not null, default `clock_timestamp()` | When it was submitted. `clock_timestamp()` is the exact insert time, so two proofs never share a time; the workflow guard (10.4) relies on this to find the newest proof. |

```sql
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
  created_at   timestamptz not null default clock_timestamp(),  -- exact insert time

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
```

### 6.6 `messages`

**Purpose:** the group chat. There's one chat per project, so there's no separate "chat" table.

**Relationships:** belongs to one project. Sent by one profile, or by nobody if that account was deleted.

| Column | Type | Rules | Meaning |
|---|---|---|---|
| `id` | `uuid` | **PK** | |
| `project_id` | `uuid` | not null, FK → `projects.id`, on delete cascade | |
| `sender_id` | `uuid` | FK → `profiles.id`, on delete set null, default `auth.uid()` | Always the current user when sent (RLS) |
| `content` | `text` | not null, 1–2000 characters | |
| `created_at` | `timestamptz` | not null, default `now()` | |

```sql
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
```

### 6.7 `storage_cleanup_queue` (internal)

**Purpose:** a to-do list of proof photos that must be deleted from Storage. The app **can't** see or use this table; only the cleanup job can (section 14).

**Relationships:** none enforced. It holds the `image_path` of proofs that no longer exist, and of uploads that were never used.

| Column | Type | Rules | Meaning |
|---|---|---|---|
| `path` | `text` | **PK** | Path inside the bucket |
| `bucket_id` | `text` | not null, must be `'proof-images'` | Safety: the job can only ever delete from this bucket |
| `reason` | `text` | not null, `'proof_deleted'` or `'unused_upload'` | Why it was queued |
| `queued_at` | `timestamptz` | not null, default `now()` | |
| `attempts` | `int` | not null, default 0 | Failed delete attempts |
| `last_error` | `text` | nullable | Last error message, for debugging |

```sql
create table public.storage_cleanup_queue (
  path        text primary key,
  bucket_id   text not null default 'proof-images' check (bucket_id = 'proof-images'),
  reason      text not null check (reason in ('proof_deleted', 'unused_upload')),
  queued_at   timestamptz not null default now(),
  attempts    int  not null default 0,
  last_error  text
);

create index storage_cleanup_queue_queued_idx on public.storage_cleanup_queue (queued_at);
```

---

## 7. Progress view: `project_progress`

**Purpose:** progress tracking without storing extra data. It always matches the tasks, because it's calculated from them each time it's read.

| Column | Meaning |
|---|---|
| `project_id` | |
| `total_tasks` | All tasks in the project |
| `done_tasks` | Tasks with status `done` |
| `overdue_tasks` | Tasks past `due_date` that aren't `done` |
| `next_due_date` | Earliest deadline of a task that isn't `done` (null if none) |
| `percent_done` | 0–100, rounded; 0 when the project has no tasks |

```sql
create view public.project_progress
with (security_invoker = true)   -- uses the reader's permissions, so members only see their projects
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
```

---

## 8. Roles

There are two kinds of "role". It's important not to mix them up.

### 8.1 Database roles (Supabase built-in)

| Role | Who | Access in TeamPulse |
|---|---|---|
| `anon` | Someone using the app who isn't logged in | **Nothing.** All access is revoked (section 12). They can only sign up or log in through Supabase Auth. |
| `authenticated` | Any logged-in user | Only what the grants (section 12) **and** the RLS policies (section 13) allow |
| `service_role` | Server-side admin key | Skips RLS. **Never used in the app.** Only the cleanup Edge Function and the dashboard use it. |

### 8.2 App roles (per project)

These are stored in `project_members.role` and `projects.owner_id`. The same user can be a leader in one project and a member in another.

| App role | How it's stored | Summary |
|---|---|---|
| Owner | `projects.owner_id`, and also a `leader` row in `project_members` | Everything a leader can do, plus delete the project and change roles. Can't leave, can't be removed, can't be changed. |
| Leader | `project_members.role = 'leader'` | Manage the project, tasks and members; review proofs; reopen finished tasks |
| Member | `project_members.role = 'member'` | Start their own tasks, submit and withdraw proof, chat |
| Not a member | No `project_members` row | Sees nothing in the project |

### 8.3 Permission table

| Action | Owner | Leader | Member | How it's enforced |
|---|:-:|:-:|:-:|---|
| Create a project (and become its owner) | ✅ | ✅ | ✅ | RLS insert + trigger 10.2 |
| View the project, members, tasks, progress, proofs, photos | ✅ | ✅ | ✅ | RLS select |
| Edit project name and description | ✅ | ✅ | ❌ | RLS update + column grant |
| Delete the project | ✅ | ❌ | ❌ | RLS delete |
| Transfer ownership | ❌ | ❌ | ❌ | Not implemented |
| Add a member by email | ✅ | ✅ | ❌ | `add_member_by_email` |
| Remove a member | ✅ (anyone but themselves) | ✅ (plain members only) | ❌ | RLS delete + trigger 10.5 |
| Promote or demote a leader | ✅ | ❌ | ❌ | `set_member_role` |
| Leave the project | ❌ | ✅ | ✅ | RLS delete + trigger 10.5 |
| Create, edit or delete a task (title, description, priority, deadline) | ✅ | ✅ | ❌ | RLS + column grants + trigger 10.3 |
| Assign or reassign a task to a project member | ✅ | ✅ | ❌ | Trigger 10.3/10.4 (not while a proof waits for review, not when `done`) |
| **Change a task's status directly** | ❌ | ❌ | ❌ | `status` isn't in the update grant; trigger 10.4 |
| Start a task assigned to them | ✅ | ✅ | ✅ | `start_task` |
| Submit proof for a task assigned to them | ✅ | ✅ | ✅ | Storage policy + `submit_proof` |
| Withdraw their own pending proof | ✅ | ✅ | ✅ | `withdraw_proof` |
| Approve or reject a proof | ✅ | ✅ | ❌ | `review_proof` (own proof: temporarily allowed, 11.6) |
| Reopen a finished task | ✅ | ✅ | ❌ | `reopen_task` |
| Read and send chat messages | ✅ | ✅ | ✅ | RLS |
| Edit or delete chat messages | ❌ | ❌ | ❌ | Not in v1 |
| See the profiles (names) of people who share a project with them | ✅ | ✅ | ✅ | RLS (`shares_project_with`) |
| Edit own profile name | ✅ | ✅ | ✅ | RLS + column grant (the avatar isn't editable in v1) |
| Delete files in Storage | ❌ | ❌ | ❌ | Only the cleanup job (section 14) |

---

## 9. Helper functions

RLS policies and triggers call these small functions. The first four are `security definer` (they run with the table owner's rights), so they can read `project_members` without triggering its own RLS. Otherwise a policy on `project_members` that reads `project_members` would loop forever.

```sql
create function public.is_project_member(p_project_id uuid)
returns boolean
language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1 from public.project_members
    where project_id = p_project_id
      and user_id = (select auth.uid())
  );
$$;

create function public.is_project_leader(p_project_id uuid)
returns boolean
language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1 from public.project_members
    where project_id = p_project_id
      and user_id = (select auth.uid())
      and role = 'leader'
  );
$$;

create function public.is_project_owner(p_project_id uuid)
returns boolean
language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1 from public.projects
    where id = p_project_id
      and owner_id = (select auth.uid())
  );
$$;

-- True when the current user and p_user_id are both members of at least one
-- common project. Used by the profiles policy (13.1).
create function public.shares_project_with(p_user_id uuid)
returns boolean
language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1
    from public.project_members me
    join public.project_members them on them.project_id = me.project_id
    where me.user_id   = (select auth.uid())
      and them.user_id = p_user_id
  );
$$;

-- Reads one folder of a storage path as a uuid; returns null for invalid paths
-- instead of failing. Used by the Storage policies (section 14).
-- Path format: {project_id}/{task_id}/{user_id}/{file}.jpg
create function public.storage_path_uuid(p_name text, p_part int)
returns uuid
language plpgsql stable set search_path = ''
as $$
begin
  return (storage.foldername(p_name))[p_part]::uuid;
exception when others then
  return null;
end;
$$;
```

`(select auth.uid())` is written with `select` on purpose. Supabase recommends it because Postgres then calls `auth.uid()` once per query, not once per row.

---

## 10. Triggers and data rules

Triggers run automatically inside the database, so the app can't forget them, and they also apply inside the RPC functions.

### 10.1 Create a profile when a user signs up

The app passes the name at sign-up: `supabase.auth.signUp(email: ..., password: ..., data: {'full_name': name})`.

```sql
create function public.handle_new_user()
returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  insert into public.profiles (id, full_name)
  values (
    new.id,
    left(coalesce(nullif(btrim(new.raw_user_meta_data ->> 'full_name'), ''), 'New user'), 100)
  );
  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();
```

If no name is given, `'New user'` is used. The email is never copied into `profiles`.

### 10.2 Make the owner a leader when a project is created

```sql
create function public.handle_new_project()
returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  insert into public.project_members (project_id, user_id, role)
  values (new.id, new.owner_id, 'leader');
  return new;
end;
$$;

create trigger on_project_created
  after insert on public.projects
  for each row execute function public.handle_new_project();
```

### 10.3 Rules for new tasks

A new task must start as `todo`, have a future deadline, and be assigned only to a project member (or nobody).

```sql
create function public.guard_task_insert()
returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  if new.status <> 'todo' then
    raise exception 'A new task must start as to-do' using errcode = '23514';
  end if;

  if new.due_date <= now() then
    raise exception 'The deadline must be in the future' using errcode = '23514';
  end if;

  if new.assignee_id is not null and not exists (
       select 1 from public.project_members
       where project_id = new.project_id and user_id = new.assignee_id)
  then
    raise exception 'A task can only be assigned to a member of its project'
      using errcode = '23514';
  end if;

  return new;
end;
$$;

create trigger tasks_guard_insert
  before insert on public.tasks
  for each row execute function public.guard_task_insert();
```

### 10.4 Rules for changing tasks (the workflow guard)

This trigger is the **main protection** for task status. It runs on **every** update, whether from a leader's edit, an RPC function or another trigger. It enforces:

1. **Deadline:** a changed deadline must be in the future.
2. **Reassigning:**
   - not allowed while a proof is waiting for review;
   - a `done` task can only be unassigned (reopen it first to give it to someone else);
   - the new assignee must be a project member;
   - when an active task changes hands, it goes back to `todo`, so the new assignee starts fresh.
3. **Status** may only change along the workflow:

| From | To | Allowed when | Done by |
|---|---|---|---|
| `todo` | `in_progress` | always (the check constraint requires an assignee) | `start_task` |
| `in_progress` | `submitted` | a pending proof exists | `submit_proof` |
| `submitted` | `in_progress` | no pending proof is left | `review_proof` (reject), `withdraw_proof` |
| `submitted` | `done` | no pending proof, and the **latest proof is `approved`** | `review_proof` (approve) |
| `done` | `in_progress` / `todo` | always | `reopen_task` |
| `in_progress` / `submitted` | `todo` | the assignee changed and no pending proof is left | reassignment, member removal |

Anything else, including a leader setting `done` directly, is rejected. Leaders don't even have permission to write `status` (section 12), so this trigger is a second line of defence.

```sql
create function public.guard_task_update()
returns trigger
language plpgsql security definer set search_path = ''
as $$
declare
  v_has_pending   boolean;
  v_latest_proof  public.proof_status;
begin
  select exists (
    select 1 from public.proofs_of_work
    where task_id = new.id and status = 'pending'
  ) into v_has_pending;

  -- 1. Deadline
  if new.due_date is distinct from old.due_date and new.due_date <= now() then
    raise exception 'The deadline must be in the future' using errcode = '23514';
  end if;

  -- 2. Reassigning
  if new.assignee_id is distinct from old.assignee_id then
    if v_has_pending then
      raise exception 'A proof is waiting for review. Review it before reassigning the task.'
        using errcode = '23514';
    end if;

    if old.status = 'done' and new.assignee_id is not null then
      raise exception 'Reopen the task before reassigning it' using errcode = '23514';
    end if;

    if new.assignee_id is not null and not exists (
         select 1 from public.project_members
         where project_id = new.project_id and user_id = new.assignee_id)
    then
      raise exception 'A task can only be assigned to a member of its project'
        using errcode = '23514';
    end if;

    -- The new assignee (or nobody) starts from the beginning.
    if old.status in ('in_progress', 'submitted') then
      new.status := 'todo';
    end if;
  end if;

  -- 3. Status workflow
  if new.status is distinct from old.status then
    select status into v_latest_proof
    from public.proofs_of_work
    where task_id = new.id
    order by created_at desc
    limit 1;

    if not (
         (old.status = 'todo'        and new.status = 'in_progress')
      or (old.status = 'in_progress' and new.status = 'submitted'   and v_has_pending)
      or (old.status = 'submitted'   and new.status = 'in_progress' and not v_has_pending)
      or (old.status = 'submitted'   and new.status = 'done'
          and not v_has_pending and v_latest_proof = 'approved')
      or (old.status = 'done'        and new.status in ('todo', 'in_progress'))
      or (old.status in ('in_progress', 'submitted') and new.status = 'todo'
          and new.assignee_id is distinct from old.assignee_id and not v_has_pending)
    ) then
      raise exception 'A task cannot move from % to %', old.status, new.status
        using errcode = '23514';
    end if;
  end if;

  return new;
end;
$$;

create trigger tasks_guard_update
  before update on public.tasks
  for each row execute function public.guard_task_update();
```

Together with the `tasks_active_needs_assignee` check, the one-pending-proof index and the RPC functions, this keeps these rules true **at all times**:

| Rule | Kept true by |
|---|---|
| A task is `submitted` **only if** it has exactly one pending proof | `submit_proof`, `withdraw_proof`, `review_proof`, 10.4, 10.5 |
| A task is `done` only after its latest proof was approved | 10.4 + no `status` grant |
| `in_progress` and `submitted` tasks always have an assignee | check constraint + 10.4 |
| A pending proof always belongs to the task's current assignee | `submit_proof` + 10.4 (no reassign while pending) + 10.5 |
| An assignee is a project member when assigned | 10.3, 10.4 |

### 10.5 When a member leaves or is removed

1. Their **pending** proofs in that project are deleted. That counts as withdrawing them, and the photos are queued for cleanup (10.6).
2. Their **unfinished** tasks become unassigned. Trigger 10.4 turns `in_progress` and `submitted` tasks back into `todo`.
3. Their **finished** (`done`) tasks keep them as assignee, for history.

If the whole project is being deleted, nothing needs to be done, because everything is deleted anyway.

```sql
create function public.handle_member_removed()
returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  -- Project is being deleted: its tasks and proofs are removed by cascade.
  if not exists (select 1 from public.projects where id = old.project_id) then
    return old;
  end if;

  -- 1. Withdraw their pending proofs (must happen before step 2).
  delete from public.proofs_of_work p
   using public.tasks t
   where p.task_id   = t.id
     and t.project_id = old.project_id
     and p.user_id    = old.user_id
     and p.status     = 'pending';

  -- 2. Unassign their unfinished tasks (10.4 resets them to 'todo').
  update public.tasks
     set assignee_id = null
   where project_id  = old.project_id
     and assignee_id = old.user_id
     and status <> 'done';

  return old;
end;
$$;

create trigger on_member_removed
  after delete on public.project_members
  for each row execute function public.handle_member_removed();
```

**Example:** Sara submitted proof for "Survey site A", so the task is `submitted`. A leader removes Sara from the project. Her pending proof is withdrawn, the photo is queued for deletion, and the task becomes an unassigned `todo` task that a leader can give to someone else. Nothing is left half-finished.

**Rare timing case (accepted):** if a member is removed at the exact moment they submit a proof, the removal fails with "A proof is waiting for review". No data is damaged, and trying again works. The app shows the error message and lets the leader retry.

### 10.6 Queue the photo when a proof is deleted

Runs for every way a proof can disappear: `withdraw_proof`, member removal, task deletion and project deletion.

```sql
create function public.queue_proof_image_cleanup()
returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  insert into public.storage_cleanup_queue (path, reason)
  values (old.image_path, 'proof_deleted')
  on conflict (path) do nothing;
  return old;
end;
$$;

create trigger on_proof_deleted
  after delete on public.proofs_of_work
  for each row execute function public.queue_proof_image_cleanup();
```

### 10.7 Keep `updated_at` current

```sql
create function public.set_updated_at()
returns trigger
language plpgsql set search_path = ''
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

create trigger profiles_set_updated_at before update on public.profiles
  for each row execute function public.set_updated_at();
create trigger projects_set_updated_at before update on public.projects
  for each row execute function public.set_updated_at();
create trigger tasks_set_updated_at    before update on public.tasks
  for each row execute function public.set_updated_at();
```

### 10.8 Run the member-removal rules before an account is deleted

Deleting an account starts several automatic actions: tasks lose their assignee, proofs are deleted, and memberships are deleted. Postgres doesn't guarantee their order. If a task were unassigned while its pending proof still existed, the workflow guard (10.4) would reject the change and the whole deletion would fail.

This trigger removes the user from every project **first**. That runs the normal member-removal rules (10.5), so by the time the other actions run, nothing is pending, and their order no longer matters.

```sql
create function public.handle_profile_deleting()
returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  -- Each deleted row runs handle_member_removed (10.5).
  delete from public.project_members where user_id = old.id;
  return old;
end;
$$;

create trigger on_profile_deleting
  before delete on public.profiles
  for each row execute function public.handle_profile_deleting();
```

If the user still owns a project, `projects.owner_id` (`on delete restrict`) stops the deletion afterwards, and everything this trigger did is undone, because it all happens in one transaction.

---

## 11. Database functions (RPC)

These handle every action that changes more than one row, or that needs a status check RLS can't express. They're `security definer`, so each one **checks permissions itself** first. The workflow guard (10.4) checks their work again. The app calls them like this:

```dart
await supabase.rpc('start_task', params: {'p_task_id': taskId});
```

Errors are raised with clear messages, so the app can show them to the user directly.

### 11.1 `add_member_by_email(p_project_id, p_email)`: leaders

Finds the user by email in `auth.users`, which the app itself can't read, and adds them as a `member`. It returns the added user's id and name, so the app can show "Added Sara Ali" and the leader can check it's the right person. Adding someone who is already in the project changes nothing.

```sql
create function public.add_member_by_email(p_project_id uuid, p_email text)
returns table (added_user_id uuid, added_full_name text)
language plpgsql security definer set search_path = ''
as $$
declare
  v_user_id uuid;
begin
  if not public.is_project_leader(p_project_id) then
    raise exception 'Only project leaders can add members' using errcode = '42501';
  end if;

  select u.id into v_user_id
  from auth.users u
  where lower(u.email) = lower(btrim(p_email));

  if v_user_id is null then
    raise exception 'No TeamPulse account uses this email' using errcode = 'P0002';
  end if;

  insert into public.project_members (project_id, user_id, role)
  values (p_project_id, v_user_id, 'member')
  on conflict (project_id, user_id) do nothing;

  return query
    select p.id, p.full_name from public.profiles p where p.id = v_user_id;
end;
$$;
```

### 11.2 `set_member_role(p_project_id, p_user_id, p_role)`: owner only

```sql
create function public.set_member_role(
  p_project_id uuid, p_user_id uuid, p_role public.member_role)
returns void
language plpgsql security definer set search_path = ''
as $$
begin
  if not public.is_project_owner(p_project_id) then
    raise exception 'Only the project owner can change roles' using errcode = '42501';
  end if;

  if p_user_id = (select owner_id from public.projects where id = p_project_id) then
    raise exception 'The project owner always stays a leader' using errcode = '42501';
  end if;

  update public.project_members
     set role = p_role
   where project_id = p_project_id and user_id = p_user_id;

  if not found then
    raise exception 'This user is not a member of the project' using errcode = 'P0002';
  end if;
end;
$$;
```

### 11.3 `start_task(p_task_id)`: the assignee

```sql
create function public.start_task(p_task_id uuid)
returns void
language plpgsql security definer set search_path = ''
as $$
begin
  update public.tasks
     set status = 'in_progress'
   where id = p_task_id
     and assignee_id = (select auth.uid())
     and status = 'todo';

  if not found then
    raise exception 'You can only start a to-do task that is assigned to you'
      using errcode = '42501';
  end if;
end;
$$;
```

### 11.4 `submit_proof(...)`: the assignee

Called **after** the photo has been uploaded to Storage (14.3). It checks the task, the uploader and the photo; saves the proof; and moves the task to `submitted`, all in one transaction. It returns the new proof's id.

```sql
create function public.submit_proof(
  p_task_id     uuid,
  p_image_path  text,
  p_latitude    double precision,
  p_longitude   double precision,
  p_captured_at timestamptz,
  p_note        text default null)
returns uuid
language plpgsql security definer set search_path = ''
as $$
declare
  v_task     public.tasks;
  v_proof_id uuid;
begin
  -- Lock the task so two submissions can't happen at the same time.
  select * into v_task from public.tasks where id = p_task_id for update;

  if not found or v_task.assignee_id is distinct from (select auth.uid()) then
    raise exception 'You can only submit proof for tasks assigned to you'
      using errcode = '42501';
  end if;

  if v_task.status <> 'in_progress' then
    raise exception 'Proof can only be submitted for a task that is in progress'
      using errcode = '23514';
  end if;

  -- The photo must be in this task's folder, uploaded by this user, recently,
  -- and not waiting to be deleted.
  if p_image_path not like
       v_task.project_id::text || '/' || v_task.id::text || '/' || (select auth.uid())::text || '/%'
     or not exists (
       select 1 from storage.objects o
       where o.bucket_id = 'proof-images'
         and o.name = p_image_path
         and o.created_at > now() - interval '12 hours')
     or exists (
       select 1 from public.storage_cleanup_queue q where q.path = p_image_path)
  then
    raise exception 'The photo is missing, too old, or does not belong to this task. Please take it again.'
      using errcode = '23514';
  end if;

  if p_captured_at > now() + interval '5 minutes' then
    raise exception 'The photo time is in the future' using errcode = '23514';
  end if;

  insert into public.proofs_of_work
    (task_id, user_id, image_path, latitude, longitude, captured_at, note)
  values
    (p_task_id, (select auth.uid()), p_image_path, p_latitude, p_longitude,
     p_captured_at, nullif(btrim(p_note), ''))
  returning id into v_proof_id;

  update public.tasks set status = 'submitted' where id = p_task_id;

  return v_proof_id;
end;
$$;
```

The "uploaded in the last 12 hours" rule matters for cleanup. Unused uploads are only deleted after **24 hours** (14.2), so a photo can never be submitted and deleted at the same time.

### 11.5 `withdraw_proof(p_proof_id)`: the submitter, while pending

Deletes the pending proof **and** moves the task back to `in_progress` in one step. The photo is deleted automatically later (10.6), so the app doesn't need to delete it.

```sql
create function public.withdraw_proof(p_proof_id uuid)
returns void
language plpgsql security definer set search_path = ''
as $$
declare
  v_task_id uuid;
begin
  delete from public.proofs_of_work
   where id = p_proof_id
     and user_id = (select auth.uid())
     and status = 'pending'
  returning task_id into v_task_id;

  if not found then
    raise exception 'You can only withdraw your own pending proof' using errcode = '42501';
  end if;

  update public.tasks
     set status = 'in_progress'
   where id = v_task_id and status = 'submitted';
end;
$$;
```

### 11.6 `review_proof(p_proof_id, p_approve, p_note)`: leaders

This is the **only way** a task can become `done`.

> **Temporary behaviour (decision postponed):** a leader **may approve or reject their own proof.** That keeps one-leader projects from getting stuck. If the team later decides to forbid it, uncomment the marked check below in a new migration. No table changes are needed.

```sql
create function public.review_proof(
  p_proof_id uuid, p_approve boolean, p_note text default null)
returns void
language plpgsql security definer set search_path = ''
as $$
declare
  v_proof      public.proofs_of_work;
  v_project_id uuid;
begin
  -- Lock order: proof first, then task (same as everywhere else).
  select * into v_proof from public.proofs_of_work where id = p_proof_id for update;
  if not found then
    raise exception 'Proof not found' using errcode = 'P0002';
  end if;

  select project_id into v_project_id
  from public.tasks where id = v_proof.task_id for update;

  if not public.is_project_leader(v_project_id) then
    raise exception 'Only project leaders can review proofs' using errcode = '42501';
  end if;

  -- POSTPONED DECISION: uncomment to stop leaders reviewing their own proof.
  -- if v_proof.user_id = (select auth.uid()) then
  --   raise exception 'You cannot review your own proof' using errcode = '42501';
  -- end if;

  if v_proof.status <> 'pending' then
    raise exception 'This proof has already been reviewed' using errcode = '23514';
  end if;

  if not p_approve and nullif(btrim(p_note), '') is null then
    raise exception 'Please explain why the proof was rejected' using errcode = '23514';
  end if;

  update public.proofs_of_work
     set status      = case when p_approve then 'approved'::public.proof_status
                            else 'rejected'::public.proof_status end,
         reviewed_by = (select auth.uid()),
         reviewed_at = now(),
         review_note = nullif(btrim(p_note), '')
   where id = p_proof_id;

  update public.tasks
     set status = case when p_approve then 'done'::public.task_status
                       else 'in_progress'::public.task_status end
   where id = v_proof.task_id;
end;
$$;
```

### 11.7 `reopen_task(p_task_id)`: leaders

Moves a `done` task back to work, for example when more is needed:
- If the assignee is still a project member, the task goes to `in_progress` with them.
- If the assignee has left, the task becomes an unassigned `todo` task.

Earlier proofs stay as history. The task needs a new approved proof to become `done` again.

```sql
create function public.reopen_task(p_task_id uuid)
returns void
language plpgsql security definer set search_path = ''
as $$
declare
  v_task         public.tasks;
  v_still_member boolean;
begin
  select * into v_task from public.tasks where id = p_task_id for update;

  if not found or not public.is_project_leader(v_task.project_id) then
    raise exception 'Only project leaders can reopen tasks' using errcode = '42501';
  end if;

  if v_task.status <> 'done' then
    raise exception 'Only finished tasks can be reopened' using errcode = '23514';
  end if;

  select exists (
    select 1 from public.project_members
    where project_id = v_task.project_id and user_id = v_task.assignee_id
  ) into v_still_member;

  update public.tasks
     set assignee_id = case when v_still_member then assignee_id end,
         status      = case when v_still_member then 'in_progress'::public.task_status
                            else 'todo'::public.task_status end
   where id = p_task_id;
end;
$$;
```

### 11.8 Cleanup functions (server only)

Only the cleanup Edge Function uses these (section 14). They're **not** callable from the app.

```sql
-- Queues unused uploads older than 24 hours, then hands out a batch of paths
-- that are safe to delete (not used by any proof).
create function public.claim_proof_images_for_cleanup(p_limit int default 100)
returns setof text
language plpgsql security definer set search_path = ''
as $$
begin
  -- 1. Find uploads that no proof ever used (for example, the app crashed
  --    between uploading and calling submit_proof).
  insert into public.storage_cleanup_queue (path, reason)
  select o.name, 'unused_upload'
  from storage.objects o
  where o.bucket_id = 'proof-images'
    and o.created_at < now() - interval '24 hours'
    and not exists (select 1 from public.proofs_of_work p where p.image_path = o.name)
  on conflict (path) do nothing;

  -- 2. Safety: never delete a file that a proof uses.
  delete from public.storage_cleanup_queue q
  where exists (select 1 from public.proofs_of_work p where p.image_path = q.path);

  -- 3. Hand out a batch, oldest first, skipping ones that keep failing.
  return query
    select q.path
    from public.storage_cleanup_queue q
    where q.attempts < 10
    order by q.queued_at
    limit p_limit;
end;
$$;

-- Remove successfully deleted paths from the queue.
create function public.complete_proof_image_cleanup(p_paths text[])
returns void
language sql security definer set search_path = ''
as $$
  delete from public.storage_cleanup_queue where path = any (p_paths);
$$;

-- Record a failed attempt; after 10 failures the path is skipped and needs a human look.
create function public.fail_proof_image_cleanup(p_paths text[], p_error text)
returns void
language sql security definer set search_path = ''
as $$
  update public.storage_cleanup_queue
     set attempts = attempts + 1,
         last_error = left(p_error, 1000)
   where path = any (p_paths);
$$;
```

### 11.9 Who can call the functions

By default, PostgreSQL lets **everyone** (including `anon`) call new functions. We change that:

```sql
-- App RPC functions: logged-in users only (each function also checks permissions itself).
revoke execute on function
  public.add_member_by_email(uuid, text),
  public.set_member_role(uuid, uuid, public.member_role),
  public.start_task(uuid),
  public.submit_proof(uuid, text, double precision, double precision, timestamptz, text),
  public.withdraw_proof(uuid),
  public.review_proof(uuid, boolean, text),
  public.reopen_task(uuid)
from public, anon;

grant execute on function
  public.add_member_by_email(uuid, text),
  public.set_member_role(uuid, uuid, public.member_role),
  public.start_task(uuid),
  public.submit_proof(uuid, text, double precision, double precision, timestamptz, text),
  public.withdraw_proof(uuid),
  public.review_proof(uuid, boolean, text),
  public.reopen_task(uuid)
to authenticated;

-- Helper functions: needed by RLS policies, which run as the logged-in user.
revoke execute on function
  public.is_project_member(uuid),
  public.is_project_leader(uuid),
  public.is_project_owner(uuid),
  public.shares_project_with(uuid),
  public.storage_path_uuid(text, int)
from public, anon;

grant execute on function
  public.is_project_member(uuid),
  public.is_project_leader(uuid),
  public.is_project_owner(uuid),
  public.shares_project_with(uuid),
  public.storage_path_uuid(text, int)
to authenticated;

-- Cleanup functions: the server (service_role) only.
revoke execute on function
  public.claim_proof_images_for_cleanup(int),
  public.complete_proof_image_cleanup(text[]),
  public.fail_proof_image_cleanup(text[], text)
from public, anon, authenticated;

grant execute on function
  public.claim_proof_images_for_cleanup(int),
  public.complete_proof_image_cleanup(text[]),
  public.fail_proof_image_cleanup(text[], text)
to service_role;

-- Trigger functions: nobody calls these directly.
revoke execute on function
  public.handle_new_user(),
  public.handle_new_project(),
  public.guard_task_insert(),
  public.guard_task_update(),
  public.handle_member_removed(),
  public.queue_proof_image_cleanup(),
  public.set_updated_at(),
  public.handle_profile_deleting()
from public, anon, authenticated;
```

---

## 12. Table privileges (which columns can be changed)

RLS decides **which rows** a user can touch. It can't decide **which columns** they can change. For example, a leader may edit a task's title but must never write its `status`. PostgreSQL **column privileges** handle that.

Supabase gives every privilege to `anon` and `authenticated` on new tables by default, so we first remove them and then give back only what's needed:

```sql
revoke all on
  public.profiles, public.projects, public.project_members,
  public.tasks, public.proofs_of_work, public.messages,
  public.storage_cleanup_queue, public.project_progress
from anon, authenticated;

-- Reading (RLS still filters the rows). storage_cleanup_queue is not readable.
grant select on
  public.profiles, public.projects, public.project_members,
  public.tasks, public.proofs_of_work, public.messages, public.project_progress
to authenticated;

-- profiles: edit your own name only. avatar_url is added here when avatars are built,
-- so nobody can point it at an arbitrary web address before then.
grant update (full_name) on public.profiles to authenticated;

-- projects: owner_id comes from its default (auth.uid()) and can never be changed.
grant insert (name, description) on public.projects to authenticated;
grant update (name, description) on public.projects to authenticated;
grant delete                     on public.projects to authenticated;

-- project_members: rows are added by add_member_by_email and the trigger,
-- roles are changed by set_member_role, so only delete is granted (to leave or remove).
grant delete on public.project_members to authenticated;

-- tasks: `status` is NOT writable by anyone. New tasks start as 'todo', and
-- status only changes through the workflow functions (section 11).
-- project_id and created_by can never be changed.
grant insert (project_id, title, description, assignee_id, priority, due_date)
  on public.tasks to authenticated;
grant update (title, description, assignee_id, priority, due_date)
  on public.tasks to authenticated;
grant delete on public.tasks to authenticated;

-- proofs_of_work: no direct writes at all; use submit_proof, withdraw_proof and review_proof.

-- messages: sender_id comes from its default (auth.uid()); no edit or delete in v1.
grant insert (project_id, content) on public.messages to authenticated;
```

If the app tries to write a column it isn't allowed to, Supabase returns a "permission denied" error. That's the protection working, not a bug. For example, `supabase.from('tasks').update({'status': 'done'})` always fails.

---

## 13. Row Level Security policies

```sql
alter table public.profiles              enable row level security;
alter table public.projects              enable row level security;
alter table public.project_members       enable row level security;
alter table public.tasks                 enable row level security;
alter table public.proofs_of_work        enable row level security;
alter table public.messages              enable row level security;
alter table public.storage_cleanup_queue enable row level security;  -- no policies: app can't use it
```

With RLS turned on, **everything is blocked unless a policy allows it.** All policies below apply only to the `authenticated` role.

### 13.1 `profiles`

```sql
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
```

**Effect:** a stranger who registers can't list other users' names. `add_member_by_email` still returns the added person's name, because it runs with its own rights.

**Former members:** once someone leaves a project, the remaining members can no longer read their profile, unless they share another project. The app must handle a missing profile: show **"Former member"** for old chat messages and proofs, and **"Deleted user"** when `sender_id` is null.

### 13.2 `projects`

```sql
create policy "Members can read their projects"
  on public.projects for select to authenticated
  using (owner_id = (select auth.uid()) or public.is_project_member(id));
  -- owner_id check: lets the creator read the new row straight after insert,
  -- before the trigger's membership row is visible.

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
```

### 13.3 `project_members`

```sql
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
```

There's no insert or update policy on purpose. Rows are only added by the trigger and `add_member_by_email`, and roles only change through `set_member_role`. The owner is always a `leader`, so the "plain members" rule can't remove them.

### 13.4 `tasks`

```sql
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
```

"Leaders can edit tasks" only covers the columns in section 12, so never `status`. Members change status only through `start_task`, `submit_proof` and `withdraw_proof`.

### 13.5 `proofs_of_work`

```sql
create policy "Members can read proofs in their projects"
  on public.proofs_of_work for select to authenticated
  using (
    exists (
      select 1 from public.tasks t
      where t.id = task_id
        and public.is_project_member(t.project_id)
    )
  );
```

All writes go through the RPC functions (section 11).

### 13.6 `messages`

```sql
create policy "Members can read their project chat"
  on public.messages for select to authenticated
  using (public.is_project_member(project_id));

create policy "Members can send messages as themselves"
  on public.messages for insert to authenticated
  with check (
    sender_id = (select auth.uid())
    and public.is_project_member(project_id)
  );
```

### 13.7 Summary

| Table | Select | Insert | Update | Delete |
|---|---|---|---|---|
| `profiles` | yourself and people sharing a project with you | trigger | own row (name only) | account deletion only (10.8) |
| `projects` | members (and owner) | anyone logged in, as owner | leaders (name, description) | owner |
| `project_members` | members | trigger / `add_member_by_email` | `set_member_role` | leave yourself (not owner); owner removes anyone; leaders remove members |
| `tasks` | members | leaders (always `todo`, future deadline) | leaders, but **not `status`**; status via RPC only | leaders |
| `proofs_of_work` | members | `submit_proof` | `review_proof` | `withdraw_proof`, member removal, cascades |
| `messages` | members | members, as themselves | ❌ | ❌ |
| `storage_cleanup_queue` | ❌ | triggers / cleanup functions | cleanup functions | cleanup functions |
| `project_progress` (view) | follows `projects` / `tasks` | – | – | – |

---

## 14. Storage and automatic photo cleanup

### 14.1 Bucket

| Setting | Value | Why |
|---|---|---|
| Name / id | `proof-images` | |
| Public | **No** | Photos can only be seen by project members, through signed URLs |
| Max file size | **5 MB** | Enough for a compressed phone photo. The app should use `image_picker` with `imageQuality: 80` and `maxWidth: 1920`. |
| Allowed types | `image/jpeg`, `image/png`, `image/webp` | Stops other kinds of files being uploaded |

```sql
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('proof-images', 'proof-images', false, 5242880,
        array['image/jpeg', 'image/png', 'image/webp']);
```

**File path:**

```
{project_id}/{task_id}/{user_id}/{timestamp}.jpg
   folder 1     folder 2  folder 3
```

The policies read these folders to decide who may do what, so **the app must always use this exact format**. Only `StorageService` builds the path.

### 14.2 Policies on `storage.objects`

```sql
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
```

- **No update policy.** Photos can't be replaced, so the app must upload with `upsert: false`.
- **No delete policy.** Users can't delete photos at all. Only the cleanup job does, which means evidence can't be removed by hand.
- **Viewing:** the app calls `createSignedUrl(path, 3600)` for a link that works for one hour.

### 14.3 Upload and submit order (app side)

1. Take the photo and read the GPS position.
2. Upload it to `proof-images` at the correct path.
3. Call `submit_proof(...)` with that path, within 12 hours of uploading.
4. If step 3 fails, just show the error. The unused photo is listed for cleanup after 24 hours. (Automatic cleanup is paused for the MVP, so the file stays in Storage for now.)

### 14.4 How automatic cleanup works

> **Deferred for the MVP (migration 6).** The hourly job is **paused**, and the Edge Function isn't deployed. Everything else stays as described here: deleted proofs and unused uploads are still added to `storage_cleanup_queue`, and `submit_proof` still refuses queued photos. Their files simply stay in Storage. To turn cleanup back on, deploy the Edge Function, then add a new migration that sets the job back to `active := true`. The Vault values and the `CLEANUP_SECRET` Edge Function secret are already set on the cloud project.

Supabase doesn't allow deleting Storage files with SQL; it has to go through the **Storage API**. So cleanup has two parts:

```
 proof deleted ──► trigger 10.6 ──► storage_cleanup_queue ◄── unused uploads older than 24 h
                                             │
             Supabase Cron, every hour ──► Edge Function "cleanup-proof-images"
                                             │  1. claim_proof_images_for_cleanup(100)
                                             │  2. Storage API: remove(paths)
                                             │  3. complete_… (success) or fail_… (error)
                                             ▼
                                   files deleted, queue emptied
```

**Edge Function `supabase/functions/cleanup-proof-images/index.ts`** (TypeScript, runs on Supabase's servers):

1. Rejects the request unless the `Authorization` header matches the secret `CLEANUP_SECRET`. The comparison is **constant-time** (it always checks every character), so response times can't reveal how much of a guess was right.
2. Creates an admin Supabase client with `SUPABASE_SERVICE_ROLE_KEY`, which Edge Functions get automatically. This key never leaves the server.
3. Calls `claim_proof_images_for_cleanup(100)`.
4. Calls `storage.from('proof-images').remove(paths)`. A file that's already gone counts as success.
5. Calls `complete_proof_image_cleanup(paths)` on success, or `fail_proof_image_cleanup(paths, error)` on failure.
6. Repeats until the batch is empty or 30 seconds have passed.

**Schedule** (migration 5, `cleanup_schedule`; uses the `pg_cron` and `pg_net` extensions, installed the way Supabase recommends):

```sql
create extension if not exists pg_cron with schema pg_catalog;
create extension if not exists pg_net  with schema extensions;

select cron.schedule(
  'cleanup-proof-images',
  '15 * * * *',   -- every hour at :15
  $$
  select net.http_post(
    url     := (select decrypted_secret from vault.decrypted_secrets where name = 'project_url')
               || '/functions/v1/cleanup-proof-images',
    headers := jsonb_build_object(
      'Content-Type',  'application/json',
      'Authorization', 'Bearer ' || (select decrypted_secret from vault.decrypted_secrets
                                     where name = 'cleanup_secret')
    ),
    body    := '{}'::jsonb
  )
  -- Skip quietly until both Vault values exist (for example on a fresh local database).
  where exists (select 1 from vault.decrypted_secrets where name = 'project_url')
    and exists (select 1 from vault.decrypted_secrets where name = 'cleanup_secret');
  $$
);
```

### 14.5 Why the cleanup is safe

| Risk | Protection |
|---|---|
| Deleting a photo that's still evidence | Only paths of **deleted** proofs, or uploads **no proof ever used**, are queued. Before every batch, any path a proof uses is removed from the queue (11.8 step 2). |
| A photo being submitted while it's deleted | `submit_proof` refuses photos older than 12 hours or already in the queue. Unused uploads are only queued after 24 hours. |
| Deleting from the wrong bucket | The queue only accepts `bucket_id = 'proof-images'`, and the function only calls `remove` on that bucket. |
| Someone else triggering cleanup | The Edge Function needs `CLEANUP_SECRET`; the cleanup SQL functions can only be run by `service_role`; the queue table is hidden from the app. |
| A file that can't be deleted blocking the queue | Failures are counted. After 10 attempts the path is skipped and keeps its `last_error` for a human to check. |
| Approved or rejected evidence vanishing | Users can't delete proofs or files. Evidence only goes when a leader deletes the task or the owner deletes the project, which is intended. |
| Many unused uploads (accepted) | An assignee can upload many 5 MB photos to their own `in_progress` task folder. Unused ones are deleted after 24 hours. Accepted for v1. |

**Secrets to set once per Supabase project (never in git):**
- In **Vault:** `project_url` (the project's URL) and `cleanup_secret` (a long random string).
- In **Edge Function secrets:** `CLEANUP_SECRET` (the same random string).

### 14.6 Running the cleanup job on a local database

Until the Vault values exist, the hourly job does nothing (see the `where exists` check above). A developer who wants to test cleanup locally does this:

1. In the local Studio (http://127.0.0.1:54323) → SQL Editor, run this once. `kong` is the Supabase API's address **inside Docker**; `127.0.0.1` doesn't work from inside the database container.
   ```sql
   select vault.create_secret('http://kong:8000', 'project_url');
   select vault.create_secret('<your own random string>', 'cleanup_secret');
   ```
2. Put the same random string in `supabase/functions/.env` as `CLEANUP_SECRET=...`. That file is git-ignored.
3. Repeat step 1 after every `supabase db reset`, because a reset empties Vault.

The random string is a local-only value, but it's still never committed.

---

## 15. Realtime and authentication settings

### 15.1 Realtime

Chat needs live updates, so `messages` is added to Supabase's realtime publication. Realtime also follows the RLS select policy, so users only receive messages from their own projects.

```sql
alter publication supabase_realtime add table public.messages;
```

No other table needs Realtime in v1.

### 15.2 Email confirmation: disabled

Users can log in immediately after registering, without clicking a link in an email.

| Where | Setting |
|---|---|
| Local (`supabase/config.jsonc`) | `"auth"` → `"email"` → `"enable_confirmations": false` (already set) |
| Real project | Dashboard → Authentication → Sign In / Providers → Email → turn **off** "Confirm email". (Or push `config.jsonc` with the CLI, if the team uses `supabase config push`.) |

**Effect on the app:** `signUp` returns a logged-in session straight away, so the register screen can go directly to the home screen.

**Accepted risk:** without confirmation, someone could register with an email address that isn't theirs. Then a leader adding that address with `add_member_by_email` would add the wrong person. To reduce this, `add_member_by_email` returns the added person's **name**, and the app should show it ("Added: Sara Ali") so the leader can remove them if it's wrong.

---

## 16. Index summary

| Index | Table | Used for |
|---|---|---|
| PK `id` | most tables | Finding one row |
| PK `(project_id, user_id)` | `project_members` | Member lists; one membership per user per project |
| `project_members_user_id_idx` | `project_members` | "My projects"; every permission check |
| `projects_owner_id_idx` | `projects` | Owner lookups; foreign key |
| `tasks_project_status_idx` | `tasks` | Project task lists; progress view |
| `tasks_assignee_due_idx` (partial) | `tasks` | "My tasks" sorted by deadline; reminder scheduling; member removal |
| `tasks_project_due_idx` | `tasks` | Project deadlines; overdue count; next deadline |
| `tasks_created_by_idx` | `tasks` | Foreign key |
| `proofs_task_created_idx` | `proofs_of_work` | Proof history per task; "latest proof" check |
| `proofs_one_pending_per_task` (unique, partial) | `proofs_of_work` | Rule: one pending proof per task |
| unique `image_path` | `proofs_of_work` | One photo belongs to one proof; cleanup safety check |
| `proofs_user_id_idx`, `proofs_reviewed_by_idx` | `proofs_of_work` | Foreign keys; member removal |
| `messages_project_created_idx` | `messages` | Loading chat newest-first |
| `messages_sender_id_idx` | `messages` | Foreign key |
| PK `path`, `storage_cleanup_queue_queued_idx` | `storage_cleanup_queue` | No duplicates; oldest-first batches |

---

## 17. How to test the rules

Use four test accounts: **Owner**, **Leader**, **Member** and **Outsider** (not in the project). There are two kinds of test:

- **Automatic (pgTAP):** files in `supabase/tests/database/`, run with `supabase test db` on the **local** database before every push. They pretend to be a user by setting the `authenticated` role and a user id inside a transaction, and undo everything at the end. Every test below except 1, 11 and 24 is automatic, plus a schema test per migration (for example `01_initial_schema.test.sql`).
- **Manual checklist:** tests **1** (needs Supabase Auth), **11** (needs the Storage API) and **24** (needs the Edge Function). The database parts of these (the sign-up trigger, the Storage policies and the cleanup functions) are still tested automatically; the manual checks are for the parts outside the database.

| # | Test | Expected |
|---|---|---|
| 1 | *(manual)* Sign up with `full_name` | A `profiles` row with that name; logged in immediately (no email confirmation) |
| 2 | Owner creates a project | Project created; owner appears in `project_members` as `leader` |
| 3 | Outsider reads the project, tasks, chat or photos | Nothing returned |
| 4 | Leader adds Member by email; adds an unknown email | Returns Member's name; "No TeamPulse account uses this email" |
| 5 | Leader creates a task with no deadline; with a past deadline | Both rejected |
| 6 | Member tries to create or edit a task | Blocked |
| 7 | Leader assigns a task to Outsider | "A task can only be assigned to a member of its project" |
| 8 | Leader tries to change `owner_id`, `project_id` or `status` | Permission denied |
| 9 | **Leader updates a task straight to `done`** | Permission denied (and blocked by the trigger even with full rights) |
| 10 | Member starts their task; tries to start someone else's | Works; blocked |
| 11 | *(manual)* Member uploads a photo to another user's folder | Blocked |
| 12 | Member submits proof; tries a second one | Task becomes `submitted`; second blocked |
| 13 | Member submits a photo uploaded more than 12 hours ago | Rejected |
| 14 | Leader tries to reassign a `submitted` task | "A proof is waiting for review…" |
| 15 | Member tries to approve their own proof | Blocked |
| 16 | Leader approves their own proof | **Allowed** (temporary behaviour, 11.6) |
| 17 | Leader rejects without a note; with a note | Error; task goes back to `in_progress` |
| 18 | Leader approves | Proof `approved`, task `done`, progress view updates |
| 19 | Leader reopens a `done` task | Back to `in_progress` with the same assignee |
| 20 | Member withdraws a pending proof | Proof gone, task `in_progress`, path in `storage_cleanup_queue` |
| 21 | **Leader removes Member who has a `submitted` task** | Pending proof deleted and queued; task becomes unassigned `todo`; their `done` tasks keep them |
| 22 | Leader removes the owner or another leader | Blocked |
| 23 | Owner deletes the project | Everything deleted; all photo paths queued |
| 24 | *(manual)* Run the cleanup function | Queued files deleted from Storage; queue empty; files used by proofs untouched |
| 25 | A user calls `claim_proof_images_for_cleanup` or reads `storage_cleanup_queue` | Permission denied |
| 26 | Member sends a chat message with another `sender_id` | Blocked |
| 27 | Not logged in (`anon`) reads any table | Nothing returned / permission denied |
| 28 | Outsider reads the profiles of project members; Member reads Leader's profile | Nothing returned; works |
| 29 | Admin deletes the account of a member who has a `submitted` task | Deletion works; pending proof deleted and queued; task becomes unassigned `todo` |
| 30 | Admin deletes the account of someone who still owns a project | Blocked; nothing changes |
| 31 | User tries to change their own `avatar_url` | Permission denied |

---

## 18. AI feature: AI Task Distributor

**Decided (1 December 2026):** the AI feature is an **AI Task Distributor**. It suggests who should do each unassigned task, based on members' workload and the tasks' priorities and deadlines. **The leader approves each suggestion before it's applied.** The full design is in ARCHITECTURE.md section 6. Not built yet.

**No database changes are needed for the MVP:**
- An Edge Function (`ai-task-distributor`) reads `tasks` and `project_members` **with the leader's own permissions**, so the existing Row Level Security applies.
- Approved suggestions are applied as normal task updates of `assignee_id`. The existing rules still hold: only leaders can assign, only to project members, and not while a proof waits for review (sections 10.3, 10.4 and 12).
- The AI never writes to the database.

The AI key will **only** live in Edge Function secrets, never in the app or in the database.

**Only if the team decides it's needed:** a small table to count AI requests per project for a daily limit. That would be a new migration made by the database owner.

---

## 19. Change history

### Changes in v3

These come from DATABASE_REVIEW.md, whose five decisions were approved.

| # | Change | Why |
|---|---|---|
| 1 | New trigger `handle_profile_deleting` (10.8); the admin procedure in section 4 is simpler | Account deletion could fail, depending on the order of the automatic deletes |
| 2 | Profiles are readable only by yourself and people who share a project (new helper `shares_project_with`, policy 13.1) | Anyone who registered could list every user's name |
| 3 | The cleanup job has its own migration and skips quietly until the Vault values exist; local setup steps added (14.6) | The job would fail on local databases |
| 4 | Five migration files in a fixed order; `storage_cleanup_queue` moved into migration 1 (2.1) | Functions created in migration 2 use that table |
| 5 | Tests split into automatic and manual; tests 28–31 added (section 17) | Three tests need Auth, Storage or the Edge Function |
| 6 | Local test accounts in `seed.sql` (2.5) | Easier manual testing |
| 7 | `avatar_url` removed from the profile update grant (section 12) | Not used in v1, and it could hold any web address |
| 8 | `pg_cron` and `pg_net` installed into the schemas Supabase recommends (14.4) | Supabase's documented setup |
| 9 | The Edge Function compares the secret in constant time (14.4) | Response times can't leak the secret |
| 10 | Lock-order rule reworded (section 3); the rare remove-while-submitting failure and the many-uploads risk documented as accepted (10.5, 14.5) | Accuracy |
| 11 | `config.toml` → `config.jsonc`; the CLI and Docker are now installed (2.1, 2.2, 15.2) | Supabase CLI 3 uses JSONC |
| 12 | Migrations go ahead before the AI decision (section 18) | Approved decision |
| 13 | `proofs_of_work.created_at` defaults to `clock_timestamp()` instead of `now()` (6.5) | Found while testing migration 2: `now()` is the same for a whole transaction, so the workflow guard couldn't tell which proof was newest |

### Changes in v2

| # | Change | Why |
|---|---|---|
| 1 | `tasks.due_date` is `not null`; deadlines must be in the future when set or changed | Decision 1 |
| 2 | `status` removed from the leaders' update grant; new workflow guard trigger (10.4); `done` requires an approved latest proof | Leaders could otherwise skip proof approval |
| 3 | New `reopen_task` function | Leaders still need a way to reopen finished work |
| 4 | Reassigning is blocked while a proof waits for review; reassigning an active task resets it to `todo` | Stops a pending proof belonging to someone who no longer has the task |
| 5 | Member removal withdraws their pending proofs before unassigning their tasks | No task is left `submitted` without a valid pending proof |
| 6 | New check: `in_progress` / `submitted` tasks must have an assignee | Data consistency |
| 7 | New `storage_cleanup_queue`, queue trigger, cleanup functions, Edge Function and hourly cron | Decision 4: safe automatic cleanup |
| 8 | Storage **delete policy removed**; `is_proof_image_in_use` helper removed | Only the cleanup job deletes files now |
| 9 | `withdraw_proof` returns nothing (was: image path) | The app no longer deletes files itself |
| 10 | `submit_proof` only accepts photos uploaded in the last 12 hours and not queued for deletion | Makes submit and cleanup unable to clash |
| 11 | `add_member_by_email` returns the added person's id and name | Lets the leader spot a wrong person; needed because email confirmation is off |
| 12 | `check_task_assignee` trigger replaced by `guard_task_insert` + `guard_task_update` | One place for all task rules |
| 13 | Temporary self-approval behaviour documented, with a ready-made check | Decision 2 |
| 14 | `project_progress` gets `next_due_date`; new `tasks_project_due_idx` | Deadline management on the project screen |
| 15 | Supabase CLI workflow, folder layout and rules (section 2) | Decision 6 |
| 16 | Email confirmation disabled, with settings and accepted risk (15.2) | Decision 5 |
| 17 | Ownership transfer marked as not implemented; admin procedure for deleting accounts | Decision 3 |
| 18 | AI integration recorded as a pending requirement (section 18) | Requested |
| 19 | Test list extended from 18 to 27 cases | Covers the new rules |

---

## 20. Unresolved decisions

| # | Decision | Current temporary behaviour |
|---|---|---|
| 1 | **AI Task Distributor** (decided, section 18): the AI provider, and whether a daily request limit (a new table) is needed | No AI tables or functions; none are needed for the MVP |
| 2 | **Can a leader approve their own proof?** | Allowed (11.6) |
| 3 | **Email enumeration:** any logged-in user can create a project and use `add_member_by_email` to learn whether an email has an account. Accept for a university project, or add rate limiting? | Accepted, not limited |
| 4 | ~~**Who runs `supabase db push`** and owns the real Supabase project~~ | **Decided:** Ahmed, the database owner |
| 5 | **Proofs of deleted accounts:** deleting an account also deletes the proofs they submitted (and their photos). Keep, or keep proofs with no submitter? | Deleted with the account |
