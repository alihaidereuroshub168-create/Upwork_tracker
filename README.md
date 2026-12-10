# Tracker Management

Company tracker lending app with two roles: **Admin** and **Employee**.
The app uses Supabase for authentication and tracker data, with Firebase for device notifications.

## Screens (21)
Role Selection (start) + 12 Admin + 8 Employee screens — see `lib/app_routes.dart` for the full route table.

- Admin: Login, Dashboard (Drawer nav), Employee Management, Add Employee, Tracker Management, Add Tracker, Tracker Availability, Pending Requests (Approve/Reject), Active Sessions, Notifications, Usage Reports, Application Settings.
- Employee: Login, Dashboard (BottomNavigationBar), Available Trackers, Request Tracker, Active Tracker Session, Usage Confirmation, My Usage History, My Profile.

## How to run
```bash
flutter pub get
flutter run
```
Or open the folder in VS Code / Android Studio and press Run. Sign-in requires accounts configured in Supabase Auth (see *First admin account* below).

## First admin account
There is no admin sign-up screen: admins are provisioned directly in Supabase.
1. **Authentication → Users → Add user** — create the admin with email + password (confirm the email). Copy the user's UUID.
2. Run this once in the SQL editor (replacing the values):
```sql
insert into public.tracker_users (auth_user_id, email, name, role, department, is_active)
values ('<auth-user-uuid>', 'admin@company.com', 'Admin Name', 'admin', 'Management', true);
```
3. Sign in on the app's Admin screen with that email and password. Admin access is enforced by RLS (`tracker_is_admin()`), not just by the UI.

