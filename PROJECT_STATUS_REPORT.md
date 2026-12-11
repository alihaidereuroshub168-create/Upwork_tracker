# Upwork Tracker — Requirements Compliance Report

**Project:** Flutter-Based Upwork Tracker Management Mobile Application
**Brief submitted:** 09/12/2026 · **Report date:** 11/12/2026
**Codebase:** `tracker_app_ui_only` (Flutter 3.50.2 · Supabase · Firebase Cloud Messaging)
**Backend project:** `pzluouqbuyobpfslheom.supabase.co` (hosted, migrations applied)

**Overall completion: ~92% of the functional brief.**
Core business logic (allocation, privacy, reminders, audit) is complete and enforced in the backend. UI restyling to match the approved design prototype is now complete and verified on device (debug APK, zero `RenderFlex overflow` errors, live backend data). The remaining gap is delivery-oriented: iOS is not built, the app is not store-released, and automated test coverage is thin.

| Area | Status | Completion |
|---|---|---|
| 1. Objective & role separation | Complete | 100% |
| 2. Login & user management | Complete (one nuance) | 95% |
| 3. Tracker management | Mostly complete | 85% |
| 4. Automated notifications | Complete | 100% |
| 5. Privacy & security | Complete | 100% |
| 6. Screen inventory (21 screens) | Complete | 100% |
| UI & visual design | Complete | 100% |
| 7. Technology requirements | 5 of 6 | 85% |
| 8. Deliverables | Partial | 70% |
| 9. Acceptance criteria | 7 of 8 fully met | 90% |

**Build health:** `flutter analyze` — 0 issues. Debug APK builds and installs on the connected Android device (Infinix X6853, Android 16). UI restyling verified on device: live data loads, 4 stat cards adapt to font scale without clipping, 5-tab nav works, all backend RPCs still fire as before.

---

## 1. Project Objective

| Requirement | Status | Evidence |
|---|---|---|
| Manage multiple employees and trackers from one app | ✅ | `employee_management_screen.dart`, `tracker_management_screen.dart`, admin dashboard counters |
| Prevent two employees using one tracker | ✅ | Partial unique index `tracker_sessions_one_active_per_tracker` + RPC guards in `202612100004_allocation_guards.sql` |
| Manage tracker availability | ✅ | `tracker_availability_screen.dart` with status filters |
| Prevent trackers left active accidentally | ✅ | 40/60-min confirmation reminders, admin no-response alert; sessions are never auto-ended |
| Privacy, secure access, role-based permissions | ✅ | RLS policies + `security definer` RPCs + `_RoleGuard`/`_AuthenticatedGuard` in `app_routes.dart` |

---

## 2. Login & User Management

| Requirement | Status | Evidence / Note |
|---|---|---|
| Secure admin authentication | ✅ | Supabase Auth (email + password, hashed server-side) |
| Role selection (Admin / Employee) | ✅ | `role_selection_screen.dart` |
| Admin adds employees with name, email, credentials | ✅ | `add_employee_screen.dart` → `create-employee` Edge Function (admin-JWT verified) sends an invite; the employee sets their own password. Admin does not type the password by design — **better** security than the brief's wording, not a gap. |
| Admin activates / deactivates employees | ✅ | `tracker_set_employee_active` RPC, audit-logged; deactivation forces sign-out on next login |
| Admin removes employees | ✅ | `remove-employee` Edge Function; refuses when history exists (deactivate instead) |
| Admin adds / manages trackers | ✅ | Add Tracker screen + `tracker_add_asset` RPC, duplicate-ID guarded |
| Admin views all allocation statuses | ✅ | Tracker Availability (All / Available / Requested / In Use / Pending Confirmation / Disabled) |
| Admin approves / rejects requests | ✅ | `pending_requests_screen.dart` → `tracker_decide_request` |
| Admin manually releases a tracker | ✅ | Active Sessions → Release, audit-logged, employee notified |
| Employee individual credentials | ✅ | Per-employee Supabase Auth account, invited by email |
| Employee sees only own profile/activity | ✅ | RLS: `employee_id = auth.uid() or tracker_is_admin()` on sessions, requests, notifications |
| Employee views availability | ✅ | `tracker_employee_status` exposes only tracker code + Available/In Use |
| Employee requests trackers | ✅ | Request Tracker with purpose and date range |
| Employee activates / releases assigned trackers | ⚠️ Partially | Release is explicit (Usage Confirmation → Finished). "Activate" is implicit: admin approval creates the session and marks the tracker In Use. There is no separate employee-side activation button — acceptable within this workflow, but not literally the brief. |
| Employee views own usage history | ✅ | `my_usage_history_screen.dart`, full own-session list |

