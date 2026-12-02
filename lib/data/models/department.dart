/// A university department, e.g. "Department of Psychology".
/// All teachers, courses, routine and exams belong to one department.
class Department {
  const Department({
    required this.id,
    required this.code,
    required this.name,
    this.faculty = '',
    this.hasAdmin = true,
    this.admins = 0,
    this.teachers = 0,
    this.students = 0,
    this.courses = 0,
    this.classes = 0,
    this.adminNames = const [],
  });

  final int id;
  final String code;
  final String name;
  final String faculty;

  /// False until the department gets its admin.
  final bool hasAdmin;

  // Counts — only filled in the main admin's department list.
  final int admins;
  final int teachers;
  final int students;
  final int courses;
  final int classes;

  /// Names of the department's admins (main admin's list only).
  final List<String> adminNames;

  /// "Psychology" from "Department of Psychology" (for compact labels).
  String get shortName => name.replaceFirst(
    RegExp(r'^department\s+of\s+', caseSensitive: false),
    '',
  );

  bool matches(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return name.toLowerCase().contains(q) ||
        code.toLowerCase().contains(q) ||
        faculty.toLowerCase().contains(q);
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'code': code,
    'name': name,
    'faculty': faculty,
    'hasAdmin': hasAdmin,
  };

  factory Department.fromMap(Map<String, dynamic> map) {
    int n(String k) => (map[k] as num?)?.toInt() ?? 0;
    return Department(
      id: (map['id'] as num).toInt(),
      code: map['code'] as String,
      name: map['name'] as String,
      faculty: map['faculty'] as String? ?? '',
      hasAdmin: map['hasAdmin'] as bool? ?? true,
      admins: n('admins'),
      teachers: n('teachers'),
      students: n('students'),
      courses: n('courses'),
      classes: n('classes'),
      adminNames: [
        for (final a in map['adminNames'] as List? ?? const []) a as String,
      ],
    );
  }

  @override
  bool operator ==(Object other) => other is Department && other.id == id;

  @override
  int get hashCode => id.hashCode;
}