## Structure
- `lib/main.dart` — MaterialApp, Material 3 theme (teal #0F766E, bg #F7F9FC)
- `lib/app_routes.dart` — named routes for every screen
- `lib/widgets/` — app_drawer, stat_card, tracker_card (+ StatusChip), section_title
- `lib/screens/admin/` — 12 admin screens
- `lib/screens/employee/` — 8 employee screens
- `lib/screens/role_selection_screen.dart` — start screen

## Employee invitations
- Deploy all three functions: `supabase functions deploy create-employee`, `supabase functions deploy invite-redirect`, and `supabase functions deploy remove-employee`.
- Admins add an employee in the app. The admin-protected `create-employee` function creates the Auth user and sends the invitation; the app never handles the service-role key.
- Deploy `supabase/functions/remove-employee` to enable account removal. Employees with tracker history must be deactivated instead so audit and usage history are preserved.

### Required Supabase dashboard settings (invite links will NOT work without these)
The invitation link opens the app through the `invite-redirect` Edge Function. It only carries a valid login when the email is sent by the templates in `supabase/templates/`, because Supabase's default template redirects with the token in the URL fragment, which Android and Gmail strip before the app can see it.

1. **Auth → URL Configuration**
   - Site URL: `https://pzluouqbuyobpfslheom.supabase.co`
   - Redirect URLs: add both
     - `https://pzluouqbuyobpfslheom.supabase.co/functions/v1/invite-redirect`
     - `com.example.tracker_app_ui_only://set-password`
2. **Auth → Email Templates → Invite user** — replace the message with the contents of `supabase/templates/invite.html` (subject suggestion: *Set your Upwork Tracker password*). Keep the `?token_hash={{ .TokenHash }}&type=invite` link exactly as written.
3. **Auth → Email Templates → Reset password** — replace the message with `supabase/templates/recovery.html` (subject: *Reset your Upwork Tracker password*).
4. **Auth → SMTP / Email** — configure custom SMTP. Supabase's built-in mailer only reliably delivers to project team members and is rate-limited.
5. Install the app on the employee's phone first. Tapping the email link then opens the app on *Set Password*; the app exchanges the one-time `token_hash`, the employee chooses a password, and the `needs_password_setup` flag is cleared.

If the email is still the default Supabase template, the relay shows an explicit "invitation could not be completed" page instead of opening a broken Set Password screen. The app also shows a "Link expired" screen (rather than failing silently) when a link arrives without a session.

## Push notifications (FCM)
The app receives real push notifications, not only local timers:

- On sign-in the client registers a Firebase Installation ID in `tracker_fcm_tokens` (`lib/services/notification_service.dart`) and removes it on sign-out.
- `send-due-reminders` (Edge Function) checks active sessions every run, pushes the 40/60-minute "Still Using / Finished" reminder even when the app is closed, and alerts admins after 15 unanswered minutes. It never ends a session.
- `send-push` (Edge Function) delivers an arbitrary notification to users and also accepts the payloads posted by the `tracker_notifications` INSERT trigger, so approvals, rejections and releases push instantly.
- Foreground pushes are displayed by the app; tapping a reminder opens Usage Confirmation, any other push opens the Notifications screen.

### 1. Configure Firebase credentials
Firebase Console → Project settings → Service accounts → *Generate new private key*. In the Supabase dashboard (or with the CLI) set:
```bash
supabase secrets set \
  FCM_PROJECT_ID=upworktracker-55fc1 \
  FCM_CLIENT_EMAIL=<client_email from the JSON> \
  FCM_PRIVATE_KEY="<private_key from the JSON, keep the \\n escapes>" \
  PUSH_WEBHOOK_SECRET=<random string> \
  REMINDER_CRON_SECRET=<random string>
```
`FCM_PRIVATE_KEY` must keep its `\n` sequences (the function turns them back into newlines). These values are server-only; never put them in the Flutter app. `PUSH_WEBHOOK_SECRET` and `REMINDER_CRON_SECRET` must match the Vault entries described in sections 3 and 4.

### 2. Deploy the functions and migration
```bash
supabase db push --remote=<project-ref>
supabase functions deploy send-push --no-verify-jwt
supabase functions deploy send-due-reminders --no-verify-jwt
```
`--no-verify-jwt` is required for the `pg_net` trigger and cron callers, which do not carry a Supabase JWT. Both functions authorize inside the code.

### 3. Schedule the reminder check
`202612110004_schedule_reminders.sql` schedules the reminder check every minute with `pg_cron` and `pg_net`. The URL and header secret are read from Supabase Vault, so store them once (use `vault.update_secret` if the names already exist):
```sql
select vault.create_secret('https://<project-ref>.supabase.co/functions/v1/send-due-reminders', 'reminder_cron_url');
select vault.create_secret('<REMINDER_CRON_SECRET>', 'reminder_cron_secret');
```
Until both exist `public.run_due_reminders()` returns null and sends nothing. Each run reports `remindersSent` and `noResponseSent`; check the last runs with:
```sql
select jobid, status, return_message, start_time from cron.job_run_details order by start_time desc limit 5;
select status_code, content from net._http_response order by created desc limit 5;
```

### 4. Instant pushes for in-app notifications
Approvals, rejections, releases and request alerts are written to `tracker_notifications` by the database RPCs. `202612110003_notification_push_webhook.sql` adds an `INSERT` trigger that forwards each row to `send-push` with `x-push-secret`. The URL and secret come from Vault, so store them once:
```sql
select vault.create_secret('https://<project-ref>.supabase.co/functions/v1/send-push', 'push_function_url');
select vault.create_secret('<PUSH_WEBHOOK_SECRET>', 'push_webhook_secret');
```
Use `vault.update_secret` if those names already exist. Until both are set the trigger is a no-op, so local and unconfigured databases do not call the hosted function. `type = reminder` and `type = no_response` rows are skipped because the scheduler already pushes those with the session data the action buttons need.

### 5. Validate the FCM secrets and send a test push
The `send-push` function has a dry-run and a test mode, so credentials can be checked without touching employee data.
```bash
# Validate only: mints an OAuth token from the service account, sends nothing.
curl -sS -X POST "https://<project-ref>.supabase.co/functions/v1/send-push" \
  -H "Authorization: Bearer <SERVICE_ROLE_KEY>" \
  -H "Content-Type: application/json" \
  -d '{"dryRun": true}'
# -> {"dryRun":true,"credentialsValid":true}

# Real test push to one employee (tracker_users.auth_user_id).
curl -sS -X POST "https://<project-ref>.supabase.co/functions/v1/send-push" \
  -H "Authorization: Bearer <SERVICE_ROLE_KEY>" \
  -H "Content-Type: application/json" \
  -d '{"test": true, "userId": "<auth-user-uuid>", "title": "Test notification", "body": "Push notifications are working."}'
# -> targets/sent/failed plus per-device FCM results

# Validate the target with FCM without showing a notification.
curl -sS -X POST "https://<project-ref>.supabase.co/functions/v1/send-push" \
  -H "Authorization: Bearer <SERVICE_ROLE_KEY>" \
  -H "Content-Type: application/json" \
  -d '{"test": true, "dryRun": true, "userId": "<auth-user-uuid>"}'
```
A `404` with `credentialsValid: true` means the secrets are fine but that user has no row in `tracker_fcm_tokens` yet: they must sign in on the app once. An admin's Supabase access token may be used instead of the service role key.

## Known gaps (not solved by this repo alone)
- **Deployment.** Push delivery only works after the secrets, functions, migration, and cron job above are configured in the hosted project; nothing can be deployed from the repository alone.
- **iOS.** Only an Android runner exists.

## Database and production requirements
- The SQL migrations in `supabase/migrations` add atomic allocation actions, employee-safe tracker status reads, employee access controls, and a persistent 40/60-minute reminder setting.
- The hosted project's migration history is now reconciled: the first five local files use the same version IDs as the hosted history (`20261209024329`–`20261209024341`), and the newer migrations (`202612100001`–`202612100004`) are applied. Keep those version IDs stable; renaming an applied migration creates a history mismatch again.
- Apply future migrations with `supabase db push --remote=<project-ref>` after a `--dry-run`. Do not edit an already-applied migration file — add a new migration instead.
- Reminder notifications use a device-local timer while the app is open and the `send-due-reminders` Edge Function while it is closed. The server path needs the FCM service-account secrets and the cron job described under *Push notifications* before it delivers anything.
- Android is configured in this workspace. An iOS runner has not been scaffolded or validated yet.
