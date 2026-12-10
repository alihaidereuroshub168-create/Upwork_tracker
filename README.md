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
Or open the folder in VS Code / Android Studio and press Run. Sign-in requires accounts configured in Supabase Auth.

## Structure
- `lib/main.dart` — MaterialApp, Material 3 theme (teal #0F766E, bg #F7F9FC)
- `lib/app_routes.dart` — named routes for every screen
- `lib/widgets/` — app_drawer, stat_card, tracker_card (+ StatusChip), section_title
- `lib/screens/admin/` — 12 admin screens
- `lib/screens/employee/` — 8 employee screens
- `lib/screens/role_selection_screen.dart` — start screen

## Employee invitations
- Configure Supabase Auth email verification and SMTP delivery in the project dashboard.
- Deploy the admin-protected employee invitation function with `supabase functions deploy create-employee`.
- Admins can then add an employee in the app. Supabase sends the verification invitation; the app never handles the service-role key.
- Deploy `supabase/functions/remove-employee` with `supabase functions deploy remove-employee` to enable account removal. Employees with tracker history must be deactivated instead so audit and usage history are preserved.

## Database and production requirements
- The SQL migrations in `supabase/migrations` add atomic allocation actions, employee-safe tracker status reads, employee access controls, and a persistent 40/60-minute reminder setting.
- The hosted project's migration history is now reconciled: the first five local files use the same version IDs as the hosted history (`20261209024329`–`20261209024341`), and the newer migrations (`202612100001`–`202612100004`) are applied. Keep those version IDs stable; renaming an applied migration creates a history mismatch again.
- Apply future migrations with `supabase db push --remote=<project-ref>` after a `--dry-run`. Do not edit an already-applied migration file — add a new migration instead.
- Reminder notifications currently use device-local scheduling while the app process is active. Reliable reminders after the app is closed still require a server-side scheduler/Edge Function and configured FCM credentials. Do not treat the local timer as production delivery.
- Android is configured in this workspace. An iOS runner has not been scaffolded or validated yet.
