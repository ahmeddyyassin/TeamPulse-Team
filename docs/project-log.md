# TeamPulse project log

Significant events, milestones and decisions only, with dates and evidence. This log feeds the LaTeX progress report and SDLC document (`docs/pm/`). Planned dates and actual dates are recorded separately; earlier drafts are never relabelled as approved.

## Planning documents

| Document | Date (as stated in the document) | Status |
|---|---|---|
| Execution plan, Draft v2 | 27 November 2026 | **Draft, not formally approved.** Planned window 27 Nov – 8 Dec. Kept as evidence of earlier planning intent. |
| P1 working record v1.0 | Status as of 29 November 2026 | **Draft.** Its charter, stakeholders, risks R01–R09 and SDLC evidence are reused. |
| Execution plan, Baseline v1 | 2 December 2026 | **Approved in principle** by the team leader. Formal freeze with the PERT data in `docs/pm/` is pending. |

## Events

| Date | Type | Event | Evidence |
|---|---|---|---|
| 2026-11-25 | Event | GitHub repository created | Commit `c311c31` |
| 2026-11-28 | Event | Flutter project set up; collaboration test by a second member | Commits `08285aa`, `ff3766d` |
| 2026-11-29 | Milestone | Foundation set-up merged: packages, Android setup, folder structure, architecture and database drafts | PR #1 |
| 2026-11-30 | Milestone | Database built (6 migrations, 328 tests) and deployed to the Supabase cloud project | PR #2, `DATABASE_VALIDATION.md` |
| 2026-11-30 | Decision | Automatic photo cleanup paused for the MVP (migration 6) | PR #3 |
| 2026-12-01 | Decision | AI feature decided: AI Task Distributor; the leader approves every suggestion | `ARCHITECTURE.md` section 6 |
| 2026-12-01 | Milestone | Shared app foundation merged and tested on the emulator | PR #4, PR #5 |
| 2026-12-01 | Milestone | Setup steps S5 ("Confirm email" off) and S7 (`main` protected) done | PR #6 |
| 2026-12-02 | Decision | Lifecycle: Incremental Hybrid. Formal documents in LaTeX (Overleaf), source and PDFs in `docs/pm/`. Internal completion target 8 Dec; 9 Dec verification and submission only; university deadline 10 Dec. | Team leader approval |
| 2026-12-02 | **Milestone** | **Setup step S8: work areas assigned** (below) | This log; `README.md` "Team and responsibilities" |
| 2026-12-13 | Milestone | AI Task Distributor connected to Gemini, deployed and tested on the emulator | Section "13 December 2026" below |
| 2026-12-13 | Milestone | AI "Plan project" added: the AI breaks a project into tasks and shares them out; app restyled (theme only) | Section "13 December 2026: AI project planning" below |

## 2 December 2026: work areas assigned (S8)

Approved by the team leader. One code area and P1 responsibilities per member:

| Member | Name | Code area | P1 documents |
|---|---|---|---|
| 1 | Ahmed (team leader, database owner) | D: proof of work, camera, GPS, Google Maps | Progress report and contributions |
| 2 | Moaz | B: projects and members | Charter, Stakeholders, Network diagram |
| 3 | Youssef | C: tasks and deadlines | PERT, Risk register |
| 4 | Hamoudi | A: login, register, settings | Gantt chart |
| 5 | Esam | E: chat and notifications | SDLC, P1 slides |
| 6 | Amr | F: AI Task Distributor | Peer-rating form, P2 slides and demo script |

**Scope decisions recorded with the assignment:**
1. Area E covers group chat and deadline notifications; area F covers the AI Task Distributor only.
2. Google Maps is the Google API; Google Sign-In (in the 27 Nov draft) is not built.
3. AI provider: Gemini if a free key works, otherwise any provider with a free key.
4. Changing member roles isn't built (not required).

**Risk identified with the assignment** (to be entered in the LaTeX risk register as R10, continuing R01–R09 from the 29 Nov working record):

