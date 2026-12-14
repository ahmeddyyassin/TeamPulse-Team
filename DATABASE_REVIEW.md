# TeamPulse database review

Status: **Review for team discussion. Nothing implemented yet.**
Date: 2026-11-29

This review covers DATABASE_DESIGN.md (working draft v2), ARCHITECTURE.md and the Flutter models in `lib/core/models/`. It checks consistency, security, relationships, constraints, Row Level Security (RLS) and the Storage policies. It also proposes a plan for version-controlled SQL migrations on the local Supabase database.

No SQL was run, and the real Supabase project was not contacted.

**Contents**
1. Current state
2. What was checked and found correct
3. Problems to fix before implementation
4. Problems to consider (lower risk)
5. Outdated documentation
6. Proposed SQL migration plan
7. Decisions requiring approval

---

## 1. Current state

| Item | State |
|---|---|
| `supabase/` folder | Exists, created by `supabase init`. It contains `config.jsonc` and `.gitignore`. Both are untracked in git. |
| Supabase CLI | Installed at `/opt/homebrew/bin/supabase` (CLI 3.x) |
| Local Supabase | Running in Docker, with Postgres 17 |
| Migrations | None yet (`supabase/migrations/` doesn't exist) |
| Local keys | In `supabase/.temp/`, which `supabase/.gitignore` ignores. They are safe from being committed. |
| Email confirmation | Already off in `config.jsonc` (`enable_confirmations: false`) |
| Flutter models | Empty placeholder classes, so they don't yet disagree with the database |

---

## 2. What was checked and found correct

- **Task workflow.** The allowed status changes in the workflow guard (10.4) match what `start_task`, `submit_proof`, `withdraw_proof`, `review_proof` and `reopen_task` do. A task can only reach `done` through an approved proof. Leaders can't write `status` at all.
- **Deleting a project.** Members, tasks, proofs and messages are deleted by cascade. Every proof photo is queued for cleanup. The member-removal trigger correctly does nothing when the whole project is being deleted.
- **Member removal.** Pending proofs are deleted before tasks are unassigned, so no task is left `submitted` without a pending proof.
- **Security of the functions.**
  - Every `security definer` function uses `set search_path = ''` and full names such as `public.tasks`.
  - The functions are owned by the table owner, so they skip RLS as intended. They check permissions themselves.
- **Who may call each function.** All 21 functions have explicit `revoke` and `grant` rules (4 helpers, 7 trigger functions, 7 app functions, 3 cleanup functions). The cleanup functions are limited to `service_role`.
- **Column privileges.** `status`, `owner_id`, `project_id`, `created_by` and `sender_id` can't be written by the app.
- **Reading back new rows.** When the app inserts a row and asks for it back (`.insert().select()`), the select policies allow it. This includes a new project before its membership row exists, thanks to the `owner_id` check.
- **Indexes.** Every foreign key has an index.
- **Order of the migration files.** SQL functions are checked when they're created, so the tables must exist first. The proposed order in section 6 handles this.

---

## 3. Problems to fix before implementation

### 3.1 Deleting a user account can fail

When an account is deleted, Postgres runs several automatic actions:
- `tasks.assignee_id` is set to null.
- The user's proofs are deleted.
- The user's memberships are deleted.

The order of these actions isn't guaranteed. If a task is unassigned while it still has a pending proof, the workflow guard rejects the change with "A proof is waiting for review". The whole account deletion then fails.

The admin procedure (DATABASE_DESIGN.md section 4) avoids this only if the admin follows step 1 exactly.

**Fix:** add a small trigger that runs before a profile is deleted. It deletes the user's memberships first, which runs the normal member-removal rules. After that, the order of the automatic actions no longer matters.

### 3.2 The hourly cleanup job will fail on the local database

The job reads `project_url` and `cleanup_secret` from Vault, and the local database doesn't have them yet. Also, `127.0.0.1` doesn't work from inside Docker. Locally, the URL must be Supabase's internal Docker address, which needs to be confirmed during testing.

**Fix:** put the schedule in its own migration. Each developer sets the local Vault values with one documented command. The values are never put in git.

### 3.3 The order of the migration files is wrong in one place

DATABASE_DESIGN.md section 2.1 puts `storage_cleanup_queue` in the storage migration. But the trigger `queue_proof_image_cleanup` and the function `submit_proof` use that table, and they're created in an earlier file.

**Fix:** create `storage_cleanup_queue` together with the other tables in the first migration.

### 3.4 The models can't send every column back to the database

The database refuses writes to `id`, `status`, `owner_id`, `created_by`, `sender_id` and `created_at`. If a model's `toJson()` includes every field and the app sends it in an insert or update, Supabase returns "permission denied".

**Fix:** the models need separate methods that send only the columns the app may write, for example `toInsertJson()` and `toUpdateJson()`. The team should agree on this before anyone writes the `core/models/` code.

### 3.5 The progress view has no Dart model

ARCHITECTURE.md lists one model per table, but the `project_progress` view has no model, even though the projects screen needs it.

**Fix:** add a `ProjectProgress` model to the planned list in `core/models/`.

### 3.6 Three tests can't run inside the database

Most of the 27 tests in DATABASE_DESIGN.md section 17 can be automatic database tests (pgTAP). Three can't:

| # | Test | Why |
|---|---|---|
| 1 | Logged in right after signing up | Needs Supabase Auth, not only the database |
| 11 | Uploading a photo to another user's folder | Needs the Storage API |
| 24 | Running the cleanup | Needs the Edge Function |

**Fix:** write the other 24 as automatic tests, and add a short manual checklist for these three.

---

## 4. Problems to consider (lower risk)

| # | Problem | Suggestion |
|---|---|---|
| 4.1 | **Every logged-in user can read every user's name.** Anyone can register, so a stranger could list all users. | Limit reading to yourself and people who share a project with you. This needs a decision (section 7, decision 2). |
| 4.2 | **Removing a member at the exact moment they submit a proof** fails with "A proof is waiting for review". | Trying again works, and no data is damaged. Accept it, and show the error in the app. |
| 4.3 | **The lock-order rule in DATABASE_DESIGN.md section 3** ("proof first, then task") isn't literally followed by `submit_proof`, which locks the task first. It can't cause a deadlock, because a new proof can't be locked by anyone else. | Correct the wording. |
| 4.4 | **An assignee can upload many 5 MB photos** to their own task folder. Unused ones are deleted after 24 hours. | Accept for v1. |
| 4.5 | **`avatar_url` can be edited but isn't used in v1**, so a user can set it to any web address. | Leave it out of the update grant until avatars are built. |
| 4.6 | **How the extensions are installed.** | Install them the way Supabase recommends: `pg_cron` into `pg_catalog`, and `pg_net` into `extensions`. |
| 4.7 | **How the Edge Function checks the cleanup secret.** | Compare it in constant time, so the check can't leak information about the secret. |

---

## 5. Outdated documentation

| Where | Problem |
|---|---|
| DATABASE_DESIGN.md 2.1 and 15.2; ARCHITECTURE.md lines 119 and 416 | They refer to `config.toml`, but Supabase CLI 3 created `config.jsonc`. |
| DATABASE_DESIGN.md 2.2 | It says the CLI and Docker aren't installed. Both are installed now. |
| `supabase/config.jsonc` | It mentions `./seed.sql`, which doesn't exist yet. |
| ARCHITECTURE.md section 3 (column table) | It leaves out `profiles.created_at` and `updated_at`, `projects.updated_at`, and `storage_cleanup_queue.bucket_id`. |

---

## 6. Proposed SQL migration plan

### 6.1 Migration files

All files go in `supabase/migrations/` and are created with `supabase migration new <name>`. The CLI adds the timestamp. They run in this order:

| # | File | Contents |
|---|---|---|
| 1 | `initial_schema` | Enums, all 7 tables (including `storage_cleanup_queue`), constraints, indexes, the `project_progress` view |
| 2 | `functions_and_triggers` | Helper functions, trigger functions and their triggers (including the sign-up trigger on `auth.users` and the new pre-delete trigger from 3.1), the 7 app functions, the 3 cleanup functions, and who may call each function (DATABASE_DESIGN.md 11.9) |
| 3 | `security` | Remove the default table access, then grant only the allowed tables and columns. Turn on RLS, add the policies, and add `messages` to Realtime. |
| 4 | `storage` | The `proof-images` bucket and its two policies on `storage.objects` |
| 5 | `cleanup_schedule` | The `pg_cron` and `pg_net` extensions and the hourly cleanup job |

### 6.2 Other files

| File | Purpose |
|---|---|
| `supabase/tests/database/*.test.sql` | About 7 automatic test files grouped by area: schema, projects and members, task workflow, proofs, member removal, chat, cleanup and anon access. Run with `supabase test db`. |
| Manual checklist | For tests 1, 11 and 24 (section 3.6) |
| `supabase/seed.sql` (optional) | Local-only test accounts: Owner, Leader, Member and Outsider. It runs only on the local database, never on the real one. |
| `supabase/functions/cleanup-proof-images/index.ts` | A separate later step. Its local secret goes in `supabase/functions/.env`, which git ignores. |

### 6.3 Steps, after approval

1. Update DATABASE_DESIGN.md and ARCHITECTURE.md with the fixes in sections 3 to 5.
2. Create a branch, for example `database-migrations`.
3. Add one migration at a time. After each one, run `supabase db reset` to rebuild the local database and check the result.
4. Run `supabase db lint`, and check the security warnings in the local Studio (http://127.0.0.1:54323).
5. Write the tests and run `supabase test db` until they all pass. Then go through the manual checklist.
6. Report the results. Commit only after approval.
7. Applying the migrations to the real project (`supabase db push`) waits until the team decides who does it (DATABASE_DESIGN.md section 20, decision 4).

### 6.4 If something goes wrong

- **Before a migration is pushed:** edit it freely, and rebuild the local database with `supabase db reset`.
- **After a migration is pushed:** never edit it. Make every change in a new migration.

---

## 7. Decisions requiring approval

| # | Decision | Recommendation |
|---|---|---|
| 1 | Add the trigger that runs the member-removal rules before a profile is deleted (3.1)? | **Yes** |
| 2 | Limit reading profiles to yourself and people who share a project with you (4.1)? | **Yes.** Trade-off: people who have left a project show as "Unknown" in its chat. |
| 3 | Local cleanup job: schedule it in a migration, with each developer setting the local Vault values with one command (3.2)? | **Yes** |
| 4 | Start the migrations before the AI integration is decided? | **Yes.** AI tables can be added later in a new migration. |
| 5 | Add `supabase/seed.sql` with four local test accounts? | Optional. It makes manual testing of the app easier. |
