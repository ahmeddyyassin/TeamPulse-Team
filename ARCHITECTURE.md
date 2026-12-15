# TeamPulse architecture

Status: **draft v7. Goal: a simple, working university MVP that covers every assessment requirement, not a production-grade app.** The AI feature is decided (the AI Task Distributor, section 6) but not built yet; its AI provider is still to choose. Work areas are assigned (section 9).

What exists so far:
- **The database** is finished and deployed to the TeamPulse cloud project (migrations 1–6). Automatic photo cleanup is paused for the MVP.
- **The shared foundation** (`lib/core/`, `app.dart`, `main.dart`) is finished and tested:
  - models for every table;
  - services (some are safe stubs for areas D and F);
  - light and dark theme;
  - shared widgets;
  - the router with the login guard;
  - a placeholder screen for every route.
- **The app runs on the emulator:** it connects to Supabase using `env.json`, opens on the Log in screen, and follows the phone's light or dark mode.
- **Not built yet:** every feature screen (work areas A–F, section 9), including the **mandatory AI Task Distributor** (section 6).
- **Setup steps S5, S7 and S8 are done.** Before feature work starts, every member verifies their GitHub identity and development environment (README.md, "Before you start coding").

The database is designed in **DATABASE_DESIGN.md**, which is the reference for everything about the database; sections 3 and 4 here only summarise it.

## 0. Decisions

| Topic | Decision |
|---|---|
| State management | **Provider** (`ChangeNotifier`) |
| Navigation | **go_router** |
| Backend | **Supabase** (Auth, Postgres database, Realtime, Storage, Edge Functions, Cron) |
| Database changes | **Supabase CLI migrations** in `supabase/migrations/`; never change the real database by hand in the dashboard |
| Registration | **Email confirmation disabled**: users are logged in straight after registering |
| Deadlines | **Every task must have a deadline**, set in the future |
| Deadline reminders | **Local notifications** scheduled on the device (no push notifications), using **inexact alarms** |
| Task status | **Only changes through the workflow** (start → submit proof → review). Leaders can't set "done" directly. |
| Evidence photos | Users can't delete them. Automatic cleanup of unused photos is **paused for the MVP** (migration 6), so they stay in Storage. |
| Development database | **Everyone uses the shared TeamPulse cloud project.** Only the database owner runs the Supabase CLI and Docker, to change the database through migrations. |
| Project ownership transfer | **Not implemented.** The creator owns the project for its whole life. |
| Leaders approving their own proof | **Postponed.** Temporary behaviour: allowed. |
| Android build | **compileSdk 37**; minSdk and targetSdk stay at Flutter's defaults |
| Package name | Keep **`teampulse_1`** (imports stay `package:teampulse_1/...`) |
| AI feature | **AI Task Distributor** (mandatory, 15 marks; section 6). It suggests assignments from members' workload and tasks' priorities and deadlines; **the leader approves before anything is assigned**. Not built yet; the AI provider is still to decide. No database changes needed. |
| Profile visibility | Users only see the profiles of **people who share a project** with them |
| Task distribution | **Assigned 2 December 2026** (section 9): one work area per member. |

## 1. Guiding ideas

1. **Feature-first folders.** Each feature has its own folder, so each developer mostly works inside one folder and merge conflicts stay rare.
2. **One shared core.** Data models, the theme, navigation and shared services live in `lib/core/`. That folder is the "contract" everyone builds against, and changing it needs approval, as CLAUDE.md requires.
3. **Same layers inside every feature.** Each feature has `data/` (talks to Supabase), `state/` (holds screen logic) and `screens/` + `widgets/` (UI). Once you learn one feature, you can read all of them.
4. **Features don't import each other's code.** They only share models, services and route names from `core/`.
5. **The database enforces permissions and the workflow.** The app hides buttons a user can't use, but the real protection is in Supabase: Row Level Security, column privileges, database functions and triggers (section 4). A button the app forgot to hide still can't break the rules.

## 2. Folder structure

