# TeamPulse database validation

Status: **migrations 1–6 are deployed to the TeamPulse cloud project (30 November 2026). Migration 6 pauses automatic photo cleanup for the MVP (section 8). The app connects to the cloud project from the Android emulator (section 9, 1 December 2026).**

- Date: 29 November 2026
- Branch: `database-migrations`
- Tools: Supabase CLI 3.4.0, local Postgres 17 (Docker)
- Design reference: DATABASE_DESIGN.md. The review and the approved decisions are in DATABASE_REVIEW.md.

---

## 1. Automated tests: 328 passed, 0 failed

Run with `supabase db reset` and then `supabase test db`. The tests run on a seeded local database and undo all their changes at the end.

| File | What it covers | Passed |
|---|---|---|
| `01_initial_schema.test.sql` | Tables, constraints, indexes, the progress view | 84 |
| `02_functions_and_triggers.test.sql` | Task and proof workflow, app functions, member removal, account deletion, cleanup functions | 104 |
| `03_security.test.sql` | Table permissions and Row Level Security for every role (not logged in, outsider, member, leader, owner) | 88 |
| `04_storage.test.sql` | Proof photos: upload, view, replace and delete rules | 40 |
| `05_cleanup_schedule.test.sql` | The hourly cleanup job, the Vault check, permissions | 12 |
| **Total** | | **328 of 328** |

**Can the tests fail?** Yes. Each key rule was switched off, inside a transaction that was undone afterwards, and the matching tests failed:

| Rule switched off | Tests that failed |
|---|---|
| Workflow guard on `tasks` | Many workflow tests in file 02 |
| RLS on `tasks` | 12 |
| `tasks.status` made writable | 2 |
| Uploads allowed anywhere in the bucket | 20 |
| Users allowed to delete photos | 7 or more (the test file stopped early once photos started disappearing) |
| Bucket made public | 7 |

## 2. Database lint

`supabase db lint`: **no schema errors** in `public` or `extensions`.

## 3. Checks done by hand on the local setup

| Check | Result |
|---|---|
| The 4 seed accounts log in through the local Supabase login service | All 4 work; a wrong password is refused |
| What the seed accounts see through the REST API | Member sees the sample project and its 3 tasks; Outsider sees nothing |
| **Manual test 24:** the full cleanup chain (cron job SQL → Vault → Kong → Edge Function → Storage API) | Passed. See below. |

Manual test 24 in detail:
- **Deleted:** an upload unused for over 24 hours, and the photo of a deleted proof.
- **Kept:**
  - a recent upload;
  - a photo still used by a proof. It was put on the cleanup list on purpose, and the safety rule took it off.
- A call without the secret, or with a wrong one, got HTTP 401.
- A second run found nothing to delete.

## 4. Remaining manual tests

| # | Test | Waiting for |
|---|---|---|
| 1 | Sign up from the app with a name, and be logged in straight away | The register screen. Login with the seed accounts already works. |
| 11 | Upload a photo from the app. Check the 5 MB and image-type limits, `upsert: false`, and that uploading to another user's folder is refused. | The proof-of-work screen. The upload rules themselves are tested automatically. |
| 24 | The cleanup function deletes queued files on the **real** project | Deployment (it passed locally) |

## 5. Files in git and local files

**Files for git:**
- the migrations, the tests, `seed.sql`, `config.jsonc`, `.gitignore` and the Edge Function in `supabase/`;
- DATABASE_REVIEW.md, DATABASE_DESIGN.md, ARCHITECTURE.md and this file.

**Never committed** (all are git-ignored):

| File | Why |
|---|---|
| `supabase/functions/.env` | The local `CLEANUP_SECRET` |
| `supabase/.temp/`, `supabase/.branches/` | Local CLI state, which can include project details and keys |

`seed.sql` contains a test password on purpose. It isn't a secret: the seed only runs on local databases, and `.test` email addresses can never receive mail.

## 6. Requirements before cloud deployment

**Status (30 November 2026):**
- Steps 1–5 are done. Migrations 1–6 are deployed, and the secrets are set and checked by digest.
- Steps 6 and 8 are postponed, because photo cleanup is deferred for the MVP (section 8).
- Step 7 is done (1 December 2026). "Confirm email" is off; checked read-only through the project's auth settings (`mailer_autoconfirm: true`). Manual test 1 (register and be logged in straight away) runs once the Register screen exists.

Do these in this order:

