// TrackerProject — one row of the `tracker_projects` table. The employee
// picks one of these when starting a tracker; the name is also copied onto
// the session so history keeps the project even if it is renamed later.
class TrackerProject {
  final String id;
  final String name;
  final bool isActive;
  final DateTime createdAt;

  const TrackerProject({
    required this.id,
    required this.name,
    required this.isActive,
    required this.createdAt,
  });

  factory TrackerProject.fromJson(Map<String, dynamic> json) {
    return TrackerProject(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      isActive: json['is_active'] as bool? ?? true,
      createdAt: DateTime.tryParse(json['created_at'] as String? ?? '') ??
          DateTime.now(),
    );
  }
}
