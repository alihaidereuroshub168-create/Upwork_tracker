// AppNotification model — one row per notification in the Supabase
// `tracker_notifications` table. Notifications are written by the app
// itself (e.g. admin notified when an employee does not answer a
// confirmation reminder) and read by the owner (or by admins). `type` is
// a free string so new kinds can be added without a migration, e.g.
// 'request', 'approval', 'reminder', 'no_response', 'release', 'report'.
class AppNotification {
  final String id;

  /// tracker_users.auth_user_id of the recipient.
  final String userId;
  final String title;
  final String body;
  final String type;
  final bool isRead;
  final DateTime createdAt;

  /// asset_trackers.id (uuid) the notification is about, if any.
  final String? relatedTrackerId;

  const AppNotification({
    required this.id,
    required this.userId,
    required this.title,
    required this.body,
    required this.type,
    required this.isRead,
    required this.createdAt,
    this.relatedTrackerId,
  });

  factory AppNotification.fromJson(Map<String, dynamic> json) {
    return AppNotification(
      id: json['id'] as String? ?? '',
      userId: json['user_id'] as String? ?? '',
      title: json['title'] as String? ?? '',
      body: json['body'] as String? ?? '',
      type: json['type'] as String? ?? 'general',
      isRead: json['is_read'] as bool? ?? false,
      createdAt: DateTime.tryParse(json['created_at'] as String? ?? '') ??
          DateTime.now(),
      relatedTrackerId: json['related_tracker_id'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'user_id': userId,
      'title': title,
      'body': body,
      'type': type,
      'is_read': isRead,
      'created_at': createdAt.toIso8601String(),
      'related_tracker_id': relatedTrackerId,
    };
  }

  AppNotification copyWith({
    String? id,
    String? userId,
    String? title,
    String? body,
    String? type,
    bool? isRead,
    DateTime? createdAt,
    String? relatedTrackerId,
  }) {
    return AppNotification(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      title: title ?? this.title,
      body: body ?? this.body,
      type: type ?? this.type,
      isRead: isRead ?? this.isRead,
      createdAt: createdAt ?? this.createdAt,
      relatedTrackerId: relatedTrackerId ?? this.relatedTrackerId,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AppNotification &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          userId == other.userId &&
          title == other.title &&
          body == other.body &&
          type == other.type &&
          isRead == other.isRead &&
          createdAt == other.createdAt &&
          relatedTrackerId == other.relatedTrackerId;

  @override
  int get hashCode => Object.hash(
        id,
        userId,
        title,
        body,
        type,
        isRead,
        createdAt,
        relatedTrackerId,
      );
}