| Risk (cause → event → effect) | ID | Response | Mitigation | Status | Date |
|---|---|---|---|---|---|
| Member 1's assigned work (area D plus database deployment, progress report and final submission) needs about 17.5 h, but about 14 h are available from 2 to 8 December under the 3-hours-a-day limit → Member 1's tasks are not finished on schedule → proof of work, camera, GPS and Google Maps (critical path) are delayed, putting integration, submission and P2 marks at risk | R10 | Reduce | Apply the agreed simplifications for area D first; members with spare hours help with non-P1 tasks; actual hours checked at every sync; escalate at more than 1.5 h over plan | Open | 2026-12-02 |

**Next:** every member verifies their GitHub identity and development environment (`README.md`, "Before you start coding"). Feature work starts only after all six have done so.

## 13 December 2026: AI Task Distributor connected to Gemini

**Set-up**
- `GEMINI_API_KEY` saved as a Supabase Edge Function secret by the database owner. The key is not in the app, `env.json` or git.
- `ai-task-distributor` Edge Function deployed to the cloud project (status: active, login required).
- `GEMINI_MODEL` is not set, so the function uses the default `gemini-flash-latest`. On 13 December this answered as `gemini-3.8-flash`.

**Problem found and fixed**
- The first two requests showed "The AI is unavailable right now". The function log showed `TimeoutError`: the function gave up after 20 s.
- The current Gemini Flash model "thinks" before it answers and took about 27 s.
- Fix: the time limit was raised to 60 s (Supabase allows 150 s). A log line now records which model answered and how long it took. No task data or names are logged.

**Test results (Android emulator, Demo Project, leader account)**

| Test | Result |
|---|---|
| Call the function without a login | Refused (401) |
| Call it with only the app's public key | Refused (401) "Please log in again." |
| Two unassigned tasks (High and Low priority) → "Suggest assignments" | Pass: one suggestion per task, each with a short reason, in about 27 s |
| "Assign 2 accepted" | Pass: both tasks assigned; the project's task list shows the assignee |
| "Suggest assignments" with no unassigned tasks | Pass: "There are no unassigned to-do tasks." |
| Before the fix (20 s limit) | Fail: "The AI is unavailable right now" (timeout) |

**Notes for the demo**
- A suggestion takes about 30 s, so press the button and keep talking while it loads.
- The Demo Project has only one member, so every suggestion goes to that member. Add two or three members before the demo to show workload balancing.

## 13 December 2026: AI project planning and new look

**AI "Plan project" (new mode of the AI Task Distributor)**
- The leader opens the AI Task Distributor and chooses **Plan project**.
- The Edge Function sends Gemini the project's title and description, the titles of existing tasks (so nothing is repeated), and each member's workload as "Member 1", "Member 2" (no names).
- Gemini returns 4 to 12 tasks, each with a title, description, priority, deadline (1 to 60 days away) and a suggested member with a short reason. The function checks every value and drops anything invalid.
- The leader keeps, changes or skips each task. Only kept tasks are created, with normal inserts, so Row Level Security and the database checks still apply. The AI never writes to the database.
- The old mode, **Assign tasks**, works as before.
- Gemini is asked to use "low" thinking. Without it, planning took over 60 s and timed out; with it, about 28 s.

**Test (Android emulator, leader account, project "AI plan test - Campus Events App")**

| Test | Result |
|---|---|
| Plan project, first try (default thinking) | Fail: timed out after 60 s |
| Plan project with low thinking | Pass: 7 tasks in about 28 s, from "Design Database Schema" to "Prepare and Rehearse Final Presentation" |
| Create 7 tasks | Pass: all 7 created, assigned, and shown in the project and in My tasks |
| Widget and unit tests | 133 pass (3 new for planning) |

**New look (theme only)**
- `lib/core/theme/app_theme.dart` changed: violet brand colour, softer background, rounded bordered cards, filled inputs, bolder titles, restyled buttons, navigation bar and rail, in light and dark mode.
- No screen or feature code changed. Checked on the emulator in light, dark and landscape mode, with no layout errors.
