// TrackerReservation — a tracker held for one employee for five minutes
// after the previous holder accepted their request. Enforced server-side;
// the employee only ever receives their own row (admins receive all rows).
class TrackerReservation {
  final String trackerId;
  final String requesterId;
  final String? wantRequestId;
  final DateTime createdAt;
  final DateTime expiresAt;

  const TrackerReservation({
    required this.trackerId,
    required this.requesterId,
    this.wantRequestId,
    required this.createdAt,
    required this.expiresAt,
  });

  bool isActiveAt(DateTime now) => expiresAt.isAfter(now);

  factory TrackerReservation.fromJson(Map<String, dynamic> json) {
    return TrackerReservation(
      trackerId: json['tracker_id'] as String? ?? '',
      requesterId: json['requester_id'] as String? ?? '',
      wantRequestId: json['want_request_id'] as String?,
      createdAt:
          DateTime.tryParse(json['created_at'] as String? ?? '') ??
              DateTime.now(),
      expiresAt:
          DateTime.tryParse(json['expires_at'] as String? ?? '') ??
              DateTime.now(),
    );
  }
}
