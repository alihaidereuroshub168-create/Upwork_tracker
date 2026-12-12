// TrackerEmployeeStatus — one row of the employee-safe tracker feed
// (`tracker_employee_status`). Employees may only see the tracker code,
// its status, the project it is used for and when the session started;
// never the holder, model, serial or location.
import 'tracker.dart';

class TrackerEmployeeStatus {
  /// asset_trackers.id (uuid).
  final String id;

  /// Human-readable code, e.g. 'TRK-101'.
  final String trackerCode;
  final TrackerStatus status;

  /// Task name of the approved request that owns the active session
  /// (legacy field; the new flow uses [projectName]).
  final String? taskName;

  /// Project the active session is used for.
  final String? projectName;

  /// Real start time of the active session (null when available).
  final DateTime? startedAt;

  /// End of the reservation window. After a holder accepts a request, the
  /// tracker is held for that employee for 5 minutes.
  final DateTime? reservedUntil;

  /// The employee the tracker is held for (auth uid), if any.
  final String? reservedForEmployeeId;

  const TrackerEmployeeStatus({
    required this.id,
    required this.trackerCode,
    required this.status,
    this.taskName,
    this.projectName,
    this.startedAt,
    this.reservedUntil,
    this.reservedForEmployeeId,
  });

  bool get isAvailable => status == TrackerStatus.available;
  bool get isInUse => status == TrackerStatus.inUse;

  bool isReservedAt(DateTime now) =>
      reservedUntil != null && reservedUntil!.isAfter(now);

  /// True while the tracker is held for [employeeId].
  bool isReservedFor(String? employeeId, DateTime now) =>
      employeeId != null &&
      reservedForEmployeeId == employeeId &&
      isReservedAt(now);

  /// True while the tracker is held for someone else.
  bool isReservedForOthers(String? employeeId, DateTime now) =>
      isReservedAt(now) && reservedForEmployeeId != employeeId;

  factory TrackerEmployeeStatus.fromJson(Map<String, dynamic> json) {
    return TrackerEmployeeStatus(
      id: json['id'] as String? ?? '',
      trackerCode: json['tracker_code'] as String? ?? '',
      status: TrackerStatusX.fromString(json['status'] as String? ?? 'available'),
      taskName: json['task_name'] as String?,
      projectName: json['project_name'] as String?,
      startedAt: json['started_at'] == null
          ? null
          : DateTime.tryParse(json['started_at'] as String),
      reservedUntil: json['reserved_until'] == null
          ? null
          : DateTime.tryParse(json['reserved_until'] as String),
      reservedForEmployeeId:
          json['reserved_for_employee_id'] as String?,
    );
  }
}
