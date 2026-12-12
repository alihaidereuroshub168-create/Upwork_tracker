// TrackerSession model — one row per usage session in the Supabase
// `tracker_sessions` table. A session is created when an admin approves a
// request, and ends when the employee taps Finished or the admin releases
// the tracker. A session is NEVER ended automatically just because the
// employee missed a confirmation reminder (project spec).
//
// `trackerId` is the uuid of the row in asset_trackers (foreign key).
// The database has a partial unique index enforcing at most one ACTIVE
// session per tracker.
enum SessionStatus { active, finished, released }

extension SessionStatusX on SessionStatus {
  String get value => name;

  String get label {
    switch (this) {
      case SessionStatus.active:
        return 'Active';
      case SessionStatus.finished:
        return 'Finished';
      case SessionStatus.released:
        return 'Released';
    }
  }

  static SessionStatus fromString(String value) {
    return SessionStatus.values.firstWhere(
      (s) => s.name == value,
      orElse: () => SessionStatus.active,
    );
  }
}

class TrackerSession {
  final String id;
  final String employeeId;

  /// asset_trackers.id (uuid).
  final String trackerId;

  /// tracker_projects.id of the project this session is used for.
  final String? projectId;

  /// Project name snapshot taken when the session started.
  final String? projectName;
  final DateTime startTime;
  final DateTime? endTime;
  final DateTime lastConfirmedAt;
  final SessionStatus status;

  /// How many times the employee confirmed "Still Using".
  final int confirmationCount;

  const TrackerSession({
    required this.id,
    required this.employeeId,
    required this.trackerId,
    this.projectId,
    this.projectName,
    required this.startTime,
    this.endTime,
    required this.lastConfirmedAt,
    required this.status,
    required this.confirmationCount,
  });

  bool get isActive => status == SessionStatus.active;

  /// Duration so far (or total duration for a finished session).
  Duration get duration {
    final end = endTime ?? DateTime.now();
    return end.difference(startTime);
  }

  factory TrackerSession.fromJson(Map<String, dynamic> json) {
    return TrackerSession(
      id: json['id'] as String? ?? '',
      employeeId: json['employee_id'] as String? ?? '',
      trackerId: json['tracker_id'] as String? ?? '',
      projectId: json['project_id'] as String?,
      projectName: json['project_name'] as String?,
      startTime: DateTime.tryParse(json['start_time'] as String? ?? '') ??
          DateTime.now(),
      endTime: json['end_time'] == null
          ? null
          : DateTime.tryParse(json['end_time'] as String),
      lastConfirmedAt:
          DateTime.tryParse(json['last_confirmed_at'] as String? ?? '') ??
              DateTime.now(),
      status:
          SessionStatusX.fromString(json['status'] as String? ?? 'active'),
      confirmationCount: (json['confirmation_count'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'employee_id': employeeId,
      'tracker_id': trackerId,
      'project_id': projectId,
      'project_name': projectName,
      'start_time': startTime.toIso8601String(),
      'end_time': endTime?.toIso8601String(),
      'last_confirmed_at': lastConfirmedAt.toIso8601String(),
      'status': status.value,
      'confirmation_count': confirmationCount,
    };
  }

  TrackerSession copyWith({
    String? id,
    String? employeeId,
    String? trackerId,
    String? projectId,
    String? projectName,
    DateTime? startTime,
    DateTime? endTime,
    DateTime? lastConfirmedAt,
    SessionStatus? status,
    int? confirmationCount,
  }) {
    return TrackerSession(
      id: id ?? this.id,
      employeeId: employeeId ?? this.employeeId,
      trackerId: trackerId ?? this.trackerId,
      projectId: projectId ?? this.projectId,
      projectName: projectName ?? this.projectName,
      startTime: startTime ?? this.startTime,
      endTime: endTime ?? this.endTime,
      lastConfirmedAt: lastConfirmedAt ?? this.lastConfirmedAt,
      status: status ?? this.status,
      confirmationCount: confirmationCount ?? this.confirmationCount,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TrackerSession &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          employeeId == other.employeeId &&
          trackerId == other.trackerId &&
          projectId == other.projectId &&
          projectName == other.projectName &&
          startTime == other.startTime &&
          endTime == other.endTime &&
          lastConfirmedAt == other.lastConfirmedAt &&
          status == other.status &&
          confirmationCount == other.confirmationCount;

  @override
  int get hashCode => Object.hash(
        id,
        employeeId,
        trackerId,
        projectId,
        projectName,
        startTime,
        endTime,
        lastConfirmedAt,
        status,
        confirmationCount,
      );
}
