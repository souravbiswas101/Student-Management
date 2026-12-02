import 'department.dart';
import 'user_role.dart';

/// A login account: Admin, Teacher or Student.
/// Passwords live only on the server (hashed); the app keeps a JWT.
///
/// Admin decides whether an account [isActive] (has access).
class AppUser {
  const AppUser({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    this.isActive = true,
    this.isSuper = false,
    this.teacherId,
    this.departmentId,
    this.department,
    this.isApproved = true,
    this.createdAt,
  });

  final String id;
  final String name;
  final String email;
  final UserRole role;
  final bool isActive;

  /// The university-wide main admin: creates departments, accepts new
  /// accounts and assigns each department's admin. It never works inside
  /// a department.
  final bool isSuper;

  /// False while a self-registered account waits for the main admin.
  final bool isApproved;

  /// When the account was made (main admin's account list).
  final DateTime? createdAt;

  /// For teacher accounts: links the login to a Teacher profile.
  final String? teacherId;

  final int? departmentId;

  /// Filled for the logged-in user.
  final Department? department;

  AppUser copyWith({String? name, String? email, bool? isActive}) => AppUser(
    id: id,
    name: name ?? this.name,
    email: email ?? this.email,
    role: role,
    isActive: isActive ?? this.isActive,
    isSuper: isSuper,
    teacherId: teacherId,
    departmentId: departmentId,
    department: department,
    isApproved: isApproved,
    createdAt: createdAt,
  );

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'email': email,
    'role': role.name,
    'isActive': isActive,
    'isSuper': isSuper,
    'teacherId': teacherId,
    'departmentId': departmentId,
    'isApproved': isApproved,
    if (department != null) 'department': department!.toMap(),
  };

  factory AppUser.fromMap(Map<String, dynamic> map) => AppUser(
    id: map['id'] as String,
    name: map['name'] as String,
    email: map['email'] as String,
    role: UserRole.values.byName(map['role'] as String),
    isActive: map['isActive'] as bool? ?? true,
    isSuper: map['isSuper'] as bool? ?? false,
    teacherId: map['teacherId'] as String?,
    departmentId: (map['departmentId'] as num?)?.toInt(),
    department: map['department'] is Map<String, dynamic>
        ? Department.fromMap(map['department'] as Map<String, dynamic>)
        : null,
    isApproved: map['isApproved'] as bool? ?? true,
    createdAt: (map['createdAt'] as num?) == null || map['createdAt'] == 0
        ? null
        : DateTime.fromMillisecondsSinceEpoch(
            (map['createdAt'] as num).toInt(),
          ),
  );
}