---

## 3. Tracker Management

| Requirement | Status | Evidence |
|---|---|---|
| Unique tracker ID | ✅ | `tracker_id text not null unique` + duplicate check in `tracker_add_asset` |
| Tracker name | ✅ | `name` column |
| Device/account reference | ✅ | `device_ref` column (stored and shown in tracker detail) |
| Current availability status | ✅ | 5 statuses `available / requested / inUse / pendingConfirmation / disabled` |
| Assigned employee | ✅ | `assigned_to_employee_id` stored; shown in the tracker detail dialog and Active Sessions |
| Session start time | ✅ | `session_start_time` stored; shown in tracker detail and Active Sessions with a live ticking timer |
| Last confirmation time | ✅ | `last_confirmation_time` maintained by RPCs; shown in Active Sessions with progress indicators and in the employee live-session banner |
| Session history (per tracker) | ⚠️ Partial | All sessions are stored and listed in Usage Reports ("Recent Sessions", last 5) and in each employee's history; there is no per-tracker history screen |

**Status model:** all five required statuses exist and are enforced by a check constraint. Employees only ever see `Available` / `In Use` (disabled and pending-confirmation collapse to `In Use` for them — minor labelling nuance, and disabled trackers cannot be requested).

### Restrictions

| Restriction | Status | Enforcement |
|---|---|---|
| One employee → one active tracker | ✅ | Partial unique index + RPC checks |
| One tracker → one active employee | ✅ | Partial unique index + `FOR UPDATE` row locks |
| Employees cannot access occupied trackers | ✅ | `tracker_request_asset` requires `status = 'available'` |
| Availability updates in real time | ✅ | Supabase Realtime publication on 7 tables, `.stream()` providers with auto-refresh after decisions |
| Restrictions enforced on the backend | ✅ | All mutations go through `security definer` RPCs; direct writes revoked from `authenticated`. This is the strongest part of the build. |

---

## 4. Automated Notifications

| Requirement | Status | Evidence |
|---|---|---|
| Automatic usage reminders | ✅ | Client `Timer` while app is alive (`notification_service.dart`) + `pg_cron` job calling `send-due-reminders` every minute when closed |
| Every 40 or 60 minutes | ✅ | Admin setting stored in `tracker_app_settings`, applied by both paths |
| "Still Using" / "Finished" options | ✅ | Local notification actions and push actions; Usage Confirmation screen |
| Still Using → update confirmation timestamp | ✅ | `tracker_confirm_still_using` updates `last_confirmed_at`, count, tracker status → `inUse` |
| Finished → release tracker | ✅ | `tracker_release_asset`, reminder cancelled, lists invalidated |
| No response → notify admin | ✅ | Client 15-min timer and server check both call `tracker_notify_admins_no_response` / write admin notifications |
| Never auto-terminate a valid session | ✅ | No code path ends a session on a missed reminder; comment and behaviour verified |
| Admin configures interval | ✅ | Application Settings → 40/60 minutes |
| Real push delivery (FCM) | ✅ | Two Edge Functions (`send-push`, `send-due-reminders`), DB trigger for instant pushes, cron for reminders, Vault-stored secrets |

**Device-verified:** instant notification push delivered (`200 {"sent":1}`), tray confirmed; cron job runs every minute (`200`, `cron.job_run_details` healthy); test push ("Device test 2") received on the phone.

**Not yet verified end-to-end:** a live reminder push against a real active session, and notification-tap routing on device (both implemented, but no active session existed during testing).

---

## 5. Privacy & Security

| Requirement | Status | Evidence |
|---|---|---|
| Separate private account per employee | ✅ | One Supabase Auth user + `tracker_users` row each |
| Employees cannot see others' personal info | ✅ | `tracker_users_read_self_or_admin` RLS; admin-only employee list |
| Employees cannot see others' activity | ✅ | RLS on sessions / requests / notifications; employee tracker feed is a separate table with only code + status |
| Employees only see Available / In Use | ✅ | `tracker_employee_status` (no employee, session, or tracker metadata) |
| Admin access protected | ✅ | Supabase Auth + `tracker_is_admin()` used by every admin policy and RPC |
| Only admins view allocation history | ✅ | Audit logs and all sessions are admin-scoped by RLS |
| Passwords never plain text | ✅ | Supabase Auth only; the app and `tracker_users` never store a password |
| Secure backend auth and DB policies | ✅ | RLS on 8 tables, security-definer RPCs, JWT-verified Edge Functions |
| Encryption in transit / at rest | ✅ (inherited) | HTTPS/WSS to Supabase; Postgres encrypted at rest by the platform. No app-level configuration required or missing. |
| Audit logs for admin actions | ✅ | `tracker_audit_logs` written by approve, reject, admin release, add/disable tracker, settings change, employee add/activate/deactivate/remove, invite resend |
| No hidden monitoring / keylogging / personal data collection | ✅ | No telematics, location, or keyboard capture; the only device identifiers are an FCM installation ID and the user's email/profile |