```
lib/
├── main.dart                     # starts Supabase + notifications, runs TeamPulseApp
├── app.dart                      # TeamPulseApp: providers, MaterialApp.router, themes
│
├── core/                         # SHARED: changes need approval
│   ├── config/
│   │   └── env.dart              # reads Supabase URL/key from --dart-define
│   ├── router/
│   │   ├── app_routes.dart       # route path names (constants)
│   │   └── app_router.dart       # go_router setup + login redirect
│   ├── theme/
│   │   ├── app_theme.dart        # light + dark ThemeData
│   │   └── theme_controller.dart # remembers the light/dark choice
│   ├── models/                   # one Dart class per database table or view
│   │   ├── profile.dart
│   │   ├── project.dart
│   │   ├── project_member.dart   # includes MemberRole enum (leader / member)
│   │   ├── project_progress.dart # the project_progress view (read-only)
│   │   ├── task.dart             # includes TaskStatus enum
│   │   ├── proof_of_work.dart    # includes ProofStatus enum
│   │   └── message.dart
│   ├── services/
│   │   ├── supabase_service.dart      # one shared Supabase client + auth state stream
│   │   ├── notification_service.dart  # schedules/cancels deadline reminders
│   │   ├── location_service.dart      # GPS permission + current position
│   │   ├── storage_service.dart       # uploads images, creates signed URLs
│   │   └── preferences_service.dart   # shared_preferences keys (theme, reminder times)
│   ├── utils/
│   │   ├── date_formatter.dart   # "3 Dec 2026, 14:00", "Due in 2 days", in local time
│   │   ├── validators.dart       # form checks with the database's length limits
│   │   └── text_helpers.dart     # emptyToNull, displayName ("Former member" / "Deleted user")
│   └── widgets/                  # shared UI components
│       ├── app_button.dart       # full-width form button; spinner + disabled while loading
│       ├── app_text_field.dart   # labelled TextFormField with a validator
│       ├── loading_view.dart     # centred spinner
│       ├── error_view.dart       # message + optional "Try again"
│       ├── empty_view.dart       # "No tasks yet" style message
│       ├── user_avatar.dart      # initials in a circle (no pictures in v1)
│       ├── status_chip.dart      # To do / In progress / Submitted / Done
│       ├── deadline_badge.dart   # "Due in 2 days" / "Overdue" (red); nothing when done
│       └── responsive_scaffold.dart  # 3 tabs: bottom bar on phones, side rail from 600 px
│
└── features/
    ├── auth/
    │   ├── data/auth_repository.dart
    │   ├── state/auth_controller.dart
    │   └── screens/  login_screen.dart, register_screen.dart
    ├── projects/                 # projects, team members, progress
    │   ├── data/project_repository.dart
    │   ├── state/  project_list_controller.dart, project_detail_controller.dart
    │   ├── screens/  project_list_screen.dart, project_detail_screen.dart,
    │   │             create_project_screen.dart, members_screen.dart
    │   └── widgets/  project_card.dart, progress_bar.dart
    ├── tasks/                    # task assignment + deadlines
    │   ├── data/task_repository.dart
    │   ├── state/  task_list_controller.dart, task_detail_controller.dart
    │   ├── screens/  my_tasks_screen.dart, task_detail_screen.dart,
    │   │             task_form_screen.dart
    │   └── widgets/  task_tile.dart
    ├── proof_of_work/            # camera + GPS + map + approval
    │   ├── data/proof_repository.dart
    │   ├── state/  proof_controller.dart, proof_review_controller.dart
    │   ├── screens/  submit_proof_screen.dart, review_proofs_screen.dart,
    │   │             proof_map_screen.dart
    │   └── widgets/  proof_card.dart
    ├── chat/
    │   ├── data/chat_repository.dart
    │   ├── state/chat_controller.dart
    │   ├── screens/chat_screen.dart
    │   └── widgets/  message_bubble.dart, message_input.dart
    ├── notifications/
    │   └── screens/notification_settings_screen.dart  # shows the fixed reminder times
    ├── ai_distributor/           # AI Task Distributor (section 6); placeholder screen only for now
    │   └── screens/ai_distributor_screen.dart
    └── settings/
        └── screens/settings_screen.dart  # profile, theme toggle, logout
```

The backend lives in the repository root, next to `lib/`. It's managed with the Supabase CLI (DATABASE_DESIGN.md section 2):

```
supabase/                         # SHARED: every change needs approval
├── config.jsonc                  # local settings, including "enable_confirmations": false
├── seed.sql                      # local-only test accounts (never runs on the real project)
├── migrations/                   # 5 numbered SQL files, run in order; never edit one that has been pushed
├── functions/
│   ├── .env                      # local Edge Function secrets (git-ignored)
│   └── cleanup-proof-images/     # Edge Function that deletes unused evidence photos
└── tests/database/               # automatic database tests, run with `supabase test db`
```

The migration order and contents are in DATABASE_DESIGN.md section 2.1.

The test folder copies the `lib/` layout (`test/features/tasks/...`), so each developer writes tests next to their own feature.

`TeamPulseApp` lives in `lib/app.dart`, and `test/widget_test.dart` imports `package:teampulse_1/app.dart`.

## 3. Shared data models and database (summary)

