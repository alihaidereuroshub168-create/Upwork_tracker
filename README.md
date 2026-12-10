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

## Known gaps (not solved by this repo alone)
- **Usage reminders when the app is closed.** The Dart timer only runs while the app process is alive. Reliable background reminders need a scheduled Edge Function that reads `tracker_sessions` / `tracker_fcm_tokens` and sends FCM. FCM token registration is wired (`lib/services/notification_service.dart`); the server sender and its schedule are not deployed.
- **iOS.** Only an Android runner exists.

## Database and production requirements
- The SQL migrations in `supabase/migrations` add atomic allocation actions, employee-safe tracker status reads, employee access controls, and a persistent 40/60-minute reminder setting.
- The hosted project's migration history is now reconciled: the first five local files use the same version IDs as the hosted history (`20261209024329`–`20261209024341`), and the newer migrations (`202612100001`–`202612100004`) are applied. Keep those version IDs stable; renaming an applied migration creates a history mismatch again.
- Apply future migrations with `supabase db push --remote=<project-ref>` after a `--dry-run`. Do not edit an already-applied migration file — add a new migration instead.
- Reminder notifications currently use device-local scheduling while the app process is active. Reliable reminders after the app is closed still require a server-side scheduler/Edge Function and configured FCM credentials. Do not treat the local timer as production delivery.
- Android is configured in this workspace. An iOS runner has not been scaffolded or validated yet.
