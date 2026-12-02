import 'models.dart';

class CourseTeacher {
  const CourseTeacher({
    required this.id,
    required this.name,
    required this.designation,
  });

  factory CourseTeacher.fromJson(Json j) => CourseTeacher(
    id: j['id'] as String,
    name: j['name'] as String,
    designation: j['designation'] as String? ?? '',
  );

  final String id;
  final String name;
  final String designation;
}

/// One weekly class time of a course.
class ScheduleSlot {
  const ScheduleSlot({
    required this.dayOfWeek,
    required this.start,
    required this.end,
    this.room,
    this.draft = false,
  });

  factory ScheduleSlot.fromJson(Json j) => ScheduleSlot(
    dayOfWeek: j['day_of_week'] as int,
    start: ClockTime.parse(j['start_time'] as String),
    end: ClockTime.parse(j['end_time'] as String),
    room: j['room'] as String?,
    draft: j['draft'] as bool? ?? false,
  );

  /// ISO weekday (1 = Monday … 7 = Sunday).
  final int dayOfWeek;
  final ClockTime start;
  final ClockTime end;
  final String? room;

  /// From an unpublished routine (only managers get these).
  final bool draft;
}

class CourseExam {
  const CourseExam({
    required this.date,
    required this.start,
    required this.end,
    required this.type,
    this.room,
    this.draft = false,
  });

  factory CourseExam.fromJson(Json j) => CourseExam(
    date: parseDate(j['exam_date'])!,
    start: ClockTime.parse(j['start_time'] as String),
    end: ClockTime.parse(j['end_time'] as String),
    type: RoutineType.fromDb(j['exam_type'] as String),
    room: j['room'] as String?,
    draft: j['draft'] as bool? ?? false,
  );

  final DateTime date;
  final ClockTime start;
  final ClockTime end;
  final RoutineType type;
  final String? room;
  final bool draft;
}

/// Result of `course_overview()`: everything about one course this session.
class CourseOverview {
  const CourseOverview({
    required this.course,
    required this.semesterNumber,
    required this.department,
    this.session,
    this.canManage = false,
    this.teachers = const [],
    this.classes = const [],
    this.exams = const [],
    this.syllabusContent,
    this.syllabusPdfPath,
  });

  factory CourseOverview.fromJson(Json j) {
    final syllabus = j['syllabus'] as Json?;
    return CourseOverview(
      course: Course.fromJson(j['course'] as Json),
      semesterNumber: j['semester_number'] as int,
      department: Department.fromJson(j['department'] as Json),
      session: j['session'] as String?,
      canManage: j['can_manage'] as bool? ?? false,
      teachers: [
        for (final t in j['teachers'] as List? ?? const [])
          CourseTeacher.fromJson(t as Json),
      ],
      classes: [
        for (final c in j['classes'] as List? ?? const [])
          ScheduleSlot.fromJson(c as Json),
      ],
      exams: [
        for (final e in j['exams'] as List? ?? const [])
          CourseExam.fromJson(e as Json),
      ],
      syllabusContent: syllabus?['content'] as String?,
      syllabusPdfPath: syllabus?['pdf_path'] as String?,
    );
  }

  final Course course;
  final int semesterNumber;
  final Department department;
  final String? session;

  /// The caller can edit this course (lab admin of the department or the
  /// central admin). Only decides whether "Edit" shows; RLS is the guard.
  final bool canManage;
  final List<CourseTeacher> teachers;
  final List<ScheduleSlot> classes;
  final List<CourseExam> exams;
  final String? syllabusContent;
  final String? syllabusPdfPath;

  /// The classes as routine entries (for the now / next logic).
  List<RoutineEntry> get classEntries => [
    for (final s in classes)
      RoutineEntry(
        routineId: '',
        courseId: course.id!,
        dayOfWeek: s.dayOfWeek,
        startTime: s.start,
        endTime: s.end,
        room: s.room,
      ),
  ];
}