Full details (column types, keys, constraints, indexes and SQL) are in **DATABASE_DESIGN.md**. All ids are `uuid`, and all times are `timestamptz` (stored in UTC, shown in the phone's local time).

**Model rules:**
- Each model in `core/models/` matches one table or view.
- `fromJson` reads every column.
- To write, a model has static `insertJson(...)` and/or `updateJson(...)` methods, which return **only the columns the app may write** (DATABASE_DESIGN.md section 12), for example `supabase.from('tasks').insert(Task.insertJson(...))`. There's no "send everything" `toJson()`. The database refuses `id`, `status`, `owner_id`, `created_by`, `sender_id` and `created_at` with "permission denied".
  - `Profile.updateJson`, `Project.insertJson` / `updateJson`, `Task.insertJson` / `updateJson`, `Message.insertJson`.
  - Text is trimmed, an empty optional text is sent as null, and deadlines are sent in UTC.
- Read-only models only have `fromJson`: `ProjectProgress` (a view), `ProofOfWork` (written only by the proof functions) and `ProjectMember` (written only by `add_member_by_email` and `set_member_role`; removing a member is a delete).
- `ProjectMember.profile` is filled when the query embeds it: `.select('*, profiles(*)')`.
- Each enum has `dbValue` (the database text, such as `in_progress`), `label` (the text shown in the app, such as "In progress") and `fromDb(...)`. They live in the model file of their table: `TaskStatus` and `TaskPriority` in `task.dart`, `ProofStatus` in `proof_of_work.dart`, `MemberRole` in `project_member.dart`.
- The models were checked against the deployed cloud database (columns, enums, length limits and write permissions) on 1 December 2026.
- Fields that can be null in the database are nullable in Dart. For example: `Task.assigneeId`, `Message.senderId` and `ProofOfWork.reviewedBy`.

| Table / view | Main columns | Used by |
|---|---|---|
| `profiles` | id (= auth user id), full_name, avatar_url, created_at, updated_at | everyone |
| `projects` | id, name, description, owner_id, created_at, updated_at | projects, tasks, chat |
| `project_members` | project_id, user_id, role (`leader` / `member`), joined_at | projects, tasks, chat |
| `tasks` | id, project_id, title, description, assignee_id (nullable), status, priority, **due_date (required)**, created_by, created_at, updated_at | tasks, projects (progress), notifications |
| `proofs_of_work` | id, task_id, user_id, image_path, latitude, longitude, note, captured_at, **status**, reviewed_by, reviewed_at, review_note, created_at | proof_of_work |
| `messages` | id, project_id, sender_id, content, created_at | chat |
| `storage_cleanup_queue` | path, bucket_id, reason, queued_at, attempts, last_error | **internal**: cleanup job only; the app can't see it |
| `project_progress` (view) | project_id, total_tasks, done_tasks, overdue_tasks, next_due_date, percent_done | projects |

**Enums (shared values, also used in Dart):**
- `task_status`: `todo`, `in_progress`, `submitted`, `done`
- `task_priority`: `low`, `medium`, `high`
- `proof_status`: `pending`, `approved`, `rejected`
- `member_role`: `leader`, `member`

**Other details:**
- **Progress tracking isn't a separate table.** The `project_progress` view calculates total, done and overdue tasks, the next deadline, and the percentage done. It's created with `security_invoker = true`, so it follows the same permissions as `tasks`.
- **Deadlines:** `tasks.due_date` is required, and must be in the future when a task is created or its deadline is changed. "Overdue" means `due_date` has passed and the status isn't `done`. In Dart, `Task.dueDate` is a non-nullable `DateTime`.
- **Proof photos** go in a **private** Storage bucket called `proof-images` (max 5 MB; JPEG, PNG or WebP), at the path `{project_id}/{task_id}/{user_id}/{timestamp}.jpg`. The table stores this path (`image_path`), not a public URL. The app asks `StorageService` for a short-lived signed URL when it shows the image.
- **Deleting a project** deletes its members, tasks, proofs and messages. **Deleting a task** deletes its proofs. In both cases the photos are listed for the cleanup job, which is paused for the MVP, so the files stay in Storage for now.
- **Removing a member** withdraws their pending proofs (photos cleaned up) and turns their unfinished tasks into unassigned `todo` tasks. Their finished tasks keep them as assignee, for history.
- **Realtime** is turned on for the `messages` table so chat updates live.

## 4. Permissions and workflow (summary)

The exact rules, SQL and tests are in DATABASE_DESIGN.md sections 8–14 and 17.

### Roles
- **Owner:** the user who created the project. The owner is always a leader, can't be removed, and is the only person who can delete the project or change roles. **Ownership can't be transferred.**
- **Leader:** manages the project, its tasks and its members, reviews proofs, and reopens finished tasks. A project can have more than one leader.
- **Member:** works on tasks assigned to them, submits and withdraws proof, and uses the chat.
- **Not a member:** can't see the project or anything inside it.

### Permission table

| Action | Owner | Leader | Member |
|---|:-:|:-:|:-:|
| Create a new project (and become its owner) | ✅ | ✅ | ✅ |
| View the project, its members, tasks, progress and proofs | ✅ | ✅ | ✅ |
| Edit project name and description | ✅ | ✅ | ❌ |
| **Delete the project** | ✅ | ❌ | ❌ |
| Transfer ownership | ❌ (not implemented) | ❌ | ❌ |
| Add a member (by email) | ✅ | ✅ | ❌ |
| Remove a member | ✅ | ✅ (not the owner or other leaders) | ❌ |
| Promote a member to leader, or demote a leader | ✅ | ❌ | ❌ |
| Leave the project | ❌ (must delete it instead) | ✅ | ✅ |
| Create, edit or delete a task (deadline required, in the future) | ✅ | ✅ | ❌ |
| **Assign or reassign a task** (only to a project member; not while a proof is waiting for review; reopen a finished task first) | ✅ | ✅ | ❌ |
| **Change a task's status directly** | ❌ | ❌ | ❌ |
| Start a task assigned to them (`todo` → `in_progress`) | ✅ | ✅ | ✅ |
| **Submit proof** for a task assigned to them | ✅ | ✅ | ✅ |
| Withdraw their own proof while it's still `pending` | ✅ | ✅ | ✅ |
| **Approve or reject a proof** (own proof: temporarily allowed) | ✅ | ✅ | ❌ |
| Reopen a finished task | ✅ | ✅ | ❌ |
| Read and send chat messages | ✅ | ✅ | ✅ |
| Edit or delete chat messages | ❌ (not in v1) | ❌ | ❌ |
| Delete photos from Storage | ❌ (only the cleanup job) | ❌ | ❌ |
| Edit own profile name (the avatar isn't editable in v1) | ✅ | ✅ | ✅ |

**Profiles:** you can read your own profile and the profiles of **people who share a project with you**, so names show up in chat and member lists. Strangers can't list users. Emails stay private in Supabase Auth and are never copied into `profiles`. After someone leaves a project, the others can't read their profile any more. The app then shows "Former member" for their old messages and proofs, and "Deleted user" when the sender is empty.

### Task and proof flow

```
 leader creates task (with deadline) ──► todo ──(assignee starts)──► in_progress
                                          ▲                              │
                     reassigned, or the   │                assignee submits proof
                     member is removed ───┤                              ▼
                                          │      in_progress ◄── submitted ──(leader approves)──► done
                                          │       ▲   (leader rejects, or                          │
                                          │       │    assignee withdraws)                         │
                                          └───────┴──────────────(leader reopens)─────────────────┘
```

- **The only way to reach `done` is an approved proof.** Leaders have no permission to write the `status` column, and a database trigger rejects any status change that doesn't follow the flow above.
- Only the assignee can submit proof, and only while the task is `in_progress`. There can only be one `pending` proof per task at a time.
- **Rejecting** sets the proof to `rejected` (with a required `review_note`) and moves the task back to `in_progress`. **Withdrawing** deletes the pending proof and also moves the task back to `in_progress`. Old reviewed proofs are kept as history.
- **Reopening** (leaders) moves a `done` task back to `in_progress` with the same assignee, or to an unassigned `todo` task if that person has left. It then needs a new approved proof.
- **Reassigning** an `in_progress` task resets it to `todo` for the new assignee. It's blocked while a proof is waiting for review.
- **Removing a member** withdraws their pending proofs first, then unassigns their unfinished tasks (back to `todo`). No task is ever left `submitted` without a pending proof. In the rare case that the member is submitting a proof at that exact moment, the removal fails with an error and can simply be retried.
- **Temporary behaviour:** a leader may currently approve their own proof. The decision is postponed; changing it is a one-line change in `review_proof`.

### How the rules are enforced in Supabase

| Tool | Used for |
|---|---|
| **RLS policies** | Which rows a user can see or change. Uses the helper functions `is_project_member`, `is_project_leader` and `is_project_owner`. |
| **Column privileges** | Which columns can be written. For example, nobody can write `tasks.status`, `projects.owner_id` or `messages.sender_id`. |
| **Database functions (RPC)** | Every action that changes several things or needs a status check (table below) |
| **Triggers** | Rules that must always hold, whoever makes the change (list below) |

| Function | Who may call it | What it does |
|---|---|---|
| `add_member_by_email(project_id, email)` | leader | Adds the user as `member`; returns their name so the leader can check it's the right person |
| `set_member_role(project_id, user_id, role)` | owner | Promotes or demotes a member |
| `start_task(task_id)` | assignee | `todo` → `in_progress` |
| `submit_proof(task_id, image_path, latitude, longitude, captured_at, note)` | assignee | Saves a `pending` proof and sets the task to `submitted`. The photo must be in the task's folder and uploaded within the last 12 hours. |
| `withdraw_proof(proof_id)` | submitter | Deletes their pending proof; task back to `in_progress` |
| `review_proof(proof_id, approve, note)` | leader | Approves (task → `done`) or rejects (task → `in_progress`, note required) |
| `reopen_task(task_id)` | leader | `done` → `in_progress` (or unassigned `todo`) |

**Triggers (run automatically):**
- When a user signs up, create their `profiles` row.
- When a project is created, add the owner to `project_members` as `leader`.
- New tasks must start as `todo`, have a future deadline, and be assigned only to a project member.
- Every task update is checked by the **workflow guard**: valid status changes only, no reassigning while a proof waits for review, and deadline changes must be in the future.
- When a member leaves or is removed, withdraw their pending proofs and unassign their unfinished tasks.
- Before an account is deleted, remove the user from every project, so the rule above runs first and the deletion can't fail halfway.
- When a proof is deleted for any reason, queue its photo for cleanup.

**Automatic photo cleanup:**
1. When a proof is deleted, a trigger adds its photo path to `storage_cleanup_queue`.
2. Uploads that no proof used after 24 hours are added to the queue as well.
3. Every hour, **Supabase Cron** calls the Edge Function `cleanup-proof-images`. It deletes the queued files through the Storage API, using the server-only service role key. On a local database the job does nothing until a developer sets the local Vault values (DATABASE_DESIGN.md section 14.6).
4. Before each batch, the job removes from the queue any path a proof still uses. It can only delete from `proof-images`, and users can't delete photos at all.

## 5. Navigation

We use **go_router**. Every address is in `core/router/app_routes.dart`, and `core/router/app_router.dart` connects each one to its screen. Features open each other through `AppRoutes`, so nobody types a path or imports another person's screen:

```dart
context.go(AppRoutes.myTasks);              // switch tab
context.push(AppRoutes.taskDetail(task.id)); // open a screen on top (back button returns)
```

```
/login, /register                    (logged out only)
── inside the tab frame (ResponsiveScaffold) ──
/projects                            Projects tab: project list
/projects/new                        create project
/projects/:id                        project detail + progress
/projects/:id/members                team management
/projects/:id/chat                   group chat
/projects/:id/tasks/new              create/assign task (leaders)
/projects/:id/proofs/review          proofs waiting for review (leaders)
/projects/:id/proof-map              map of proofs
/projects/:id/ai-distributor         AI Task Distributor: review suggested assignments (leaders)
/tasks                               My Tasks tab (sorted by deadline)
/tasks/:id                           task detail
/tasks/:id/edit                      edit task (leaders)
/tasks/:id/proof                     submit proof (camera + GPS)
/settings                            Settings tab: profile, theme, log out
/settings/notifications              shows the fixed reminder times
```

- Every placeholder screen already receives the id from its address, for example `TaskDetailScreen(taskId: ...)`. `TaskFormScreen` handles both "new task" (`projectId`) and "edit task" (`taskId`).
- **Login guard:** the router listens to `SupabaseService` (in `core/`). Logged-out users can only see `/login` and `/register`; logged-in users are sent from those to `/projects`. The rule is the small function `AppRouter.redirect`, which tests check with a **fake login state** (in `test/` only). The app itself has no way to skip logging in.
- **The one exception to "core never imports a feature":** `app_router.dart` imports the feature **screens**, because it has to connect them to their addresses. It never imports a feature's state or data.
- **Registration:** email confirmation is disabled, so after a successful `/register` the user is already logged in, and the router sends them straight to `/projects`.
- **Leader-only screens:** each screen checks the user's role and shows a "no access" message to members. The database blocks the action anyway.
- **Responsive layout:** `ResponsiveScaffold` shows a bottom navigation bar on phones and a side rail on wide screens. Its tabs are Projects, My Tasks and Settings. (The AI Task Distributor works on one project, so it opens from the project screen instead of a tab.)

## 6. Services and state

**State management: Provider with `ChangeNotifier`.** `main.dart` creates the services, and `app.dart` shares them once with `MultiProvider`. Any screen can use them:

```dart
final supabase = context.read<SupabaseService>().client; // database, auth, realtime
final userId = context.read<SupabaseService>().currentUserId;
context.read<StorageService>();       // proof photos
context.read<LocationService>();      // GPS
context.read<NotificationService>();  // deadline reminders
context.read<ThemeController>();      // light/dark mode
```

Each screen creates its own controller with `ChangeNotifierProvider`. Every controller has the same shape:

```dart
class TaskListController extends ChangeNotifier {
  bool isLoading = false;
  String? error;
  List<Task> tasks = [];
  Future<void> load() async { ... notifyListeners(); }
}
```

| Service (in `core/services/`) | What it does | Why it's shared | Status |
|---|---|---|---|
| `SupabaseService` | The one Supabase `client`, plus `isLoggedIn` and `currentUserId`. It's a `ChangeNotifier` that notifies on every login and logout. | Everyone talks to the database; the router needs the login state | **Built** |
| `PreferencesService` | Saves the light/dark mode choice. `load()` never throws; if the phone's storage can't be opened, the choice just isn't remembered. | Theme and settings | **Built** (theme only) |
| `NotificationService` | `init()`, `scheduleDeadlineReminders(task)`, `cancelReminders(taskId)`, `rescheduleAll(tasks)`. Fixed reminders: `reminderOffsets` = 24 h and 1 h. | Tasks calls it | **Safe stub:** every method does nothing. Area E builds it. |
| `LocationService` | `currentPosition()`: asks for GPS permission and returns the position, or null when it isn't available | Proof of work | **Safe stub:** returns null. Area D builds it. |
| `StorageService` | `proofImagePath(...)` builds the required path (built). `uploadProofImage(...)` uploads with `upsert: false` and returns the path; `signedUrl(path)` returns a one-hour link. It never deletes files. | Proof of work, and profile avatars later | **Partly built:** the path is done. Upload and `signedUrl` fail with an `UnimplementedError` until area D builds them. |

**Stubs are safe:** nothing that runs at startup can fail. The notification stubs do nothing, and the location stub returns "no position". The two storage methods fail with a clear error, which the calling screen shows, instead of pretending a photo was uploaded.

### Deadline reminders (local notifications)

1. `main.dart` calls `NotificationService.init()` at startup. This sets up the plugin and the phone's time zone.
2. Reminders are only scheduled for tasks **assigned to the current user** that aren't `done`. Every task has a deadline, so every such task gets reminders.
3. When "My tasks" loads, the tasks feature calls `rescheduleAll(myTasks)`. This cancels the old reminders and schedules fresh ones, so reassigned, deleted or changed tasks are handled.
4. When the user creates, edits or completes a task on their own phone, the tasks feature calls `scheduleDeadlineReminders(task)` or `cancelReminders(taskId)` straight away.
5. Reminders are **fixed at 24 hours and 1 hour before `due_date`** (`NotificationService.reminderOffsets`). A reminder time that's already past is skipped. **Changing the reminder times is postponed for the MVP:** `/settings/notifications` only shows the fixed times.
   - Reminders use **inexact alarms**: schedule with `AndroidScheduleMode.inexactAllowWhileIdle`. Android may deliver them a few minutes late to save battery, which is fine for deadline reminders. This way the app doesn't need the `SCHEDULE_EXACT_ALARM` / `USE_EXACT_ALARM` permissions, which need an extra user prompt and face Google Play restrictions. Don't use the exact schedule modes without team approval.
6. Notification ids must be whole numbers, but task ids are uuids. `NotificationService` turns each task id plus reminder slot into a stable number, and it's the only place that does this.
7. **Limitation (accepted):** the phone only learns about changes when the app is opened. If a leader assigns or moves a task while your app is closed, your reminders update the next time you open TeamPulse.

### AI Task Distributor (decided 1 December 2026, not built yet)

The AI feature is **mandatory**: it's worth **15 marks** in the university assessment, so it must be built before submission.

**Decision:** the AI feature is an **AI Task Distributor**. It suggests who should do each unassigned task in a project. **The project leader reviews every suggestion, and nothing is assigned until the leader approves it.**

**What the AI considers:**
- each member's **current workload**: their unfinished tasks, with priority and deadline;
- each unassigned task's **priority** and **deadline**.

**How it works (planned):**
1. A leader opens **"Suggest assignments"** from the project screen: `/projects/:id/ai-distributor` (leaders only).
2. The app calls a Supabase Edge Function, `ai-task-distributor`, with the project id. The call carries the leader's login, so the function reads data **with the leader's own permissions** (Row Level Security). It also checks that the caller is a leader of that project.
3. The function collects the project's unassigned `todo` tasks and each member's unfinished tasks, then sends the AI only what it needs: task titles, priorities, deadlines and workload counts. **Members are sent as "Member 1", "Member 2", …**, never with names, emails or chat messages. The function maps the labels back to user ids.
4. The AI returns one suggestion per task: a member and a short reason. The function **checks every suggestion**: the task must still be unassigned and in this project, and the person must be a member. It drops any that fail.
5. The app shows the suggestions. For each one, the leader can **accept**, **change the member**, or **skip**.
6. When the leader confirms, the app assigns the accepted tasks with a **normal task update** (`assignee_id`), exactly like assigning by hand. The database rules still apply: only leaders can assign, and only to project members. **The AI never writes to the database.**
7. If the AI is unavailable or gives no usable suggestions, the screen says so, and the leader assigns tasks by hand as usual.

**Fixed rules:**
- The app never holds an AI key. It lives only in Edge Function secrets.
- **No database changes are needed** for the MVP: the function reads existing tables, and assignments use the existing permissions.
- Cost control for the MVP: only leaders can call it, one request per button press, for one project.
- The Edge Function is written by work area F. Only the database owner deploys it, after team review, as with every deployment.

**Still to decide** (needed before building it):
1. **AI provider and model**, and who holds the API key.
2. Whether a simple **daily limit** per project is needed (it would need a migration).

**Not built yet:** only the placeholder screen exists. There are no AI packages, Edge Function or keys.

## 7. Dependencies between features

```
                ┌───────────── core ─────────────┐
                │ models · services · router ·   │
                │ theme · shared widgets         │
                └───────────────▲────────────────┘
                                │ every feature depends on core only
 ┌──────┬──────────┬───────┬────┴─────┬──────┬───────────────┬──────────┐
 auth  projects   tasks  proof_of_work chat notifications ai_distributor settings
```

Runtime links (they go through core, never through direct imports):
- tasks → `NotificationService` (schedules deadline reminders)
- tasks → reads `project_members` to fill the assignee picker
- tasks → calls `start_task` and `reopen_task`
- proof_of_work → `LocationService`, `StorageService`; calls `submit_proof`, `withdraw_proof` and `review_proof`; it opens from task detail by route
- projects → reads the `project_progress` view; calls `add_member_by_email` and `set_member_role`; opens tasks, chat and proof review by route
- notifications → `NotificationService` (reminder times are fixed for the MVP)
- ai_distributor → calls the `ai-task-distributor` Edge Function; reads `project_members`; writes only `tasks.assignee_id`, for suggestions the leader approved; opened from project detail by route
- settings → `ThemeController`, and opens notification settings by route
- router → `SupabaseService` auth state

**Rules:**
1. A feature may import `core/` and its own folder, and nothing else. `core/` never imports a feature, except `core/router/app_router.dart`, which imports feature screens to connect them to their addresses (section 5).
2. A feature's repository may **read** any table it's allowed to see, but it only **writes** to the tables (or calls the RPC functions) that belong to its own feature.
3. If two features need the same code, it moves into `core/` (with approval).
4. Models only change when the database changes, and both changes are agreed together, through a new approved migration.

## 8. Packages, platform setup and secrets

### Packages (installed)

| Package | Purpose |
|---|---|
| `supabase_flutter` | Auth, database, realtime chat, storage, RPC |
| `provider` | State management |
| `go_router` | Navigation and login redirect |
| `image_picker` | Camera photo for proof of work |
| `geolocator` | GPS location |
| `google_maps_flutter` | Map of proof locations |
| `flutter_local_notifications` | Scheduled deadline reminders |
| `timezone` | Schedules reminders at the right local time |
| `flutter_timezone` | Finds the phone's time zone name, which `timezone` needs |
| `shared_preferences` | Saves light/dark mode and reminder settings |
| `intl` | Date formatting ("Due 3 Dec, 14:00") |

- `pubspec.yaml` is a shared file; changes need approval.
- The project uses the new `material_ui` package instead of `package:flutter/material.dart`. App code always imports `package:material_ui/material_ui.dart`. All the packages above were checked and work with it.

### Developer tools (not part of the app)

These are **only needed by the database owner**. Everyone else develops against the cloud project and needs only Flutter and Android Studio (README.md).

| Tool | Purpose |
|---|---|
| **Supabase CLI** (version 3 or later) | Creates and applies database migrations, runs a local Supabase, deploys Edge Functions (DATABASE_DESIGN.md section 2) |
| **Docker Desktop** | Needed by the Supabase CLI to run Supabase (Postgres 17) locally |

### Android setup (shared files, done)

| File | Change | Needed by |
|---|---|---|
| `android/app/build.gradle.kts` | **`compileSdk = 37`** (Flutter's default is 36) | flutter_local_notifications and `androidx.core` 1.19 refuse to build against API 36 |
| same | Core library desugaring on, plus `desugar_jdk_libs:2.1.4` | flutter_local_notifications |
| same | Reads `MAPS_API_KEY` from `android/local.properties` into the `mapsApiKey` manifest placeholder | Google Maps key |
| `android/app/src/main/AndroidManifest.xml` | `INTERNET` permission (release builds don't have it by default) | Supabase, Google Maps |
| same | `CAMERA` permission; camera hardware marked as not required; a `<queries>` entry for `IMAGE_CAPTURE` | image_picker |
| same | `ACCESS_FINE_LOCATION`, `ACCESS_COARSE_LOCATION` (foreground only, no background location) | geolocator |
| same | `POST_NOTIFICATIONS`, `RECEIVE_BOOT_COMPLETED`, plus `ScheduledNotificationReceiver` and `ScheduledNotificationBootReceiver` | flutter_local_notifications |
| same | `com.google.android.geo.API_KEY` meta-data with the value `${mapsApiKey}` | google_maps_flutter |

- **compileSdk 37** only decides which Android APIs the code compiles against. It doesn't change which phones can install the app (minSdk) or how the app behaves on newer Android versions (targetSdk). Every developer needs the **Android SDK Platform 37** installed (Android Studio → SDK Manager).
- **No exact-alarm permission** is declared, because reminders use inexact alarms (section 6).
- **Runtime permissions:**
  - Android 13+ asks for notification permission at runtime, so `NotificationService.init()` must request it.
  - Location permission is requested at runtime by `LocationService`.
  - Camera permission is requested by `image_picker` itself.

### Secrets and configuration

- **Supabase URL and publishable key:** passed with `flutter run --dart-define-from-file=env.json`.
  - `env.json` is git-ignored.
  - `env.example.json` is committed. It holds the project URL and an empty `SUPABASE_PUBLISHABLE_KEY`.
  - `core/config/env.dart` reads both values, and `main.dart` connects with `Supabase.initialize(url:, publishableKey:)`. `anonKey` is deprecated in `supabase_flutter` 2.18.
  - If `env.json` is missing, the app shows a setup message instead of crashing.
  - The publishable key is meant to be public, so security depends on the database rules in section 4.
- **Google Maps key (`MAPS_API_KEY`):**
  1. Each developer adds this line to their own `android/local.properties`. That file is already git-ignored, and Flutter creates it on the first build.
     ```
     MAPS_API_KEY=your_key_here
     ```
  2. `android/app/build.gradle.kts` reads it and fills in `${mapsApiKey}` in `AndroidManifest.xml`. The key is never written in a committed file.
  3. If the line is missing, the app still builds and runs, but maps show blank. That's normal for anyone not working on maps.
  4. In Google Cloud, restrict the key to the Maps SDK for Android and to the app id `com.example.teampulse_1`, plus each developer's debug SHA-1 fingerprint.
  5. Share the key privately with the team, never through GitHub or the group chat history.
- **Server-side secrets (never in the app or in git):**
  - The Supabase `service_role` key is only used inside Edge Functions, which receive it automatically.
  - The cleanup job's `CLEANUP_SECRET` goes in Edge Function secrets. The `cleanup_secret` and `project_url` it uses go in Supabase Vault.
  - Locally, these go in the local Vault and in `supabase/functions/.env`, which is git-ignored (DATABASE_DESIGN.md section 14.6).
  - Any future AI key also goes in Edge Function secrets.
- **Local test accounts** in `supabase/seed.sql` use an obvious test password. That's not a secret, because the accounts only exist on each developer's local database.
- **Email confirmation** is turned off in `supabase/config.jsonc` (`"enable_confirmations": false`) for local development, and in the dashboard (Authentication → Email → "Confirm email" off) for the real project.

## 9. Work areas (assigned 2 December 2026)

The app splits into six areas that are built in parallel. Each member owns one area and commits only from their own GitHub account. The foundation (`core/`, `app.dart`, `main.dart`) is finished; the areas build on it.

| Area | Owner | Builds | Main folders |
|---|---|---|---|
| A | **Member 4: Hamoudi** | Register, log in, log out, settings (theme switch, log out) | `features/auth`, `features/settings` |
| B | **Member 2: Moaz** | Projects, add/remove/leave members, project screen with progress figures | `features/projects` |
| C | **Member 3: Youssef** | Tasks: create, assign, start, My Tasks, edit, delete, reopen, deadlines | `features/tasks` |
| D | **Member 1: Ahmed** (team leader, database owner) | Proof of work: camera, GPS, photo upload, proof review, Google Map of proofs | `features/proof_of_work`, bodies of `LocationService` and `StorageService` |
| E | **Member 5: Esam** | Group chat (Supabase Realtime) and **deadline notifications** | `features/chat`, `features/notifications`, body of `NotificationService` |
| F | **Member 6: Amr** | **AI Task Distributor** (15 marks): the leader review screen and the `ai-task-distributor` Edge Function | `features/ai_distributor`, `supabase/functions/ai-task-distributor` (deployed by the database owner) |

**Scope decisions (2 December 2026), to keep the MVP simple:**
- Area E covers deadline notifications, so area F covers only the AI Task Distributor.
- The Google API is **Google Maps** (area D). Google Sign-In, proposed in the 27 November draft plan, isn't built.
- AI provider: Gemini, if a free API key works; otherwise any provider with a free key (area F decides, recorded in `docs/project-log.md`).
- Changing member roles (`set_member_role`) is **not built** in area B. The database still supports it, but no requirement needs it.

**Reviews:** Member n reviews Member n+1's pull requests; Member 6 reviews Member 1.

P1 documents, presentation parts and the contribution log are listed in README.md ("Team and responsibilities").

The database (`supabase/migrations/`, `supabase/tests/`) is **shared**. It's changed only through approved migrations, never by one work area alone.

**Build order:**
1. **Foundation, done together and approved first:**
   - packages (done)
   - Android setup (done)
   - folder structure with placeholder files (done)
   - `env.example.json` and the Supabase connection (done)
   - everything in `core/`: models, services (safe stubs where an area builds them), theme, widgets, router (done)
   - placeholder screens for every route, connected in `app.dart` and `main.dart` (done)
   - the database: migrations 1–6 and their tests (done and deployed to the cloud project)
2. **Before feature work:** setup steps S5, S7 and S8 are done (section 11). Each member verifies their GitHub identity and development environment.
3. **After that:** everyone works in parallel on their own feature branch and opens a pull request for review. Work area F starts the **AI Task Distributor** early, because it's mandatory (15 marks) and its AI provider still has to be chosen.

## 10. Change history

### Draft v7

1. **Work areas assigned** (setup step S8, 2 December 2026): one area per member (section 9).
2. **Simplifications:** area E covers deadline notifications; Google Maps is the Google API (Google Sign-In isn't built); changing member roles isn't built.

### Draft v6

1. **AI feature decided:** the AI Task Distributor, which suggests assignments for the leader to approve (section 6). It's mandatory (15 marks) and not built yet.
2. **Navigation:** the `/assistant` tab is replaced by `/projects/:id/ai-distributor` (leaders), so there are three tabs.
3. **Work area F** owns the AI Task Distributor.
4. **Reminders** are fixed at 24 h and 1 h; changing them is postponed.
5. **Foundation finished:** models, utilities, services (with safe stubs), the theme, the shared widgets and the router (login guard, three tabs, every route with a placeholder screen) are built and connected in `app.dart` and `main.dart`. Tests use a fake login state that exists only in `test/helpers/fake_auth.dart`. The `ai_assistant` folder is renamed `ai_distributor`, `/projects/new` is added, and the notification settings controller is removed (the screen only shows the fixed times).
6. **Simplicity:** TeamPulse is a first-year project by six beginner students. Shared code stays small and plain: simple widgets, no extra abstractions.

### Draft v5

1. **Goal:** a simple, working university MVP.
2. **Development:** everyone uses the shared cloud project; only the database owner needs the Supabase CLI and Docker.
3. **Setup:** `env.example.json` added. The app connects to Supabase using a publishable key, and shows a setup message if `env.json` is missing.
4. **Photo cleanup** is paused (migration 6), and its Edge Function is postponed.
5. **Database owner** decided (open decision 4).

### Draft v4

These follow the approved decisions in DATABASE_REVIEW.md.

1. **Model rules:** models write only allowed columns (`toInsertJson` / `toUpdateJson`), and a planned `ProjectProgress` model was added for the progress view.
2. **Profiles** are only visible to people who share a project.
3. **Account deletion** runs the member-removal rules first, so it can't fail halfway.
4. **The cleanup job** skips quietly on local databases until the local Vault values are set.
5. **Supabase folder:** `config.jsonc` (Supabase CLI 3), `seed.sql` with local test accounts, and 5 ordered migrations.
6. **Database tests** split into automatic tests and a short manual checklist.
7. **Database migrations** go ahead before the AI decision.
8. **Avatar editing** is disabled until avatars are built.

### Draft v3

1. **Every task has a deadline.** `due_date` is required and must be in the future when set or changed.
2. **No bypassing proof approval.** Leaders can't write `status`; a workflow guard trigger allows only valid status changes, and `done` requires an approved proof. A new `reopen_task` function lets leaders reopen finished work.
3. **Member removal is consistent.** Their pending proofs are withdrawn before their unfinished tasks are unassigned and reset to `todo`. Reassigning is blocked while a proof waits for review.
4. **Withdrawing proof** is now the `withdraw_proof` function (was: a plain delete, which left the task stuck as `submitted`).
5. **Automatic photo cleanup** with a queue table, a trigger, a scheduled Edge Function and Supabase Cron. Users can no longer delete photos at all.
6. **Supabase CLI migrations**, with a `supabase/` folder in the repository and rules for changing the database.
7. **Email confirmation disabled.** `add_member_by_email` now returns the added person's name, so leaders can spot a wrong account.
8. **Ownership transfer** recorded as not implemented.
9. **Self-approval** recorded as postponed, with the temporary behaviour (allowed).
10. **AI integration** recorded as a pending requirement that blocks finalising the architecture.
11. Sections 3 and 4 are now summaries; DATABASE_DESIGN.md is the reference for the database.

### Draft v2

1. **The router imported a feature.** v1 had `core/router` using the auth feature's login state, which broke the "core never imports a feature" rule. Now it listens to `SupabaseService` instead.
2. **Tasks needed project data.** The assignee picker needs the member list, which belongs to projects. Rule 2 in section 7 now lets repositories read shared tables, but only write their own.
3. **Proof approval was missing.** Added the `submitted` task status, proof `status` / review columns, the review flow and a review screen and route.
4. **Image URLs.** v1 stored a public `image_url`, but proof photos shouldn't be public. They're now stored in a private bucket by path and shown with signed URLs.
5. **The owner couldn't see a new project.** Added a trigger that makes the owner a leader on project creation, and a trigger that creates `profiles` rows on sign-up.
6. **Adding members needed emails.** Added `add_member_by_email` so leaders can invite people without every user's email being readable.
7. **Notification gaps.** Added `flutter_timezone`, Android permissions, desugaring, runtime permission requests, the uuid → number id mapping, and rescheduling when the app opens.
8. **Missing setup.** Added the `INTERNET` permission, location permissions, Google Maps key handling, and `env.json` handling.
9. **Shared settings.** Theme and reminder settings both need saved preferences, so `PreferencesService` was added to `core/`.
10. **Unassigned tasks.** `assignee_id` is now nullable, and removing a member unassigns their open tasks.
11. **Where `TeamPulseApp` lives.** Moved to `app.dart`; the widget test imports it from there.
12. **AI assistant.** Reduced to a placeholder until a provider is chosen; no AI dependencies yet.

## 11. Still open

| # | Decision | Current temporary behaviour |
|---|---|---|
| 1 | **AI Task Distributor:** the AI provider and model, and whether a daily limit is needed (section 6). The feature itself is decided. | Placeholder screen only |
| 2 | **Can a leader approve their own proof?** | Allowed |
| 3 | ~~**Who owns which work area** (setup step S8)~~ | **Decided** 2 December 2026 (section 9) |
| 4 | ~~Who owns the real Supabase project and runs `supabase db push`~~ | **Decided:** Ahmed, the database owner |
| 5 | **Email enumeration:** any logged-in user can learn whether an email has an account, via `add_member_by_email` in their own project | Accepted for now, not rate-limited |
| 6 | **Proofs of deleted accounts** are deleted with the account | Deleted (admin-only action) |

### Pending setup steps

| Step | What | Why it matters | Status |
|---|---|---|---|
| S5 | Turn off **"Confirm email"** in the Supabase dashboard (Authentication → Sign In / Providers → Email) | Without it, users aren't logged in straight after registering | **Done** (1 December 2026; checked read-only: the project's auth settings show `mailer_autoconfirm: true`) |
| S7 | Protect the `main` branch on GitHub (pull request and one review required) | Stops anyone pushing directly to `main` | **Done** (1 December 2026). Ruleset "Protect main": active, targets the default branch, deletions restricted, force pushes blocked, 1 approval required (checked read-only through the GitHub API). Empty bypass list (confirmed on the ruleset's settings page, which only an admin can see). |
| S8 | Assign the six work areas (section 9) to team members | Needed before feature work starts | **Done** (2 December 2026; approved by the team leader; see `docs/project-log.md`) |
