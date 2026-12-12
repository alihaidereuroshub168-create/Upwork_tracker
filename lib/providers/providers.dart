// Riverpod providers — the only place screens should get backend data.
// Screens watch these providers; they never call Supabase directly.
// Uses the flutter_riverpod 3.x API: Provider, StreamProvider,
// StreamProvider.family, FutureProvider.family and NotifierProvider.
// (StateProvider was moved to package:flutter_riverpod/legacy.dart in
// Riverpod 3 — this project uses the Notifier API instead.)
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/app_notification.dart';
import '../models/app_user.dart';
import '../models/audit_log.dart';
import '../models/tracker.dart';
import '../models/tracker_employee_status.dart';
import '../models/tracker_project.dart';
import '../models/tracker_request.dart';
import '../models/tracker_reservation.dart';
import '../models/tracker_session.dart';
import '../models/tracker_want_request.dart';
import '../services/auth_service.dart';
import '../services/notification_service.dart';
import '../services/supabase_service.dart';

// Services (single shared instance each) ----------------------------------
final authServiceProvider = Provider<AuthService>((ref) => AuthService());

final supabaseServiceProvider =
    Provider<SupabaseService>((ref) => SupabaseService());

final notificationServiceProvider = Provider<NotificationService>((ref) {
  return NotificationService(store: ref.watch(supabaseServiceProvider));
});

// Auth ----------------------------------------------------------------------
/// Raw Supabase user (null when signed out).
final authStateProvider = StreamProvider<User?>((ref) {
  return ref.watch(authServiceProvider).authStateChanges;
});

/// Signed-in user's profile from tracker_users (null when signed out).
final currentAppUserProvider = StreamProvider<AppUser?>((ref) {
  return ref.watch(authServiceProvider).currentAppUser;
});

// Trackers ------------------------------------------------------------------
/// Projects used by the start dialog (active projects for employees).
final projectsProvider = StreamProvider<List<TrackerProject>>((ref) {
  return ref.watch(supabaseServiceProvider).projectsStream();
});

final trackersProvider = StreamProvider<List<Tracker>>((ref) {
  return ref.watch(supabaseServiceProvider).trackersStream();
});

final availableTrackersProvider = StreamProvider<List<Tracker>>((ref) {
  return ref.watch(supabaseServiceProvider).availableTrackersStream();
});

final employeeTrackersProvider = StreamProvider<List<Tracker>>((ref) {
  return ref.watch(supabaseServiceProvider).employeeTrackersStream();
});

/// Employee-safe feed used by the redesigned Trackers screen
/// (code + status + task name + reservation window only).
final employeeTrackerFeedProvider =
    StreamProvider<List<TrackerEmployeeStatus>>((ref) {
  return ref.watch(supabaseServiceProvider).employeeTrackerFeedStream();
});

/// Release requests waiting for the signed-in holder's Accept / Reject.
final holderWantRequestsProvider =
    StreamProvider.family<List<TrackerWantRequest>, String>((ref, holderId) {
  return ref
      .watch(supabaseServiceProvider)
      .holderWantRequestsStream(holderId);
});

/// Release requests this employee has sent (Request / Requested state).
final sentWantRequestsProvider =
    StreamProvider.family<List<TrackerWantRequest>, String>(
        (ref, requesterId) {
  return ref
      .watch(supabaseServiceProvider)
      .sentWantRequestsStream(requesterId);
});

/// Reservations: own rows for an employee, every row for an admin.
final reservationsProvider =
    StreamProvider<List<TrackerReservation>>((ref) {
  return ref.watch(supabaseServiceProvider).reservationsStream();
});

/// All requests (admin only) — supplies task names for in-use trackers.
final allRequestsProvider = StreamProvider<List<TrackerRequest>>((ref) {
  return ref.watch(supabaseServiceProvider).allRequestsStream();
});

/// One tracker by its asset_trackers.id uuid (null when not found).
final trackerByIdProvider =
    FutureProvider.family<Tracker?, String>((ref, trackerRowId) {
  return ref.watch(supabaseServiceProvider).getTrackerById(trackerRowId);
});

