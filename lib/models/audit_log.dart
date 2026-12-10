// AuditLog model — one row per admin action in the Supabase
// `tracker_audit_logs` table. Written together with the action it
// records (see SupabaseService). Audit logs are admin-read-only in the
// app — nothing in the client edits or deletes them.
class AuditLog {
  final String id;
  final String adminId;
  final String adminName;
  final String action;
  final String details;

  /// Id of the thing the action was about (request id, tracker uuid...).
  final String? targetId;
  final DateTime createdAt;

  const AuditLog({
    required this.id,
    required this.adminId,
    required this.adminName,
    required this.action,
    required this.details,
    this.targetId,
    required this.createdAt,
  });

  factory AuditLog.fromJson(Map<String, dynamic> json) {
    return AuditLog(
      id: json['id'] as String? ?? '',
      adminId: json['admin_id'] as String? ?? '',
      adminName: json['admin_name'] as String? ?? '',
      action: json['action'] as String? ?? '',
      details: json['details'] as String? ?? '',
      targetId: json['target_id'] as String?,
      createdAt: DateTime.tryParse(json['created_at'] as String? ?? '') ??
          DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'admin_id': adminId,
      'admin_name': adminName,
      'action': action,
      'details': details,
      'target_id': targetId,
      'created_at': createdAt.toIso8601String(),
    };
  }

  AuditLog copyWith({
    String? id,
    String? adminId,
    String? adminName,
    String? action,
    String? details,
    String? targetId,
    DateTime? createdAt,
  }) {
    return AuditLog(
      id: id ?? this.id,
      adminId: adminId ?? this.adminId,
      adminName: adminName ?? this.adminName,
      action: action ?? this.action,
      details: details ?? this.details,
      targetId: targetId ?? this.targetId,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AuditLog &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          adminId == other.adminId &&
          adminName == other.adminName &&
          action == other.action &&
          details == other.details &&
          targetId == other.targetId &&
          createdAt == other.createdAt;

  @override
  int get hashCode => Object.hash(
        id,
        adminId,
        adminName,
        action,
        details,
        targetId,
        createdAt,
      );
}
