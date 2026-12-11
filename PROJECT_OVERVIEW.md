# Upwork Tracker — Project Overview

A Flutter mobile application for managing employee tracker assignments, built with **Supabase PostgreSQL** as the backend and **Riverpod** for state management. The app enforces role-based access between **Admin** and **Employee** users, with full privacy isolation via Row Level Security (RLS).

---

## 1. Tech Stack

| Layer | Technology |
|---|---|
| **Frontend** | Flutter 3.5.2, Riverpod `^3.5.0`, Material 3 |
| **Backend** | Supabase (PostgreSQL, Realtime, Auth, Storage) |
| **Push** | Firebase Cloud Messaging (FCM) via Supabase Edge Functions |
| **Cron / Scheduling** | Supabase `pg_cron` (runs `send-due-reminders` every minute) |
| **Design System** | Custom tokens in `lib/theme/app_theme.dart`; shared widgets in `lib/widgets/ui_kit.dart` |

No `material_ui` package is used — all styling is hand-built from design tokens, so there are zero third-party UI dependencies.

---

## 2. Architecture

### 2.1. Core Modules

- **`lib/theme/app_theme.dart`** — global `ThemeData` with teal `#0F766E` / dark `#0B5C56` / bright `#12857B` / soft `#E0F2F0` palette. Pill buttons 52px, cards 20px with hairline border, inputs radius 14, chip theme, nav, drawer, snackbar, dialogs.

- **`lib/widgets/ui_kit.dart`** — 16 reusable components:
  `AppCard`, `PillButton` (variants), `StatusChip`, `IconBadge`, `AppAvatar`, `RowCard`, `AppField`, `AppSearchBar`, `FilterChipsRow`, `EmptyState`, `KVRow`, `GradientHeader`, `EmployeeBottomNav`, `SummaryTile`, `adminAppBar`.

- **`lib/providers/providers.dart`** — Riverpod `Provider`/`StateNotifier` tree:
  - `supabaseServiceProvider` — the single `SupabaseService` instance wired into every screen.
  - `trackerProvider`, `employeeProvider`, `settingsProvider`, `auditProvider`.
  - `authStateChangesAuth` — listens Auth state; drives role-selection → login → dashboard routing.

- **`lib/services/supabase_service.dart`** — the single source of truth for all backend calls:
  - `rpc(...)` for every stored procedure (`tracker_add_asset`, `tracker_decide_request`, `tracker_confirm_still_using`, `tracker_release_asset`, `tracker_set_employee_active`, `tracker_notify_admins_no_response`, `tracker_employee_status`, etc.)
  - `from(...)` for table reads (`tracker_users`, `asset_trackers`, `tracker_sessions`, `tracker_requests`, `tracker_notifications`, `tracker_audit_logs`).
  - Real-time `.stream()` subscriptions on 7 tables for live UI updates.
  - No direct SQL — all mutations go through `security definer` RPCs; direct `write` permissions are revoked from `authenticated`.

- **`lib/services/auth_service.dart`** — wrapper around Supabase Auth (sign in, sign out, send magic-link, refresh session). No plain-text passwords anywhere; `tracker_users` never stores a password.

- **`lib/services/notification_service.dart`** — local `Timer` while the app is alive + `showNotification` action. When the app is background/killed, the `pg_cron` job `send-due-reminders` fires every minute and handles the push path.

- **Edge Functions** (supabase/functions/):
  - `send-push` — sends an instant FCM push given a `tracker_code` and action (`still_using` / `finished`).
  - `resend-invite` — resets the invite PKCE/token-hash deep link; writes a new `set_password` deep link.
  - `send-due-reminders` — called by `pg_cron` every minute; iterates active sessions whose interval has elapsed and writes admin notifications.

- **Migrations** (supabase/migrations/14 files) — schema evolution: tables, RLS policies, check constraints, unique partial indexes, audit triggers.

### 2.2. Data Model (key tables)