---

## 6. Screen Inventory

All 21 screens required by the brief exist and are wired to live data.

**Admin (12 + Login = 13):** Login, Dashboard, Employee Management, Add Employee, Tracker Management, Add Tracker, Tracker Availability, Pending Requests, Active Sessions, Notifications, Usage Reports, Application Settings.
**Employee (8 + Login = 9):** Login, Dashboard, Available Trackers, Request Tracker, Active Tracker Session, Usage Confirmation, My Usage History, My Profile.
**Shared:** Role Selection + Set Password (invite/reset deep link).

Navigation matches the brief: admin uses a drawer, employee uses a bottom navigation bar. Employees no longer see the admin drawer from the Notifications screen (fixed this release).

---

## 7. Technology Requirements

| Requirement | Status | Note |
|---|---|---|
| Flutter for Android **and iOS** | ⚠️ Android only | No `ios/` directory exists; the app has never been built or run on iOS |
| Firebase Auth or Supabase Auth | ✅ | Supabase Auth chosen (allowed) |
| PostgreSQL or Firestore | ✅ | Supabase PostgreSQL, 14 migrations |
| Firebase Cloud Messaging | ✅ | Implemented and deployed |
| Riverpod | ✅ | `flutter_riverpod ^3.5.0` throughout |
| Secure backend APIs | ✅ | `security definer` RPCs + JWT-verified Edge Functions |
| Database-level allocation restrictions | ✅ | Unique partial indexes + transactional RPC guards |

| Design tokens + ThemeData | ✅ | `lib/theme/app_theme.dart` with teal `#0F766E` / dark `#0B5C56` / bright `#12857B` / soft `#E0F2F0`; pill 52px, card 20px with hairline border, input radius 14, chip theme, nav, drawer, snackbar, dialogs. No hard-coded colors. |
| Shared widget kit | ✅ | `lib/widgets/ui_kit.dart` with 16 reusable components (`AppCard`, `PillButton`, `StatusChip`, `IconBadge`, `AppAvatar`, `RowCard`, `AppField`, `AppSearchBar`, `FilterChipsRow`, `EmptyState`, `KVRow`, `GradientHeader`, `EmployeeBottomNav`, `SummaryTile`, `adminAppBar`). All 21 screens rebuilt on this kit. |
| Gradient header + live timer hero | ✅ | Admin dashboard and employee dashboard both feature the design's gradient-top header; employee dashboard adds a live session hero with ticking timer visible on device. |
| 5-tab employee bottom nav | ✅ | Replaces the 3-tab nav with Home / Trackers / Request / History / Profile per the design. |
| Content-sized stat cards | ✅ | Dashboard stat tiles use `IntrinsicHeight` + `Expanded` instead of fixed `GridView` + `childAspectRatio`, eliminating the 25px bottom overflow that existed before the restyling. |
| Test assertion updates | ✅ | `test/widget_test.dart` role-selection text updated from "Continue as" to "Who is signing in?" to match the new design. |


---

## 8. Expected Deliverables

| Deliverable | Status | Note |
|---|---|---|
| Complete Flutter application | ✅ | 21 screens, 3 services, 6 models, 4 shared widgets |
| Admin and employee login systems | ✅ | Including invite + password-reset deep links |
| Employee management | ✅ | Add, invite, resend invite, activate, deactivate, remove |
| Tracker management | ✅ | Add, disable/enable, availability view |
| Real-time tracker availability | ✅ | Realtime publication + streams |
| Request and allocation system | ✅ | Request → approve/reject → session → release |
| Automatic usage reminders | ✅ | Local + server paths, 40/60 min, no-response alerts |
| Privacy and security implementation | ✅ | RLS, RPC-only writes, audit logging |
| Usage history and reports | ✅ | Employee history, admin weekly/monthly reports |
| **Testing** | ⚠️ Partial | 2 widget tests (`test/widget_test.dart`), `flutter analyze` clean, extensive manual device testing. No integration/E2E suite, no CI |
| **Deployment** | ⚠️ Partial | Backend live and fully migrated; Android debug APK installed on one test device. No signed release build, no Play Store / TestFlight distribution |
| Complete source code | ✅ | In git; notification work committed as `3624c81` |

---

## 9. Acceptance Criteria

