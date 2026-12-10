// Tracker model — one row per tracker in the Supabase `asset_trackers`
// table. `id` is the uuid primary key; `trackerId` (e.g. TRK-101) is the
// unique human-readable code shown in the UI.
// Status rules (enforced in SupabaseService before writing, and by the
// database partial unique index for active sessions):
//   - one tracker -> one employee at a time
//   - one employee -> one active session at a time
enum TrackerStatus {
  available,
  requested,
  inUse,
  pendingConfirmation,
  disabled,
}

extension TrackerStatusX on TrackerStatus {
  /// Exact string stored in Supabase.
  String get value => name;

  /// Label matching the UI prototype (Available / In Use / ...).
  /// Note: the UI prototype used 'Maintenance' for out-of-service
  /// trackers; the backend uses 'disabled' for that state.
  String get label {
    switch (this) {
      case TrackerStatus.available:
        return 'Available';
      case TrackerStatus.requested:
        return 'Requested';
      case TrackerStatus.inUse:
        return 'In Use';
      case TrackerStatus.pendingConfirmation:
        return 'Pending Confirmation';
      case TrackerStatus.disabled:
        return 'Disabled';
    }
  }

  static TrackerStatus fromString(String value) {
    return TrackerStatus.values.firstWhere(
      (s) => s.name == value,
      orElse: () => TrackerStatus.available,
    );
  }
}

class Tracker {
  /// asset_trackers.id (uuid).
  final String id;

  /// Human-readable code, e.g. 'TRK-101' (asset_trackers.tracker_id).
  final String trackerId;
  final String name;
  final String? deviceRef;
  final String model;
  final String serial;
  final String category;
  final TrackerStatus status;

  /// tracker_users.auth_user_id of the employee using it (null when free).
  final String? assignedToEmployeeId;
  final DateTime? sessionStartTime;
  final DateTime? lastConfirmationTime;
  final DateTime createdAt;

  const Tracker({
    required this.id,
    required this.trackerId,
    required this.name,
    this.deviceRef,
    required this.model,
    required this.serial,
    required this.category,
    required this.status,
    this.assignedToEmployeeId,
    this.sessionStartTime,
    this.lastConfirmationTime,
    required this.createdAt,
  });

  bool get isAvailable => status == TrackerStatus.available;
  bool get isInUse => status == TrackerStatus.inUse;

  factory Tracker.fromJson(Map<String, dynamic> json) {
    return Tracker(
      id: json['id'] as String? ?? '',
      trackerId: json['tracker_id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      deviceRef: json['device_ref'] as String?,
      model: json['model'] as String? ?? '',
      serial: json['serial'] as String? ?? '',
      category: json['category'] as String? ?? '',
      status:
          TrackerStatusX.fromString(json['status'] as String? ?? 'available'),
      assignedToEmployeeId: json['assigned_to_employee_id'] as String?,
      sessionStartTime: json['session_start_time'] == null
          ? null
          : DateTime.tryParse(json['session_start_time'] as String),
      lastConfirmationTime: json['last_confirmation_time'] == null
          ? null
          : DateTime.tryParse(json['last_confirmation_time'] as String),
      createdAt: DateTime.tryParse(json['created_at'] as String? ?? '') ??
          DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'tracker_id': trackerId,
      'name': name,
      'device_ref': deviceRef,
      'model': model,
      'serial': serial,
      'category': category,
      'status': status.value,
      'assigned_to_employee_id': assignedToEmployeeId,
      'session_start_time': sessionStartTime?.toIso8601String(),
      'last_confirmation_time': lastConfirmationTime?.toIso8601String(),
    };
  }

  Tracker copyWith({
    String? id,
    String? trackerId,
    String? name,
    String? deviceRef,
    String? model,
    String? serial,
    String? category,
    TrackerStatus? status,
    String? assignedToEmployeeId,
    DateTime? sessionStartTime,
    DateTime? lastConfirmationTime,
    DateTime? createdAt,
    bool clearAssignment = false,
  }) {
    return Tracker(
      id: id ?? this.id,
      trackerId: trackerId ?? this.trackerId,
      name: name ?? this.name,
      deviceRef: deviceRef ?? this.deviceRef,
      model: model ?? this.model,
      serial: serial ?? this.serial,
      category: category ?? this.category,
      status: status ?? this.status,
      assignedToEmployeeId: clearAssignment
          ? null
          : (assignedToEmployeeId ?? this.assignedToEmployeeId),
      sessionStartTime: sessionStartTime ?? this.sessionStartTime,
      lastConfirmationTime:
          lastConfirmationTime ?? this.lastConfirmationTime,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Tracker &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          trackerId == other.trackerId &&
          name == other.name &&
          deviceRef == other.deviceRef &&
          model == other.model &&
          serial == other.serial &&
          category == other.category &&
          status == other.status &&
          assignedToEmployeeId == other.assignedToEmployeeId &&
          sessionStartTime == other.sessionStartTime &&
          lastConfirmationTime == other.lastConfirmationTime;

  @override
  int get hashCode => Object.hash(
        id,
        trackerId,
        name,
        deviceRef,
        model,
        serial,
        category,
        status,
        assignedToEmployeeId,
        sessionStartTime,
        lastConfirmationTime,
      );
}