final employeeTrackerByIdProvider =
    FutureProvider.family<Tracker?, String>((ref, trackerRowId) {
  return ref
      .watch(supabaseServiceProvider)
      .getEmployeeTrackerById(trackerRowId);
});

// Admin lists ---------------------------------------------------------------
final allEmployeesProvider = StreamProvider<List<AppUser>>((ref) {
  return ref.watch(supabaseServiceProvider).allEmployeesStream();
});

final pendingRequestsProvider = StreamProvider<List<TrackerRequest>>((ref) {
  return ref.watch(supabaseServiceProvider).pendingRequestsStream();
});

final activeSessionsProvider = StreamProvider<List<TrackerSession>>((ref) {
  return ref.watch(supabaseServiceProvider).activeSessionsStream();
});

/// Latest admin actions for the Admin Dashboard "Recent Activity" list.
final recentAuditLogsProvider = StreamProvider<List<AuditLog>>((ref) {
  return ref.watch(supabaseServiceProvider).recentAuditLogsStream();
});

// Per-employee data (family = one stream per employee id) -------------------
final myRequestsProvider =
    StreamProvider.family<List<TrackerRequest>, String>((ref, employeeId) {
  return ref.watch(supabaseServiceProvider).myRequestsStream(employeeId);
});

final mySessionsProvider =
    StreamProvider.family<List<TrackerSession>, String>((ref, employeeId) {
  return ref.watch(supabaseServiceProvider).mySessionsStream(employeeId);
});

final myActiveSessionProvider =
    StreamProvider.family<TrackerSession?, String>((ref, employeeId) {
  return ref.watch(supabaseServiceProvider).myActiveSessionStream(employeeId);
});

final myNotificationsProvider =
    StreamProvider.family<List<AppNotification>, String>((ref, userId) {
  return ref.watch(supabaseServiceProvider).myNotificationsStream(userId);
});

/// Purpose text of the latest approved request for a session's employee +
/// tracker (shown on the Active Session screen).
final sessionPurposeProvider =
    FutureProvider.family<String?, ({String employeeId, String trackerId})>(
        (ref, args) {
  return ref.watch(supabaseServiceProvider).getSessionPurpose(
        employeeId: args.employeeId,
        trackerId: args.trackerId,
      );
});

final usageReportProvider =
    FutureProvider.family<UsageReport, String>((ref, period) {
  final days = period == 'Month' ? 30 : 7;
  return ref.watch(supabaseServiceProvider).getUsageReport(
        since: DateTime.now().subtract(Duration(days: days)),
      );
});

// Settings ------------------------------------------------------------------
/// Reminder interval in minutes, persisted in the settings table.
///
/// The fetch waits for a signed-in user. _ReminderWiring listens to this
/// provider from the very first frame, so without the guard it queried the
/// table with the ANON role before login — tracker_app_settings is readable
/// only by `authenticated`, so that raised "permission denied for table
/// tracker_app_settings" (42501). Riverpod kept the AsyncError for the rest of
/// the session, which is why Application Settings showed "Could not load
/// reminder settings" even for a signed-in admin. Watching the auth state also
/// refetches as soon as a session appears, and drops the cached error.
class ReminderIntervalNotifier extends AsyncNotifier<int> {
  static const _defaultInterval = 60;

  @override
  Future<int> build() async {
    final user = ref.watch(authStateProvider).value;
    // Nobody to remind yet; use the default until a session exists.
    if (user == null) return _defaultInterval;
    return ref.read(supabaseServiceProvider).getReminderInterval();
  }

  Future<void> set(int minutes) async {
    await ref.read(supabaseServiceProvider).setReminderInterval(minutes);
    state = AsyncData(minutes);
  }
}

final reminderIntervalProvider =
    AsyncNotifierProvider<ReminderIntervalNotifier, int>(
        ReminderIntervalNotifier.new);