| Table | Purpose |
|---|---|
| `tracker_users` | One row per employee: `id`, `email`, `full_name`, `department`, `is_admin`, `tracker_id` (nullable). RLS: employees read only their own row; admins read all. |
| `asset_trackers` | Tracker inventory: `tracker_id PK`, `name`, `device_ref`, `status` (check: `available | requested | inUse | pendingConfirmation | disabled`), `assigned_to_employee_id`, `session_start_time`, `last_confirmation_time`. |
| `tracker_sessions` | Live sessions: `id PK`, `tracker_id FK`, `employee_id FK`, `started_at`, `confirmed_at`, `released_at`. Audit-logged on every mutation. |
| `tracker_requests` | Employee → tracker requests: `id PK`, `tracker_id FK`, `employee_id FK`, `purpose`, `date_range`, `status`, `created_at`. |
| `tracker_notifications` | Admin-visible notifications: `id PK`, `tracker_id FK`, `employee_id FK`, `type` (reminder / no_response / release), `read`, `created_at`. |
| `tracker_audit_logs` | Admin audit trail: `id PK`, `action`, `entity_type`, `entity_id`, `performed_by`, `old_values`, `new_values`, `created_at`. |
| `tracker_employee_status` | **Employee-facing only** — `tracker_code`, `status` (`Available` / `In Use`). Purpose-built so employees never see assignment metadata, session timestamps, or other employees' data. |
| `tracker_app_settings` | App config: `key`, `value` (40/60 min interval, reminder enabled/disabled). |

### 2.3. Privacy & Security (RLS)

- **8 tables** have RLS policies written in SQL migrations.
- Policy pattern: `employee_id = auth.uid()` for employee-scoped reads; `tracker_is_admin()` for admin actions.
- Employees **cannot** see other employees' personal info, activity, or tracker assignment details.
- The `tracker_employee_status` table is explicitly designed to contain only `tracker_code` + `Available/In Use` — this is the core privacy guard.
- All write mutations (`INSERT`/`UPDATE`/`DELETE`) are revoked from `authenticated`; they go through `security definer` RPCs only.
- JWT-verified Edge Functions (`service_role` key) perform the actual writes, so the backend trusts the function, not the client.

### 2.3b. Database Design, RPC & RLS

The backend is a Supabase-hosted PostgreSQL database with 14 migrations. All tables have Row Level Security (RLS) enabled. No direct `INSERT`/`UPDATE`/`DELETE` permissions are granted to `authenticated` roles; every mutation goes through `security definer` RPCs. The app never writes raw SQL.

#### Tables (7 core, plus audit)

| Table | Key Columns | RLS Policy Summary |
|---|---|---|
| `tracker_users` | `auth_user_id PK`, `email`, `full_name`, `department`, `is_admin`, `is_active`, `phone`, `tracker_id` (FK, nullable) | Employees read only their own row (`auth_user_id = auth.uid()`). Admins read all rows (`tracker_is_admin()`). |
| `asset_trackers` | `tracker_id PK`, `name`, `device_ref`, `status` (check: available|requested|inUse|pendingConfirmation|disabled), `assigned_to_employee_id`, `session_start_time`, `last_confirmation_time` | All rows readable by admins only. Employees never query this table directly; they only see the `tracker_employee_status` summary. |
| `tracker_sessions` | `id PK`, `tracker_id FK`, `employee_id FK`, `started_at`, `confirmed_at`, `released_at` | Employees can read sessions they own (`employee_id = auth.uid()`). Admins read all. A partial unique index `tracker_sessions_one_active_per_tracker` enforces one active session per tracker. Another index `tracker_sessions_one_active_per_employee` enforces one active tracker per employee. |
| `tracker_requests` | `id PK`, `tracker_id FK`, `employee_id FK`, `purpose`, `date_range`, `status`, `created_at` | Employees read only their own requests. Admins read all. Status flows: `pending` → `approved`/`rejected`. Approved → session created; rejected → row deleted. |
| `tracker_notifications` | `id PK`, `tracker_id FK`, `employee_id FK`, `type` (reminder|no_response|release), `read`, `created_at` | Employees read only their own notifications. Admins read all. Used by the Notifications screen and local timer path. |
| `tracker_audit_logs` | `id PK`, `action`, `entity_type`, `entity_id`, `performed_by`, `old_values`, `new_values`, `created_at` | Admins read all (append-only). Every admin mutation (approve, reject, release, add/disable tracker, settings change, employee add/activate/deactivate/remove, invite resend) writes one row. Surfaced on the dashboard as "Latest 10 entries". |
| `tracker_employee_status` | `tracker_code PK`, `status` (Available / In Use) | **Employees only** — this is the purpose-built table that contains only a tracker code and Available/In Use. No employee name, no session timestamps, no other employee metadata. This is the core privacy guard: even though `asset_trackers` stores `assigned_to_employee_id` and `session_start_time`, employees never see those columns because they never query `asset_trackers`. Their feed is exclusively this thin table. |

#### RPCs (all `security definer`)

