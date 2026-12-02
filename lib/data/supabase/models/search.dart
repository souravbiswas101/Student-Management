import 'models.dart';

class TeacherHit {
  const TeacherHit({
    required this.id,
    required this.name,
    required this.designation,
    this.departmentCode,
  });

  factory TeacherHit.fromJson(Json j) => TeacherHit(
    id: j['id'] as String,
    name: j['name'] as String,
    designation: j['designation'] as String? ?? '',
    departmentCode: j['department_code'] as String?,
  );

  final String id;
  final String name;
  final String designation;
  final String? departmentCode;
}

/// A course with where it lives (enough to open its page).
class CourseHit {
  const CourseHit({
    required this.id,
    required this.code,
    required this.title,
    required this.semesterNumber,
    required this.departmentId,
    this.departmentCode,
  });

  factory CourseHit.fromJson(Json j) => CourseHit(
    id: j['id'] as String,
    code: j['code'] as String,
    title: j['title'] as String,
    semesterNumber: j['semester_number'] as int,
    departmentId: j['department_id'] as String,
    departmentCode: j['department_code'] as String?,
  );

  final String id;
  final String code;
  final String title;
  final int semesterNumber;
  final String departmentId;
  final String? departmentCode;
}

/// Result of `search_catalog()`.
class SearchResults {
  const SearchResults({
    this.teachers = const [],
    this.courses = const [],
    this.departments = const [],
  });

  factory SearchResults.fromJson(Json j) => SearchResults(
    teachers: [
      for (final t in j['teachers'] as List? ?? const [])
        TeacherHit.fromJson(t as Json),
    ],
    courses: [
      for (final c in j['courses'] as List? ?? const [])
        CourseHit.fromJson(c as Json),
    ],
    departments: [
      for (final d in j['departments'] as List? ?? const [])
        Department.fromJson(d as Json),
    ],
  );

  final List<TeacherHit> teachers;
  final List<CourseHit> courses;
  final List<Department> departments;

  bool get isEmpty =>
      teachers.isEmpty && courses.isEmpty && departments.isEmpty;
}

class DutySlot {
  const DutySlot({
    required this.date,
    required this.start,
    required this.end,
    required this.courseCode,
    required this.courseTitle,
    required this.type,
    this.room,
    this.note,
  });

  factory DutySlot.fromJson(Json j) => DutySlot(
    date: parseDate(j['exam_date'])!,
    start: ClockTime.parse(j['start_time'] as String),
    end: ClockTime.parse(j['end_time'] as String),
    courseCode: j['course_code'] as String,
    courseTitle: j['course_title'] as String,
    type: RoutineType.fromDb(j['exam_type'] as String),
    room: j['room'] as String?,
    note: j['note'] as String?,
  );

  final DateTime date;
  final ClockTime start;
  final ClockTime end;
  final String courseCode;
  final String courseTitle;
  final RoutineType type;
  final String? room;
  final String? note;
}

/// Result of `teacher_overview()`.
class TeacherOverview {
  const TeacherOverview({
    required this.teacher,
    this.departmentCode,
    this.departmentName,
    this.session,
    this.courses = const [],
    this.classes = const [],
    this.duties = const [],
  });

  factory TeacherOverview.fromJson(Json j) => TeacherOverview(
    teacher: Teacher.fromJson(j['teacher'] as Json),
    departmentCode: j['department_code'] as String?,
    departmentName: j['department_name'] as String?,
    session: j['session'] as String?,
    courses: [
      for (final c in j['courses'] as List? ?? const [])
        CourseHit.fromJson(c as Json),
    ],
    classes: [
      for (final c in j['classes'] as List? ?? const [])
        ClassSlot.fromJson(c as Json),
    ],
    duties: [
      for (final d in j['duties'] as List? ?? const [])
        DutySlot.fromJson(d as Json),
    ],
  );

  final Teacher teacher;
  final String? departmentCode;
  final String? departmentName;
  final String? session;

  /// This session, by semester.
  final List<CourseHit> courses;

  /// Weekly classes from this session's published class routines.
  final List<ClassSlot> classes;

  /// This session's published exam duties, by date.
  final List<DutySlot> duties;
}