1. **Team approval.** Review and merge through a pull request into `main`. The migrations, `config.jsonc` and `.gitignore` are shared files.
2. **Choose one person to deploy.** Only that person runs `supabase db push` and deploys the Edge Function (DATABASE_DESIGN.md 2.4).
3. **Check the real project.** After `supabase link --project-ref <ref>`, run `supabase migration list`. The project must have no tables or policies made by hand in the dashboard, or the push will conflict.
4. **Push the migrations** with `supabase db push`. Never add `--include-seed`: the seed data is for local databases only.
5. **Set the secrets** on the real project. They never go in git.
   - Vault: `project_url` (the project's URL) and `cleanup_secret` (a long random string).
   - Edge Function secrets: `CLEANUP_SECRET`, the same random string.

   Until both Vault values exist, the cleanup job does nothing.
6. **Deploy the cleanup function:** `supabase functions deploy cleanup-proof-images --no-verify-jwt`.
7. **Turn off "Confirm email"** in the dashboard: Authentication → Sign In / Providers → Email. Without that, `signUp` won't log users in straight away (DATABASE_DESIGN.md 15.2).
8. **Run manual test 24 on the real project.**

## 7. Final review before merging (30 November 2026)

A read-only review of the `database-migrations` branch against `main`, before pull request #2 is merged.

| Check | Result |
|---|---|
| `supabase test db` | **328 passed, 0 failed** (5 files) |
| `supabase db lint` | **0 schema errors** |
| Security and RLS | No critical issues. <ul><li>All 7 public tables have RLS.</li><li>Every function that runs with its own rights sets a safe `search_path`.</li><li>Users who aren't logged in can't call any `public` function.</li><li>Logged-in users can't read Vault.</li><li>Only `review_proof` can set a task to `done`.</li></ul> |
| Credentials and secrets | None in the branch. Local files (`functions/.env`, `.temp/`, `.branches/`) are git-ignored. The only password is the local test password in `seed.sql`, which is there on purpose. |
| Flutter models | Compatible. All 6 are still placeholders named after their tables, and no app code uses Supabase yet. |
| Essential features | Every database-backed feature is covered. The AI assistant is postponed (an approved decision). |
| Complexity | Only database files and docs are changed, and there's nothing beyond the approved design. |

**Result: no critical issues. The branch is ready to merge.**

### Findings that don't block the merge

1. **Cloud secret-key compatibility.** The cleanup Edge Function reads `SUPABASE_SERVICE_ROLE_KEY`. That worked locally, but newer Supabase Cloud projects may only provide the new-style secret keys.

   **Action:** check it in step 8 of section 6 (manual test 24 on the real project). If the variable is missing, update the function to use the project's secret key.
2. **pg_net permissions.** Logged-in users can call pg_net's `net.http_post`. That's Supabase's default setup, and it can't be reached through the API, because only the `public` and `graphql_public` schemas are exposed.

   **Action:** nothing to change now. Never expose the `net` schema in the API settings, and never wrap `net` functions in a `public` function.

## 8. Automatic photo cleanup deferred for the MVP (30 November 2026)

TeamPulse is a university MVP, so automatic photo cleanup is postponed. The cleanup Edge Function stays in the repository but isn't deployed.

- **Migration 6 (`pause_cleanup_schedule`)** pauses the hourly `cleanup-proof-images` job with `cron.alter_job(..., active := false)`. The job isn't deleted.
- **Nothing else changes:** all tables, functions, RLS and storage policies, and Vault stay the same. Photos of deleted proofs, and unused uploads, are still listed in `storage_cleanup_queue`; their files just stay in Storage.
- **Tests:** 328 passed, 0 failed, and `supabase db lint` finds 0 schema errors. In file 05, "job is active" became "job is paused". With the job switched back on, that test fails, so it really checks the pause.
- **Cloud secrets already set:** the Vault values `project_url` and `cleanup_secret`, and the Edge Function secret `CLEANUP_SECRET`. They match each other (checked by digest only) and are unused while the job is paused.
- **To turn cleanup back on:** deploy the Edge Function, add a migration that sets `active := true`, then run manual test 24 on the cloud project.

## 9. App configuration and emulator test (1 December 2026)

| Check | Result |
|---|---|
| Cloud migrations (`supabase migration list --remote`) | Migrations 1–6 match local and cloud |
| Cleanup job on the cloud | `cleanup-proof-images` is paused (`active = false`) |
| `env.json` | Valid. It holds the project URL and the **publishable** key (not a secret key). It is git-ignored and was checked without showing the key. |
| Cloud accepts the publishable key | HTTP 200 from the Auth settings endpoint |
| `flutter analyze` / `flutter test` | No issues / 2 of 2 passed |
| Android emulator (API 37) | `flutter run --dart-define-from-file=env.json` started the app, connected to Supabase and showed "Welcome to TeamPulse" |

## 10. Open decisions

These don't block deployment:

| Decision | Current behaviour |
|---|---|
| Can leaders approve their own proofs? | Allowed for now (DATABASE_DESIGN.md 11.6) |
| AI Task Distributor (decided 1 December 2026; ARCHITECTURE.md section 6): which AI provider, and whether a daily request limit is needed | Not built. No database changes are needed for the MVP (DATABASE_DESIGN.md section 18). |
| What happens to the proofs of deleted accounts | Deleted together with the account |