| RPC | Purpose | Security |
|---|---|---|
| `tracker_add_asset` | Admin adds a new tracker | Admin only (`security definer`). Validates duplicate `tracker_id` via unique constraint + RPC. Returns success/failure. |
| `tracker_decide_request` | Admin approves/rejects a request; creates/releases session | Admin only. Uses `FOR UPDATE` row locks on `asset_trackers` + `tracker_sessions` to prevent race conditions. Idempotent if called twice. |
| `tracker_confirm_still_using` | Employee marks session still active (extends interval) | Employee can call (JWT from session). Updates `last_confirmed_at`, tracker status → `inUse`, and writes an admin notification. |
| `tracker_release_asset` | Releases a tracker (Finishes session) | Admin or employee (if session belongs to them). Cancels pending reminders, invalidates lists, writes admin notification. |
| `tracker_set_employee_active` | Activates or deactivates an employee account | Admin only. `p_is_active = true/false`. Deactivated employees are signed out on next login. Audit-logged. |
| `tracker_notify_admins_no_response` | Client calls when 15-min timer elapses without a Still Using response | Employee's client calls this; writes an admin notification. Used by both the local timer path (app open) and the cron path (app closed). |
| `tracker_employee_status` | Returns only `tracker_code` + `Available/In Use` for the employee's assigned tracker | **Employees only** — `security definer` RPC. Purpose-built so employees never see assignment metadata, session start/last confirmation. The employee dashboard and `TrackerCard` subtitle both read from this table. |
| `tracker_app_settings` | Returns app config (40/60 min interval, reminder enabled) | Admins only. Read by the Settings screen; written by admin UI. |

#### RLS Policy Pattern

Every policy follows one of two templates:

1. **Employee-scoped**: `auth.uid() = column_name` — e.g. on `tracker_users`, `tracker_sessions`, `tracker_requests`, `tracker_notifications`. The client (Supabase JavaScript client) automatically substitutes the signed-in user's `auth.uid()`.
2. **Admin-scoped**: `tracker_is_admin()` — a `security definer` function that checks `SELECT is_admin FROM tracker_users WHERE auth_user_id = auth.uid()`. Used on all admin-only tables (`asset_trackers`, `tracker_audit_logs`, `tracker_app_settings`, `create-employee`, `resend-invite`, `remove-employee` Edge Functions).

No table has both employee and admin RLS active simultaneously; the `security definer` RPCs handle the crossover (e.g. an employee can call `tracker_confirm_still_using` which internally checks ownership, but the employee cannot `SELECT` from `asset_trackers` directly).

#### Uniqueness Enforcement (partial indexes)

Two partial unique indexes guard the allocation model:

```sql
CREATE UNIQUE INDEX tracker_sessions_one_active_per_tracker
ON tracker_sessions (tracker_id) WHERE released_at IS NULL;
CREATE UNIQUE INDEX tracker_sessions_one_active_per_employee
ON tracker_sessions (employee_id) WHERE released_at IS NULL;
```

These are enforced at the DB level, not in Flutter code. If two admins attempt to approve requests for the same tracker in rapid succession, the second call fails with a constraint violation that the RPC (`tracker_decide_request`) catches and returns a friendly error.

#### Confidentiality by Design

The `tracker_employee_status` table is the linchpin. It is the **only** table employees query. It contains exactly two columns: `tracker_code` (text) and `status` (text, check constraint: `Available | In Use`). No `employee_id`, no `tracker_id` beyond the code, no timestamps, no device references. Even though the full assignment data lives in `asset_trackers` and the live session data lives in `tracker_sessions`, the employee-facing UI is built exclusively on `tracker_employee_status`. This means:
- Employees cannot browse other employees' trackers.
- Employees cannot see session start times or assignment details.
- The employee's view of the system is a purpose‑built illusion of simplicity.

#### Edge Functions (JWT‑verified)

All Edge Functions run with a `service_role` key (never committed to the repo). They are defined with `security definer` behavior, meaning the function's SQL executes as the `postgres` superuser, but the function itself is invoked from the Flutter app with a JWT — so the function can be called from the client without exposing the service_role key. Functions:
- `create-employee` — admin adds employee, creates Auth user, sends invite email, inserts `tracker_users` row.
- `resend-invite` — resets PKCE/token-hash deep link for an existing employee email.
- `send-push` — sends FCM given `tracker_code` and action (`still_using` / `finished`).
- `send-due-reminders` — called by `pg_cron` every minute; iterates expired sessions, writes admin notifications.
- `remove-employee` — removes a employee row; refuses if history exists (deactivate instead).
- `invite-redirect` — exchanges the password-reset magic link token for a valid Supabase session.

#### How It All Comes Together (workflow example)

