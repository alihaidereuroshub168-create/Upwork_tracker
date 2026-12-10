// TrackerRequest model — one row per request in the Supabase
// `tracker_requests` table. Created by an employee, decided (approved /
// rejected) by an admin (see SupabaseService.approveRequest /
// rejectRequest).
//
// `trackerId` is the uuid of the row in asset_trackers (foreign key).
// `trackerCode` is the human code (e.g. TRK-101) — it is NOT a column;
// it is filled in by the UI by looking the tracker up from
// trackersProvider, so the screens can keep showing 'TRK-101'.
enum RequestStatus { pending, approved, rejected }

extension RequestStatusX on RequestStatus {
  String get value => name;

  String get label {
    switch (this) {
      case RequestStatus.pending:
        return 'Pending';
      case RequestStatus.approved:
        return 'Approved';
      case RequestStatus.rejected:
        return 'Rejected';
    }
  }

  static RequestStatus fromString(String value) {
    return RequestStatus.values.firstWhere(
      (s) => s.name == value,
      orElse: () => RequestStatus.pending,
    );
  }
}

class TrackerRequest {
  final String id;
  final String employeeId;
  final String employeeName;

  /// asset_trackers.id (uuid).
  final String trackerId;
  final String trackerName;
  final String purpose;
  final DateTime fromDate;
  final DateTime toDate;
  final RequestStatus status;
  final DateTime requestedAt;
  final DateTime? decidedAt;
  final String? decidedBy;

  /// Human code (e.g. 'TRK-101'), filled in by the UI — not a column.
  final String? trackerCode;

  const TrackerRequest({
    required this.id,
    required this.employeeId,
    required this.employeeName,
    required this.trackerId,
    required this.trackerName,
    required this.purpose,
    required this.fromDate,
    required this.toDate,
    required this.status,
    required this.requestedAt,
    this.decidedAt,
    this.decidedBy,
    this.trackerCode,
  });

  factory TrackerRequest.fromJson(Map<String, dynamic> json) {
    return TrackerRequest(
      id: json['id'] as String? ?? '',
      employeeId: json['employee_id'] as String? ?? '',
      employeeName: json['employee_name'] as String? ?? '',
      trackerId: json['tracker_id'] as String? ?? '',
      trackerName: json['tracker_name'] as String? ?? '',
      purpose: json['purpose'] as String? ?? '',
      fromDate: DateTime.tryParse(json['from_date'] as String? ?? '') ??
          DateTime.now(),
      toDate: DateTime.tryParse(json['to_date'] as String? ?? '') ??
          DateTime.now(),
      status:
          RequestStatusX.fromString(json['status'] as String? ?? 'pending'),
      requestedAt:
          DateTime.tryParse(json['requested_at'] as String? ?? '') ??
              DateTime.now(),
      decidedAt: json['decided_at'] == null
          ? null
          : DateTime.tryParse(json['decided_at'] as String),
      decidedBy: json['decided_by'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'employee_id': employeeId,
      'employee_name': employeeName,
      'tracker_id': trackerId,
      'tracker_name': trackerName,
      'purpose': purpose,
      'from_date': fromDate.toIso8601String(),
      'to_date': toDate.toIso8601String(),
      'status': status.value,
      'requested_at': requestedAt.toIso8601String(),
      'decided_at': decidedAt?.toIso8601String(),
      'decided_by': decidedBy,
    };
  }

  TrackerRequest copyWith({
    String? id,
    String? employeeId,
    String? employeeName,
    String? trackerId,
    String? trackerName,
    String? purpose,
    DateTime? fromDate,
    DateTime? toDate,
    RequestStatus? status,
    DateTime? requestedAt,
    DateTime? decidedAt,
    String? decidedBy,
    String? trackerCode,
  }) {
    return TrackerRequest(
      id: id ?? this.id,
      employeeId: employeeId ?? this.employeeId,
      employeeName: employeeName ?? this.employeeName,
      trackerId: trackerId ?? this.trackerId,
      trackerName: trackerName ?? this.trackerName,
      purpose: purpose ?? this.purpose,
      fromDate: fromDate ?? this.fromDate,
      toDate: toDate ?? this.toDate,
      status: status ?? this.status,
      requestedAt: requestedAt ?? this.requestedAt,
      decidedAt: decidedAt ?? this.decidedAt,
      decidedBy: decidedBy ?? this.decidedBy,
      trackerCode: trackerCode ?? this.trackerCode,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TrackerRequest &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          employeeId == other.employeeId &&
          employeeName == other.employeeName &&
          trackerId == other.trackerId &&
          trackerName == other.trackerName &&
          purpose == other.purpose &&
          fromDate == other.fromDate &&
          toDate == other.toDate &&
          status == other.status &&
          requestedAt == other.requestedAt &&
          decidedAt == other.decidedAt &&
          decidedBy == other.decidedBy;

  @override
  int get hashCode => Object.hash(
        id,
        employeeId,
        employeeName,
        trackerId,
        trackerName,
        purpose,
        fromDate,
        toDate,
        status,
        requestedAt,
        decidedAt,
        decidedBy,
      );
}
