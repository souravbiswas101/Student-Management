import 'class_schedule.dart';
import 'course.dart';
import 'course_offering.dart';
import 'department.dart';
import 'exam.dart';
import 'teacher.dart';

List<T> _list<T>(Object? raw, T Function(Map<String, dynamic>) f) => [
  for (final m in (raw as List<dynamic>? ?? const []))
    f(m as Map<String, dynamic>),
];

/// Class slots with their teacher (and course) filled in.
List<ScheduledClass> _withTeachers(
  List<ClassSchedule> schedules,
  List<Teacher> teachers, [
  List<Course> courses = const [],
]) {
  final byId = {for (final t in teachers) t.id: t};
  final byCode = {for (final c in courses) c.code.toUpperCase(): c};
  return [
    for (final s in schedules)
      ScheduledClass(
        schedule: s,
        teacher: byId[s.teacherId],
        course: byCode[s.courseCode.toUpperCase()],
      ),
  ];
}

/// One course found by the university-wide search, with its department.
class ExploreCourse {
  const ExploreCourse({required this.department, required this.offering});

  final Department? department;
  final CourseOffering offering;

  factory ExploreCourse.fromMap(Map<String, dynamic> m) {
    final teachers = _list(m['teachers'], Teacher.fromMap);
    return ExploreCourse(
      department: m['department'] is Map<String, dynamic>
          ? Department.fromMap(m['department'] as Map<String, dynamic>)
          : null,
      offering: CourseOffering(
        course: Course.fromMap(m['course'] as Map<String, dynamic>),
        classes: _withTeachers(
          _list(m['classes'], ClassSchedule.fromMap),
          teachers,
        ),
        exams: _list(m['exams'], Exam.fromMap),
      ),
    );
  }
}

/// GET /explore/search: matching departments and courses of every
/// department. An empty query lists every department.
class ExploreResult {
  const ExploreResult({
    this.query = '',
    this.departments = const [],
    this.courses = const [],
  });

  final String query;
  final List<Department> departments;
  final List<ExploreCourse> courses;

  bool get isEmpty => departments.isEmpty && courses.isEmpty;

  factory ExploreResult.fromMap(Map<String, dynamic> m) => ExploreResult(
    query: m['query'] as String? ?? '',
    departments: _list(m['departments'], Department.fromMap),
    courses: _list(m['courses'], ExploreCourse.fromMap),
  );
}

/// GET /explore/departments/:id: everything of one department.
class DepartmentDetail {
  const DepartmentDetail({
    required this.department,
    this.courses = const [],
    this.teachers = const [],
    this.schedules = const [],
    this.exams = const [],
  });

  final Department department;
  final List<Course> courses;
  final List<Teacher> teachers;

  /// Sorted by day, then start time.
  final List<ClassSchedule> schedules;

  /// Sorted by date.
  final List<Exam> exams;

  Course? courseOf(String code) {
    final c = code.toUpperCase();
    for (final x in courses) {
      if (x.code.toUpperCase() == c) return x;
    }
    return null;
  }

  Teacher? teacherOf(String id) {
    for (final t in teachers) {
      if (t.id == id) return t;
    }
    return null;
  }

  List<ClassSchedule> classesOn(WeekDay day) =>
      schedules.where((s) => s.day == day).toList();

  /// Each course with its classes and exams (for the Courses tab).
  List<CourseOffering> get offerings => [
    for (final c in courses)
      CourseOffering(
        course: c,
        classes: _withTeachers(
          schedules
              .where((s) => s.courseCode.toUpperCase() == c.code.toUpperCase())
              .toList(),
          teachers,
        ),
        exams: exams
            .where((e) => e.courseCode.toUpperCase() == c.code.toUpperCase())
            .toList(),
      ),
  ];

  /// Each teacher with their weekly classes (for the Teachers tab).
  List<TeacherRoutine> get teacherRoutines => [
    for (final t in teachers)
      TeacherRoutine(
        teacher: t,
        classes: _withTeachers(
          schedules.where((s) => s.teacherId == t.id).toList(),
          teachers,
          courses,
        ),
      ),
  ];

  factory DepartmentDetail.fromMap(Map<String, dynamic> m) => DepartmentDetail(
    department: Department.fromMap(m['department'] as Map<String, dynamic>),
    courses: _list(m['courses'], Course.fromMap),
    teachers: _list(m['teachers'], Teacher.fromMap),
    schedules: _list(m['schedules'], ClassSchedule.fromMap),
    exams: _list(m['exams'], Exam.fromMap),
  );
}