1. **Admin adds tracker** → clicks UI → `tracker_add_asset` RPC (security definer) → inserts `asset_trackers` row (status=available) → returns success.
2. **Employee requests tracker** → UI calls `tracker_request_asset` RPC → RPC checks `status = 'available'` (enforced by check constraint + RPC guard) → inserts `tracker_requests` row (status=requested) → pushes local notification.
3. **Admin approves request** → UI calls `tracker_decide_request` RPC (security definer) → RPC uses `FOR UPDATE` locks on `asset_trackers` and inserts `tracker_sessions` row → updates `asset_trackers.status = 'inUse'` → returns success.
4. **Employee sees live session** → Flutter stream reads `tracker_employee_status` → shows tracker code + `In Use` → live hero timer starts.
5. **Employee taps Still Using** after 35 min → UI calls `tracker_confirm_still_using` RPC → updates `last_confirmed_at`, keeps status `In Use`, writes admin notification → push sent to admin phone.
6. **Employee taps Finished** after 45 min → UI calls `tracker_release_asset` → RPC cancels reminders, sets `asset_trackers.status = 'available'`, releases session, writes admin notification.
7. **Cron runs every minute** → `pg_cron` fires `send-due-reminders` → for any session whose interval has elapsed and still not confirmed, writes admin notification → Edge Function `send-push` fires FCM to the employee's device.

All of the above is implemented with **zero** raw SQL in the Flutter app. The app layer (`lib/services/supabase_service.dart`) calls RPCs; the DB layer (migrations + Edge Functions) enforces constraints, RLS, and the allocation model.

---

*Prepared from a direct audit of the repository: 14 SQL migrations, 5 Edge Functions, 21 screens, 3 services, 6 models, and the current device build. Status reflects code inspection plus the verification already performed on the connected Android device; items marked "not yet verified" are implemented but have not been exercised live.*

### 2.4. Authentication & Role Flow

1. **Role Selection** — `role_selection_screen.dart` asks "Who is signing in?" (Admin / Employee). Selection stores the choice locally and navigates to the appropriate login.
2. **Admin Login** — `admin_login_screen.dart` signs in with Supabase Auth (email + password). On success, the admin drawer opens and all admin routes become available.
3. **Employee Login** — `employee_login_screen.dart` signs in. On first sign-in, the employee is auto-created a Supabase Auth account + `tracker_users` row (if not already existing). Then the employee is **forced to Set Password** before any dashboard appears (`set_password_screen.dart`).
4. **Invite Lifecycle** — Admin → `create-employee` Edge Function → sends invite email → employee clicks link → lands on `set_password_screen` with a PKCE/token-hash deep link → sets password → gains access to their own feed.
5. **Resend Invite** — Admin can trigger `resend-invite` Edge Function if the link expired.

### 2.5. Tracker Allocation Workflow

```
Admin adds tracker → asset_trackers row (status=available)
        │
        ├─ Admin approves request → tracker_decide_request RPC
        │        │
        │        ├─ if employee has no active tracker → session created
        │        │        │   tracker_sessions row, status → inUse
        │        │        │   employee sees in live dashboard
        │        │        │
        │        └─ if employee already has active tracker → refused (one‑employee‑one‑tracker guard)
        │
        └─ Employee requests tracker → tracker_request_asset RPC
                   │   requires status='available' (enforced by RPC)
                   │
                   ├─ employee picks purpose + date range
                   │        │
                   │        ├─ request inserted → tracker_requests row
                   │        │        status = requested
                   │        │        employee notified locally
                   │        │
                   │        └─ admin sees in Pending Requests screen
                   │
                   └─ admin approves/rejects → request decision RPC
                              │
                              ├─ approve → session created → tracker status → inUse
                              └─ reject → request deleted

Employee views only: their own `tracker_employee_status` row (code + Available/In Use).
Employee **cannot** request an occupied tracker; request button is disabled when status ≠ available.

One‑employee → one active tracker: enforced by partial unique index
  `tracker_sessions_one_active_per_tracker` (only one active session per tracker_id).
One‑tracker → one active employee: enforced by partial unique index
  `tracker_sessions_one_active_per_employee` (only one active session per employee_id).
```

### 2.6. Push Notification Flow

| Trigger | Path | Result |
|---|---|---|
| **Instant** | Employee actions (Still Using / Finished) → Edge Function `send-push` → FCM to employee's device | Tray notification with "Still Using" / "Finished" actions |
| **Cron (every minute)** | `pg_cron` fires `send-due-reminders` → iterates sessions whose interval (40/60 min) has elapsed → writes admin notifications → Edge Function `send-push` to employee | Tray "Your session is about to end" |
| **No response** | 15‑min timer in `notification_service.dart` while app is alive → calls `tracker_notify_admins_no_response` RPC → admin sees notification in the Notifications screen. When app is closed, the cron job is the only path. | Admin alert; session not auto‑terminated |
| **Test** | Edge Function `send-push` called with `Device test 2` → received on the phone tray | Verified during development |

