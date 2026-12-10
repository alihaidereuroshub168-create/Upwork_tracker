// AppUser model — one row per user in the Supabase `tracker_users` table.
// The primary key `auth_user_id` IS the Supabase Auth user id
// (foreign key to auth.users.id, ON DELETE CASCADE).
// Field names in Supabase are snake_case; Dart fields use camelCase.
enum UserRole { admin, employee }

extension UserRoleX on UserRole {
  /// 'admin' / 'employee' — the exact string stored in Supabase.
  String get value => name;

  static UserRole fromString(String value) {
    return UserRole.values.firstWhere(
      (r) => r.name == value,
      orElse: () => UserRole.employee,
    );
  }
}

class AppUser {
  /// Supabase Auth uid == tracker_users.auth_user_id.
  final String id;
  final String name;
  final String email;
  final UserRole role;
  final String department;
  final bool isActive;
  final DateTime createdAt;
  final String? phone;

  const AppUser({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    required this.department,
    required this.isActive,
    required this.createdAt,
    this.phone,
  });

  bool get isAdmin => role == UserRole.admin;

  factory AppUser.fromJson(Map<String, dynamic> json) {
    return AppUser(
      id: json['auth_user_id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      email: json['email'] as String? ?? '',
      role: UserRoleX.fromString(json['role'] as String? ?? 'employee'),
      department: json['department'] as String? ?? '',
      isActive: json['is_active'] as bool? ?? true,
      createdAt: DateTime.tryParse(json['created_at'] as String? ?? '') ??
          DateTime.now(),
      phone: json['phone'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'auth_user_id': id,
      'name': name,
      'email': email,
      'role': role.value,
      'department': department,
      'is_active': isActive,
      'created_at': createdAt.toIso8601String(),
      'phone': phone,
    };
  }

  AppUser copyWith({
    String? id,
    String? name,
    String? email,
    UserRole? role,
    String? department,
    bool? isActive,
    DateTime? createdAt,
    String? phone,
  }) {
    return AppUser(
      id: id ?? this.id,
      name: name ?? this.name,
      email: email ?? this.email,
      role: role ?? this.role,
      department: department ?? this.department,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt ?? this.createdAt,
      phone: phone ?? this.phone,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AppUser &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          name == other.name &&
          email == other.email &&
          role == other.role &&
          department == other.department &&
          isActive == other.isActive &&
          createdAt == other.createdAt &&
          phone == other.phone;

  @override
  int get hashCode => Object.hash(
        id,
        name,
        email,
        role,
        department,
        isActive,
        createdAt,
        phone,
      );
}
