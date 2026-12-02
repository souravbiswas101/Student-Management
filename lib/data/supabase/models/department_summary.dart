import 'models.dart';

class LabAdminRef {
  const LabAdminRef({
    required this.id,
    required this.name,
    required this.email,
  });

  factory LabAdminRef.fromJson(Json j) => LabAdminRef(
    id: j['id'] as String,
    name: j['name'] as String,
    email: j['email'] as String,
  );

  final String id;
  final String name;
  final String email;
}

/// A row of `department_overview()`: a department plus its numbers.
class DepartmentSummary {
  const DepartmentSummary({
    required this.department,
    this.studentCount = 0,
    this.labAdmins = const [],
    this.teacherCount = 0,
    this.courseCount = 0,
    this.routineCount = 0,
    this.noticeCount = 0,
  });

  factory DepartmentSummary.fromJson(Json j) => DepartmentSummary(
    department: Department.fromJson(j),
    studentCount: j['student_count'] as int? ?? 0,
    labAdmins: [
      for (final a in (j['lab_admins'] as List? ?? const []))
        LabAdminRef.fromJson(a as Json),
    ],
    teacherCount: j['teacher_count'] as int? ?? 0,
    courseCount: j['course_count'] as int? ?? 0,
    routineCount: j['routine_count'] as int? ?? 0,
    noticeCount: j['notice_count'] as int? ?? 0,
  );

  final Department department;

  /// Active students only.
  final int studentCount;

  /// Active lab admins only.
  final List<LabAdminRef> labAdmins;
  final int teacherCount;
  final int courseCount;
  final int routineCount;
  final int noticeCount;

  String get id => department.id!;
  String get name => department.name;
  String get code => department.code;
  bool get hasLabAdmin => labAdmins.isNotEmpty;

  /// Why this department can't be deleted, or null when it can. The
  /// database enforces the same rule (it also counts inactive accounts).
  String? get deleteBlockedReason {
    final parts = [
      if (labAdmins.isNotEmpty) pluralCount(labAdmins.length, 'lab admin'),
      if (studentCount > 0) pluralCount(studentCount, 'student'),
      if (teacherCount > 0) pluralCount(teacherCount, 'teacher'),
      if (courseCount > 0) pluralCount(courseCount, 'course'),
      if (routineCount > 0) pluralCount(routineCount, 'routine'),
      if (noticeCount > 0) pluralCount(noticeCount, 'notice'),
    ];
    if (parts.isEmpty) return null;
    return 'It still has ${joinWords(parts)}. Move or remove them before '
        'deleting the department.';
  }
}

/// A row of `university_stats()`.
class UniversityStats {
  const UniversityStats({
    required this.departments,
    required this.students,
    required this.labAdmins,
    required this.departmentsWithoutLabAdmin,
  });

  factory UniversityStats.fromJson(Json j) => UniversityStats(
    departments: j['department_count'] as int,
    students: j['student_count'] as int,
    labAdmins: j['lab_admin_count'] as int,
    departmentsWithoutLabAdmin: j['departments_without_lab_admin'] as int,
  );

  final int departments;
  final int students;
  final int labAdmins;
  final int departmentsWithoutLabAdmin;
}

/// "1 student", "412 students".
String pluralCount(int n, String noun) => '$n ${n == 1 ? noun : '${noun}s'}';

/// ["a", "b", "c"] → "a, b and c".
String joinWords(List<String> parts) => switch (parts.length) {
  0 => '',
  1 => parts.single,
  _ => '${parts.sublist(0, parts.length - 1).join(', ')} and ${parts.last}',
};