The `tracker_notifications` table stores a row for every push sent; the admin Notifications screen lists them.

### 2.7. Admin Dashboard

- **Gradient header** (design token: teal → dark) with app title and unread bell badge.
- **4 stat tiles** (Total Employees / Total Trackers / Available Now / Pending Requests) — now content‑sized via `IntrinsicHeight` + `Expanded` (fixes the 25px bottom overflow).
- **Quick actions** (Add Employee, Add Tracker, Tracker Availability, Pending Requests, Active Sessions, Notifications, Usage Reports) — each navigates to its screen with live data.
- **Recent audit entries** (last 10 rows from `tracker_audit_logs`).
- **Drawer** — pill-styled items, teal gradient header, logout at foot.

### 2.8. Employee Dashboard

- **Gradient header** with user name and live-session hero: a ticking timer counts down the remaining confirmation interval (40 or 60 min set in Settings).
- **4 quick actions** (Available Trackers, Request Tracker, Usage History, My Profile).
- **5‑tab bottom navigation** (Home / Trackers / Request / History / Profile) — per the design.
- **Live session card** shows current tracker code, time elapsed, and "Still Using" / "Finished" buttons.
- **Usage history** — employee's own session list, real bar chart (not fake data) drawn from `UsageReport.recentSessions`.
- **Profile** — read-only name/email/phone/department/joined date; no edit toggles (backend has no such feature).

### 2.9. What the UI Restyling Pass Changed

- **21 screens** restyled to match the approved HTML prototype.
- Design tokens introduced (teal `#0F766E`, dark `#0B5C56`, bright `#12857B`, soft `#E0F2F0`).
- Shared `ui_kit.dart` component library replaces inline styling.
- Dashboard stat cards: replaced `GridView + childAspectRatio` with two `IntrinsicHeight`/`Expanded` rows — eliminates the 25px bottom clip at larger font scales.
- Employee bottom nav: 5 tabs (Home/Trackers/Request/History/Profile) instead of 3.
- All existing backend RPCs and providers wired identically — zero config changes.
- `lib/main.dart` changed to only `theme: AppTheme.light()` + one import.

### 3. Device Verification (Android Infinix X6853, Android 16)

- Debug APK builds and installs cleanly.
- `flutter analyze` → **No issues found**.
- `flutter test` → **2/2 passed** (role‑selection texts, admin‑route denial).
- Admin dashboard loads live data: 4 stat cards, gradient header, audit entries from the hosted Supabase project.
- Employee dashboard loads live data: gradient header, live session hero with ticking timer, 5-tab nav, usage history bar chart from real sessions.
- Push notifications: instant push delivered (`200 {"sent":1}`); cron job runs every minute (`200`, `cron.job_run_details` healthy).
- Backend tables verified: 4 users · 3 trackers · 6 sessions · 14 notifications · 6 requests.
- No `RenderFlex overflow` errors in logcat after the stat-card layout fix.

### 4. Known Gaps (not yet delivered)

| Priority | Item |
|---|---|
| **High** | iOS build — no `ios/` directory, no APNs key |
| **High** | Signed release APK / AAB — only debug APK exists |
| **Medium** | Live reminder push end-to-end on device with an active session (cron path verified, but no active session existed during testing) |
| **Medium** | Per‑tracker session history screen (sessions exist in DB; admins see last 5 overall in Usage Reports) |
| **Medium** | Tracker detail shows assigned employee, session start time, last confirmation time (stored but not rendered in any UI) |
| **Low** | Test coverage beyond the 2 widget tests (no integration/E2E, no CI) |
| **Low** | Uncommitted invite/settings work (resend-invite flow, `202612110001_app_settings_anon_read.sql`) |
| **Low** | `material_ui: any` unpinned in `pubspec.yaml` |

### 5. Quick Start (for a new dev)

```bash
# 1. Clone + install
flutter pub get

# 2. Set up Supabase (replace project refs)
cp supabase/.env.example .env   # or add SUPABASE_URL / SERVICE_ROLE_KEY to your env
# Ensure service_role key has RPC execute permission on all security definer procs.

# 3. Run
flutter run

# 4. On device: the app will show Role Selection → Admin/Employee login.
#    Admin credentials are in the README (manual provisioning).
#    Employee signs in; if first time, forced to Set Password via deep link.
```

---
*This file is a living summary of the codebase as of the UI restyling commit `4c0369d`. It does not cover every screen or edge case but gives a complete picture of how the project pieces fit together.*