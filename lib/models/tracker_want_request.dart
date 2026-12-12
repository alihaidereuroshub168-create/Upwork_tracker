// TrackerWantRequest — an employee asking the current holder to release a
// tracker. Created through tracker_request_holder(); the holder accepts or
// rejects through tracker_decide_want_request(). Only one PENDING request
// per employee per tracker is allowed (database unique index).
enum WantRequestStatus { pending, accepted, rejected, expired, cancelled }

extension WantRequestStatusX on WantRequestStatus {
  String get value => name;

  static WantRequestStatus fromString(String value) {
    return WantRequestStatus.values.firstWhere(
      (s) => s.name == value,
      orElse: () => WantRequestStatus.pending,
    );
  }
}

class TrackerWantRequest {
  final String id;
  final String trackerId;
  final String trackerCode;
  final String requesterId;
  final String requesterName;
  final String holderId;
  final String priority;
  final WantRequestStatus status;
  final DateTime createdAt;
  final DateTime? decidedAt;
  final DateTime? expiresAt;

  const TrackerWantRequest({
    required this.id,
    required this.trackerId,
    required this.trackerCode,
    required this.requesterId,
    required this.requesterName,
    required this.holderId,
    required this.priority,
    required this.status,
    required this.createdAt,
    this.decidedAt,
    this.expiresAt,
  });

  bool get isPending => status == WantRequestStatus.pending;

  factory TrackerWantRequest.fromJson(Map<String, dynamic> json) {
    return TrackerWantRequest(
      id: json['id'] as String? ?? '',
      trackerId: json['tracker_id'] as String? ?? '',
      trackerCode: json['tracker_code'] as String? ?? '',
      requesterId: json['requester_id'] as String? ?? '',
      requesterName: json['requester_name'] as String? ?? '',
      holderId: json['holder_id'] as String? ?? '',
      priority: json['priority'] as String? ?? 'Medium',
      status: WantRequestStatusX.fromString(
        json['status'] as String? ?? 'pending',
      ),
      createdAt:
          DateTime.tryParse(json['created_at'] as String? ?? '') ??
              DateTime.now(),
      decidedAt: json['decided_at'] == null
          ? null
          : DateTime.tryParse(json['decided_at'] as String),
      expiresAt: json['expires_at'] == null
          ? null
          : DateTime.tryParse(json['expires_at'] as String),
    );
  }
}
