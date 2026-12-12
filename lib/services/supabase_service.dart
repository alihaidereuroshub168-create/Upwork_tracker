// SupabaseService — every read/write to the Supabase database goes
// through here. Tables (public schema, project "Upwork_Tracker"):
//   tracker_users, asset_trackers, tracker_requests, tracker_sessions,
//   tracker_notifications, tracker_audit_logs, tracker_fcm_tokens.
//
// Tracker allocation state changes use PostgreSQL RPCs so authorization,
// locking, audit logging, and related writes happen atomically on the server.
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

/// Simple report object returned by [SupabaseService.getUsageReport].
class UsageReport {
  /// employeeId -> {'name': String, 'sessions': int, 'totalMinutes': int}
  final Map<String, Map<String, Object>> perEmployee;

  /// trackerId (uuid) -> {'sessions': int, 'totalMinutes': int}
  final Map<String, Map<String, Object>> perTracker;

  final int totalSessions;
  final int totalMinutes;
  final List<TrackerSession> recentSessions;

  const UsageReport({
    required this.perEmployee,
    required this.perTracker,
    required this.totalSessions,
    required this.totalMinutes,
    required this.recentSessions,
  });
}

class SupabaseService {
  final SupabaseClient _client;

  SupabaseService({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  // Streams (real-time: the UI updates itself when Supabase changes) ----

  /// Projects the admin maintains. Employees see active projects only
  /// (RLS also hides inactive ones from them).
  Stream<List<TrackerProject>> projectsStream() {
    return _client
        .from('tracker_projects')
        .stream(primaryKey: ['id'])
        .order('name', ascending: true)
        .map((rows) => rows.map(TrackerProject.fromJson).toList());
  }

  Stream<List<Tracker>> trackersStream() {
    return _client
        .from('asset_trackers')
        .stream(primaryKey: ['id'])
        .order('tracker_id', ascending: true)
        .map((rows) => rows.map(Tracker.fromJson).toList());
  }

  Stream<List<Tracker>> availableTrackersStream() {
    return employeeTrackersStream().map((trackers) =>
        trackers.where((tracker) => tracker.isAvailable).toList());
  }

  Stream<List<Tracker>> employeeTrackersStream() {
    return _client
        .from('tracker_employee_status')
        .stream(primaryKey: ['id'])
        .order('tracker_code', ascending: true)
        .map((rows) => rows.map(_employeeTrackerFromStatusRow).toList());
  }

  /// Employee-safe feed: tracker code, status, task name and reservation
  /// window only. Never exposes holders, models, serials or locations.
  Stream<List<TrackerEmployeeStatus>> employeeTrackerFeedStream() {
    return _client
        .from('tracker_employee_status')
        .stream(primaryKey: ['id'])
        .order('tracker_code', ascending: true)
        .map((rows) => rows.map(TrackerEmployeeStatus.fromJson).toList());
  }

  /// Pending requests for the current holder (RLS already limits rows).
  ///
  /// Filtered in Dart, not with `.eq(...)`: Realtime validates a
  /// `postgres_changes` filter as the ANON role before the channel's access
  /// token is applied, so a filter on `holder_id` fails with "invalid column
  /// for filter holder_id" and no live updates arrive. RLS still limits the
  /// rows to this holder.
  Stream<List<TrackerWantRequest>> holderWantRequestsStream(String holderId) {
    return _client
        .from('tracker_want_requests')
        .stream(primaryKey: ['id'])
        .order('created_at', ascending: true)
        .map((rows) => rows
            .map(TrackerWantRequest.fromJson)
            .where((request) =>
                request.holderId == holderId && request.isPending)
            .toList());
  }

  /// Requests this employee has sent to a holder (filtered in Dart for the
  /// same Realtime/ANON filter reason as [holderWantRequestsStream]).
  Stream<List<TrackerWantRequest>> sentWantRequestsStream(String requesterId) {
    return _client
        .from('tracker_want_requests')
        .stream(primaryKey: ['id'])
        .order('created_at', ascending: true)
        .map((rows) => rows
            .map(TrackerWantRequest.fromJson)
            .where((request) => request.requesterId == requesterId)
            .toList());
  }

  /// Reservations. RLS returns only the signed-in employee's own rows; an
  /// admin receives every row (used for "Reserved for <name>").
  Stream<List<TrackerReservation>> reservationsStream() {
    return _client
        .from('tracker_reservations')
        .stream(primaryKey: ['tracker_id'])
        .map((rows) => rows.map(TrackerReservation.fromJson).toList());
  }

  /// Every request (admin only — RLS on tracker_requests). Used to show the
  /// task name of each in-use tracker and the usage report.
  Stream<List<TrackerRequest>> allRequestsStream() {
    return _client
        .from('tracker_requests')
        .stream(primaryKey: ['id'])
        .order('requested_at', ascending: false)
        .map((rows) => rows.map(TrackerRequest.fromJson).toList());
  }

  /// All employees, newest updates included.
  ///
  /// The role filter is applied in Dart instead of `.eq('role', ...)`:
  /// a server-side filter only delivers rows that MATCH, so a deleted
  /// employee (whose realtime DELETE payload carries just the primary
  /// key) or a role change never reaches the client and the list keeps
  /// showing the removed person.
  Stream<List<AppUser>> allEmployeesStream() {
    return _client
        .from('tracker_users')
        .stream(primaryKey: ['auth_user_id'])
        .order('name', ascending: true)
        .map((rows) => rows
            .map(AppUser.fromJson)
            .where((user) => user.role == UserRole.employee)
            .toList());
  }

  Stream<List<AppUser>> allAdminsStream() {
    return _client
        .from('tracker_users')
        .stream(primaryKey: ['auth_user_id'])
        .order('name', ascending: true)
        .map((rows) => rows
            .map(AppUser.fromJson)
            .where((user) => user.role == UserRole.admin)
            .toList());
  }

  /// Pending requests only, filtered in Dart for the same reason as
  /// [allEmployeesStream]: a row that stops being pending (approved or
  /// rejected) no longer matches a server-side status filter, so the
  /// client would never be told to drop it.
  Stream<List<TrackerRequest>> pendingRequestsStream() {
    return _client
        .from('tracker_requests')
        .stream(primaryKey: ['id'])
        .order('requested_at', ascending: false)
        .map((rows) => rows
            .map(TrackerRequest.fromJson)
            .where((request) => request.status == RequestStatus.pending)
            .toList());
  }

  Stream<List<TrackerRequest>> myRequestsStream(String employeeId) {
    return _client
        .from('tracker_requests')
        .stream(primaryKey: ['id'])
        .order('requested_at', ascending: false)
        .map((rows) => rows
            .map(TrackerRequest.fromJson)
            .where((request) => request.employeeId == employeeId)
            .toList());
  }

  /// Live sessions across all employees.
  ///
  /// Filtered in Dart rather than with `.eq('status', 'active')` so that a
  /// session released from another device (employee taps Finished, or an
  /// admin releases) arrives as an update and disappears from the list.
  Stream<List<TrackerSession>> activeSessionsStream() {
    return _client
        .from('tracker_sessions')
        .stream(primaryKey: ['id'])
        .order('start_time', ascending: false)
        .map((rows) => rows
            .map(TrackerSession.fromJson)
            .where((session) => session.status == SessionStatus.active)
            .toList());
  }

  Stream<List<TrackerSession>> mySessionsStream(String employeeId) {
    return _client
        .from('tracker_sessions')
        .stream(primaryKey: ['id'])
        .order('start_time', ascending: false)
        .map((rows) => rows
            .map(TrackerSession.fromJson)
            .where((session) => session.employeeId == employeeId)
            .toList());
  }

  /// The employee's current active session, if any (at most one exists).
  ///
  /// Status is filtered in Dart so an admin releasing the tracker from
  /// their device immediately clears the employee's LIVE card.
  Stream<TrackerSession?> myActiveSessionStream(String employeeId) {
    return _client
        .from('tracker_sessions')
        .stream(primaryKey: ['id'])
        .map((rows) {
          final active = rows
              .map(TrackerSession.fromJson)
              .where((session) =>
                  session.employeeId == employeeId &&
                  session.status == SessionStatus.active);
          return active.isEmpty ? null : active.first;
        });
  }

  Stream<List<AppNotification>> myNotificationsStream(String userId) {
    return _client
        .from('tracker_notifications')
        .stream(primaryKey: ['id'])
        .order('created_at', ascending: false)
        .map((rows) => rows
            .map(AppNotification.fromJson)
            .where((notification) => notification.userId == userId)
            .toList());
  }

  /// Latest admin actions, newest first (Admin Dashboard "Recent Activity").
  Stream<List<AuditLog>> recentAuditLogsStream({int limit = 10}) {
    return _client
        .from('tracker_audit_logs')
        .stream(primaryKey: ['id'])
        .order('created_at', ascending: false)
        .limit(limit)
        .map((rows) => rows.map(AuditLog.fromJson).toList());
  }

  // One-time reads ---------------------------------------------------------

  Future<Tracker?> getTrackerById(String trackerRowId) async {
    final row = await _client
        .from('asset_trackers')
        .select()
        .eq('id', trackerRowId)
        .maybeSingle();
    if (row == null) return null;
    return Tracker.fromJson(row);
  }

  Future<Tracker?> getEmployeeTrackerById(String trackerRowId) async {
    final row = await _client
        .from('tracker_employee_status')
        .select()
        .eq('id', trackerRowId)
        .maybeSingle();
    if (row == null) return null;
    return _employeeTrackerFromStatusRow(row);
  }

  Future<TrackerSession?> getSession(String sessionId) async {
    final row = await _client
        .from('tracker_sessions')
        .select()
        .eq('id', sessionId)
        .maybeSingle();
    if (row == null) return null;
    return TrackerSession.fromJson(row);
  }

  Tracker _employeeTrackerFromStatusRow(Map<String, dynamic> row) {
    return Tracker.fromJson(<String, dynamic>{
      'id': row['id'],
      'tracker_id': row['tracker_code'],
      'name': row['tracker_code'],
      'status': row['status'],
    });
  }

  Future<List<AppUser>> getAdmins() async {
    final rows = await _client
        .from('tracker_users')
        .select()
        .eq('role', UserRole.admin.value)
        .order('name', ascending: true);
    return (rows as List).map((r) => AppUser.fromJson(r)).toList();
  }

  /// The purpose text of the latest approved request for this employee +
  /// tracker (shown on the Active Session screen). Null when none exists.
  Future<String?> getSessionPurpose({
    required String employeeId,
    required String trackerId,
  }) async {
    final rows = await _client
        .from('tracker_requests')
        .select('purpose')
        .eq('employee_id', employeeId)
        .eq('tracker_id', trackerId)
        .eq('status', RequestStatus.approved.value)
        .order('requested_at', ascending: false)
        .limit(1);
    if ((rows as List).isEmpty) return null;
    return rows.first['purpose'] as String?;
  }

  Future<List<TrackerSession>> getMyUsageHistory(String employeeId) async {
    final rows = await _client
        .from('tracker_sessions')
        .select()
        .eq('employee_id', employeeId)
        .order('start_time', ascending: false);
    return (rows as List)
        .map((r) => TrackerSession.fromJson(r as Map<String, dynamic>))
        .toList();
  }

  Future<int> getReminderInterval() async {
    final row = await _client
        .from('tracker_app_settings')
        .select('reminder_interval_minutes')
        .eq('id', true)
        .single();
    final interval = row['reminder_interval_minutes'] as int;
    if (interval != 40 && interval != 60) {
      throw StateError('The configured reminder interval is invalid.');
    }
    return interval;
  }

  Future<void> setReminderInterval(int minutes) async {
    if (minutes != 40 && minutes != 60) {
      throw ArgumentError.value(minutes, 'minutes', 'Must be 40 or 60.');
    }
    await _client.rpc(
      'tracker_set_reminder_interval',
      params: <String, dynamic>{'p_minutes': minutes},
    );
  }

  /// Admin-only report: totals per employee and per tracker, computed in
  /// Dart from the sessions table. For a very large number of sessions
  /// this should move to a Postgres function — for this project (tens of
  /// employees) reading the table is fine.
  Future<UsageReport> getUsageReport({required DateTime since}) async {
    final sessionRows = await _client
        .from('tracker_sessions')
        .select()
        .gte('start_time', since.toIso8601String())
        .order('start_time', ascending: false);
    final userRows = await _client.from('tracker_users').select();

    final perEmployee = <String, Map<String, Object>>{};
    final perTracker = <String, Map<String, Object>>{};
    var totalMinutes = 0;

    final names = <String, String>{};
    for (final row in (userRows as List)) {
      final map = row as Map<String, dynamic>;
      names[map['auth_user_id'] as String? ?? ''] =
          (map['name'] as String?) ?? '';
    }

    for (final row in (sessionRows as List)) {
      final session = TrackerSession.fromJson(row as Map<String, dynamic>);
      final minutes = session.duration.inMinutes;
      totalMinutes += minutes;

      final emp = perEmployee.putIfAbsent(session.employeeId, () {
        return <String, Object>{
          'name': names[session.employeeId] ?? session.employeeId,
          'sessions': 0,
          'totalMinutes': 0,
        };
      });
      emp['sessions'] = (emp['sessions'] as int) + 1;
      emp['totalMinutes'] = (emp['totalMinutes'] as int) + minutes;

      final trk = perTracker.putIfAbsent(session.trackerId, () {
        return <String, Object>{'sessions': 0, 'totalMinutes': 0};
      });
      trk['sessions'] = (trk['sessions'] as int) + 1;
      trk['totalMinutes'] = (trk['totalMinutes'] as int) + minutes;
    }

    return UsageReport(
      perEmployee: perEmployee,
      perTracker: perTracker,
      totalSessions: (sessionRows as List).length,
      totalMinutes: totalMinutes,
      recentSessions: (sessionRows as List)
          .map((row) => TrackerSession.fromJson(row as Map<String, dynamic>))
          .toList(),
    );
  }

  // Admin writes -----------------------------------------------------------

  Future<String> addTracker(Tracker tracker) async {
    final result = await _client.rpc(
      'tracker_add_asset',
      params: <String, dynamic>{
        'p_tracker_id': tracker.trackerId,
        'p_name': tracker.name,
        'p_device_ref': tracker.deviceRef ?? '',
        'p_model': tracker.model,
        'p_serial': tracker.serial,
        'p_category': tracker.category,
        'p_status': tracker.status.value,
      },
    );
    if (result is! String || result.isEmpty) {
      throw StateError('The database did not return the tracker ID.');
    }
    return result;
  }

  /// Enable / disable a tracker (admin only). A disabled tracker can never
  /// be requested. Disabling a tracker that is in use does NOT end the
  /// session — release it first.
  Future<void> setTrackerDisabled(String trackerRowId, bool disabled) async {
    await _client.rpc(
      'tracker_set_tracker_disabled',
      params: <String, dynamic>{
        'p_tracker_id': trackerRowId,
        'p_disabled': disabled,
      },
    );
  }

  /// Mark a tracker as waiting for confirmation (reminder fired, no answer
  /// yet). The session itself stays ACTIVE — never auto-ended.
  Future<void> markTrackerPendingConfirmation(String sessionId) async {
    await _client.rpc(
      'tracker_mark_pending_confirmation',
      params: <String, dynamic>{'p_session_id': sessionId},
    );
  }

  // Employee request flow --------------------------------------------------

  /// Employee requests an available tracker.
  /// Database RPC validates availability, active sessions, and pending
  /// requests under a transaction. Returns the new request UUID.
  Future<String> requestTracker({
    required Tracker tracker,
    required String purpose,
    required DateTime fromDate,
    required DateTime toDate,
  }) {
    return requestTrackerById(
      trackerRowId: tracker.id,
      purpose: purpose,
      fromDate: fromDate,
      toDate: toDate,
    );
  }

  /// Same RPC as [requestTracker], addressed by the asset_trackers.id uuid
  /// (the employee feed only carries the row id).
  Future<String> requestTrackerById({
    required String trackerRowId,
    required String purpose,
    required DateTime fromDate,
    required DateTime toDate,
  }) async {
    final result = await _client.rpc(
      'tracker_request_asset',
      params: <String, dynamic>{
        'p_tracker_id': trackerRowId,
        'p_purpose': purpose,
        'p_from': fromDate.toIso8601String(),
        'p_to': toDate.toIso8601String(),
      },
    );
    if (result is! String || result.isEmpty) {
      throw StateError('The database did not return a tracker request ID.');
    }
    return result;
  }

  /// Start a tracker directly for the given project. The database checks
  /// availability, the one-tracker-per-employee rule, the 5-minute cooldown
  /// and the project, then creates the session atomically.
  Future<String> startSession({
    required String trackerRowId,
    required String projectId,
  }) async {
    final result = await _client.rpc(
      'tracker_start_session',
      params: <String, dynamic>{
        'p_tracker_id': trackerRowId,
        'p_project_id': projectId,
      },
    );
    if (result is! String || result.isEmpty) {
      throw StateError('The database did not return a session ID.');
    }
    return result;
  }

  /// Stop the employee's own session and free the tracker. The database
  /// starts the 5-minute cooldown for this employee + tracker.
  Future<void> stopSession(String sessionId) async {
    await _client.rpc(
      'tracker_stop_session',
      params: <String, dynamic>{'p_session_id': sessionId},
    );
  }

  /// Ask the employee currently using a tracker to release it, with a
  /// priority the holder sees on their Running screen.
  Future<String> requestTrackerRelease({
    required String trackerRowId,
    String priority = 'Medium',
  }) async {
    final result = await _client.rpc(
      'tracker_request_holder',
      params: <String, dynamic>{
        'p_tracker_id': trackerRowId,
        'p_priority': priority,
      },
    );
    if (result is! String || result.isEmpty) {
      throw StateError('The database did not return a request ID.');
    }
    return result;
  }

  /// Holder response to a release request. Accepting releases the tracker
  /// and reserves it for the requester for five minutes.
  Future<void> decideWantRequest({
    required String requestId,
    required bool accept,
  }) async {
    await _client.rpc(
      'tracker_decide_want_request',
      params: <String, dynamic>{
        'p_request_id': requestId,
        'p_accept': accept,
      },
    );
  }

  /// The database RPC atomically validates and approves the request,
  /// creates the session, notifies the employee, and writes the audit log.
  Future<String> approveRequest({
    required String requestId,
  }) async {
    final result = await _client.rpc(
      'tracker_decide_request',
      params: <String, dynamic>{
        'p_request_id': requestId,
        'p_approve': true,
      },
    );
    if (result is! String || result.isEmpty) {
      throw StateError('The database did not return an active session ID.');
    }
    return result;
  }

  /// Admin rejects a pending request. The tracker goes back to Available
  /// so another employee can request it.
  Future<void> rejectRequest({
    required String requestId,
  }) async {
    await _client.rpc(
      'tracker_decide_request',
      params: <String, dynamic>{
        'p_request_id': requestId,
        'p_approve': false,
      },
    );
  }

  /// Release a tracker: ends the active session and frees the tracker.
  /// The session UUID is validated against the current user or admin role.
  /// [releasedByAdmin] is true when the admin releases it manually,
  /// false when the employee taps Finished. The session status records
  /// which one happened ('released' vs 'finished').
  Future<void> releaseTracker({
    required String sessionId,
    bool releasedByAdmin = true,
  }) async {
    await _client.rpc(
      'tracker_release_asset',
      params: <String, dynamic>{
        'p_session_id': sessionId,
        'p_finished': !releasedByAdmin,
      },
    );
  }

  /// Employee taps "Still Using": refreshes the confirmation timestamp on
  /// BOTH the session and the tracker, bumps the counter, and moves the
  /// tracker back from Pending Confirmation to In Use.
  Future<void> confirmStillUsing(String sessionId) async {
    await _client.rpc(
      'tracker_confirm_still_using',
      params: <String, dynamic>{'p_session_id': sessionId},
    );
  }

  Future<void> notifyAdminsNoResponse(String sessionId) async {
    await _client.rpc(
      'tracker_notify_admins_no_response',
      params: <String, dynamic>{'p_session_id': sessionId},
    );
  }

  /// Mark one notification as read (the owner only — enforced by RLS).
  // Admin project list -----------------------------------------------------

  /// Add a project (admin only). Duplicate names are rejected by the RPC.
  Future<void> addProject(String name) async {
    await _client.rpc(
      'tracker_add_project',
      params: <String, dynamic>{'p_name': name.trim()},
    );
  }

  /// Enable or disable a project without deleting it (history keeps the
  /// project name snapshot on the session).
  Future<void> setProjectActive(String projectId, bool active) async {
    await _client.rpc(
      'tracker_set_project_active',
      params: <String, dynamic>{
        'p_project_id': projectId,
        'p_active': active,
      },
    );
  }

  Future<void> markNotificationRead(String notificationId) async {
    await _client
        .from('tracker_notifications')
        .update(<String, dynamic>{'is_read': true}).eq('id', notificationId);
  }

  Future<void> markAllNotificationsRead(String userId) async {
    await _client
        .from('tracker_notifications')
        .update(<String, dynamic>{'is_read': true})
        .eq('user_id', userId)
        .eq('is_read', false);
  }

  /// Save (or refresh) this device's Firebase Installation ID in
  /// `tracker_fcm_tokens` so the Push Edge Functions deliver to it.
  /// The table's composite primary key is (user_id, token), so upserting
  /// the same pair only refreshes updated_at. (`token` predates the FID
  /// API and now stores the installation ID.)
  Future<void> upsertFcmToken({
    required String userId,
    required String token,
    required String platform,
  }) async {
    await _client.from('tracker_fcm_tokens').upsert(
      <String, dynamic>{
        'user_id': userId,
        'token': token,
        'platform': platform,
        'updated_at': DateTime.now().toIso8601String(),
      },
      onConflict: 'user_id,token',
    );
  }

  /// Remove this device's installation ID when the user signs out, so the
  /// phone stops receiving that user's pushes.
  Future<void> removeFcmToken({
    required String userId,
    required String token,
  }) async {
    await _client
        .from('tracker_fcm_tokens')
        .delete()
        .eq('user_id', userId)
        .eq('token', token);
  }
}