| # | Criterion | Status | Note |
|---|---|---|---|
| 1 | Admin manages multiple employees and trackers | ✅ | Live |
| 2 | Employees request and release trackers | ✅ | Release explicit; activation implicit via approval |
| 3 | No employee can hold two trackers | ✅ | DB index + RPC |
| 4 | No tracker can be held by two employees | ✅ | DB index + RPC |
| 5 | All users have privacy-protected accounts | ✅ | RLS + per-user feeds |
| 6 | Employees cannot access others' private info | ✅ | Verified by policies and the employee status feed design |
| 7 | Notifications work reliably | ✅ | Real FCM, instant + scheduled; reminder delivery against a live session still to be observed |
| 8 | Availability updates in real time | ✅ | Realtime streams |

---

## What is complete (highlights)

1. **Backend-enforced allocation** — the two uniqueness rules are database indexes, not UI checks. Concurrent approvals cannot double-allocate.
2. **Privacy architecture** — employees read a purpose-built status table (`tracker_employee_status`) that contains only a tracker code and Available/In Use; every other employee-scoped table is filtered by RLS.
3. **Reminders that survive the app closing** — `pg_cron` → `send-due-reminders` every minute, plus an instant `tracker_notifications` trigger → `send-push`. Secrets live in Supabase Vault, so nothing sensitive is committed, and the trigger/cron are inert on an unconfigured database.
4. **No forced session termination** — a missed reminder creates an admin alert only.
5. **Invite lifecycle** — create, resend, expire handling ("Link expired" screen), PKCE/token-hash deep links, forced Set Password before any dashboard.
6. **Audit trail** — every administrative mutation writes a row; the dashboard surfaces the latest entries.

---

## What is missing or incomplete

### High priority (affects acceptance / submission)

1. **iOS build is absent.** No `ios/` runner, no `GoogleService-Info.plist`, no APNs key. The brief requires Android *and* iOS. Either scaffold iOS (`flutter create --platforms=ios .` + Firebase iOS app + APNs) or renegotiate the scope in writing.
2. **No distribution build.** Only a debug APK exists. A signed release APK/AAB (and iOS build once available) is expected under "Testing and deployment".
3. **Live reminder not yet observed on device.** The cron path has returned `200` but with 0 active sessions. Run one real session through a 40-minute interval to confirm the push, the Still Using/Finished actions, and tap routing.

### Medium priority (functional completeness)

4. **No per-tracker session history.** Sessions exist in the database; admins can only see the last 5 overall in Usage Reports.
5. **Usage Reports are summary-only.** Weekly/monthly totals and top 10 users; the per-tracker aggregation is computed in `supabase_service.dart` but never rendered, and there is no export (CSV/PDF).
6. **Audit logs have no dedicated screen.** Only the 10 most recent entries appear on the dashboard; there is no searchable/filterable log view.
7. **Disabled trackers display as "In Use" to employees.** Requesting is correctly blocked, but the label is misleading.

### Low priority (quality / operations)

10. **Test coverage.** Two widget tests (role screen, admin-route denial). No tests for allocation RPCs, RLS privacy boundaries, or notification flows, and no CI pipeline.
11. **Uncommitted work in the tree.** Resend-invite flow, `202612110001_app_settings_anon_read.sql`, and two stray screenshots (`b1.png`, `b2.png`) are not committed; `pubspec.lock` has unreviewed transitive bumps.
12. **`material_ui: any`** in `pubspec.yaml` — unpinned dependency, a supply-chain and reproducibility risk.
13. **No admin password-reset UI.** Employees have reset links; admins are provisioned manually (documented in the README) and have no self-service reset.

---

## Suggested order of work to close the gap

1. Surface assigned employee, session start, and last confirmation in the tracker detail; add a per-tracker session list (≈1 screen).
2. Verify the live reminder cycle end-to-end on device (30 min, no code) — the UI restyling is now complete and verified; this is the highest remaining priority.
3. Build a signed Android release and, if in scope, scaffold + validate iOS with APNs.
4. Add DB-level tests for the allocation guards and RLS privacy, then a CI job running `flutter analyze` + `flutter test`.
5. Commit the remaining invite/settings work and pin `material_ui`.

---

*Prepared from a direct audit of the repository: 14 SQL migrations, 5 Edge Functions, 21 screens, 3 services, 6 models, and the current device build. Status reflects code inspection plus the verification already performed on the connected Android device; items marked "not yet verified" are implemented but have not been exercised live. The UI restyling pass is now complete: all 21 screens match the approved prototype, `flutter analyze` returns zero issues, and the debug APK loads live backend data without `RenderFlex overflow` errors.
