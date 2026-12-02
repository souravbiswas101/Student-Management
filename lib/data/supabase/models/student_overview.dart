import 'models.dart';

/// One class in the weekly routine.
class ClassSlot {
  const ClassSlot({
    required this.dayOfWeek,
    required this.start,
    required this.end,
    required this.courseCode,
    required this.courseTitle,
    this.courseType = CourseType.theory,
    this.room,
    this.teacher,
  });

  factory ClassSlot.fromJson(Json j) => ClassSlot(
    dayOfWeek: j['day_of_week'] as int,
    start: ClockTime.parse(j['start_time'] as String),
    end: ClockTime.parse(j['end_time'] as String),
    courseCode: j['course_code'] as String,
    courseTitle: j['course_title'] as String,
    courseType: CourseType.fromDb(j['course_type'] as String? ?? 'theory'),
    room: j['room'] as String?,
    teacher: j['teacher'] as String?,
  );

  /// ISO weekday, 1 = Monday … 7 = Sunday.
  final int dayOfWeek;
  final ClockTime start;
  final ClockTime end;
  final String courseCode;
  final String courseTitle;
  final CourseType courseType;
  final String? room;
  final String? teacher;
}

class ExamSlot {
  const ExamSlot({
    required this.date,
    required this.start,
    required this.end,
    required this.courseCode,
    required this.courseTitle,
    required this.type,
    this.room,
  });

  factory ExamSlot.fromJson(Json j) => ExamSlot(
    date: parseDate(j['exam_date'])!,
    start: ClockTime.parse(j['start_time'] as String),
    end: ClockTime.parse(j['end_time'] as String),
    courseCode: j['course_code'] as String,
    courseTitle: j['course_title'] as String,
    type: RoutineType.fromDb(j['exam_type'] as String),
    room: j['room'] as String?,
  );

  final DateTime date;
  final ClockTime start;
  final ClockTime end;
  final String courseCode;
  final String courseTitle;
  final RoutineType type;
  final String? room;
}

/// Result of `student_overview()`: everything the student home screen shows.
class StudentOverview {
  const StudentOverview({
    required this.name,
    this.departmentId,
    this.departmentCode,
    this.departmentName,
    this.semester,
    this.session,
    this.classes = const [],
    this.exams = const [],
    this.notices = const [],
  });

  factory StudentOverview.fromJson(Json j) => StudentOverview(
    name: j['name'] as String? ?? '',
    departmentId: j['department_id'] as String?,
    departmentCode: j['department_code'] as String?,
    departmentName: j['department_name'] as String?,
    semester: j['semester'] as int?,
    session: j['session'] as String?,
    classes: [
      for (final c in (j['classes'] as List? ?? const []))
        ClassSlot.fromJson(c as Json),
    ],
    exams: [
      for (final e in (j['exams'] as List? ?? const []))
        ExamSlot.fromJson(e as Json),
    ],
    notices: [
      for (final n in (j['notices'] as List? ?? const []))
        Notice.fromJson(n as Json),
    ],
  );

  final String name;
  final String? departmentId;
  final String? departmentCode;
  final String? departmentName;
  final int? semester;
  final String? session;

  /// The whole week (so a saved copy works on any day).
  final List<ClassSlot> classes;
  final List<ExamSlot> exams;

  /// Pinned first, then newest.
  final List<Notice> notices;

  bool get hasPlacement => departmentId != null && semester != null;

  List<ClassSlot> classesOn(DateTime day) => [
    for (final c in classes)
      if (c.dayOfWeek == day.weekday) c,
  ]..sort((a, b) => a.start.compareTo(b.start));

  /// Exams on or after [day] (a saved copy may hold past ones).
  List<ExamSlot> examsFrom(DateTime day, {int limit = 3}) {
    final today = DateTime(day.year, day.month, day.day);
    return exams.where((e) => !e.date.isBefore(today)).take(limit).toList();
  }
}
