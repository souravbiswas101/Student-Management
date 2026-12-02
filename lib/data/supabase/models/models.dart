/// Dart models for every table in supabase/migrations.
///
/// Each model:
/// - `fromJson` reads a PostgREST row.
/// - `toJson` writes the columns the app is allowed to set. A null `id` is
///   left out so the database generates it; server-managed columns
///   (created_at, updated_at) are never sent.
library;

import 'enums.dart';
import 'json.dart';

export 'course_overview.dart';
export 'department_summary.dart';
export 'enums.dart';
export 'search.dart';
export 'student_overview.dart';
export 'json.dart';

// ------------------------------------------------------------------ profiles

class Profile {
  const Profile({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    this.departmentId,
    this.studentId,
    this.currentSemester,
    this.isActive = true,
  });

  factory Profile.fromJson(Json j) => Profile(
    id: j['id'] as String,
    name: j['name'] as String,
    email: j['email'] as String,
    role: ProfileRole.fromDb(j['role'] as String),
    departmentId: j['department_id'] as String?,
    studentId: j['student_id'] as String?,
    currentSemester: j['current_semester'] as int?,
    isActive: j['is_active'] as bool? ?? true,
  );

  /// Equals the auth user id.
  final String id;
  final String name;
  final String email;
  final ProfileRole role;

  /// Null for the central admin.
  final String? departmentId;
  final String? studentId;
  final int? currentSemester;
  final bool isActive;

  bool get isCentralAdmin => role == ProfileRole.centralAdmin;
  bool get isLabAdmin => role == ProfileRole.labAdmin;
  bool get isStudent => role == ProfileRole.student;

  /// Fields anyone with edit rights may change. Role and department are
  /// separate (central admin only), see ProfileRepository.
  Json toJson() => {
    'name': name,
    'student_id': studentId,
    'current_semester': currentSemester,
    'is_active': isActive,
  };

  /// Every column, for keeping a local copy (offline start).
  Json toRow() => {
    'id': id,
    'name': name,
    'email': email,
    'role': role.db,
    'department_id': departmentId,
    'student_id': studentId,
    'current_semester': currentSemester,
    'is_active': isActive,
  };

  Profile copyWith({
    String? name,
    String? studentId,
    int? currentSemester,
    bool? isActive,
  }) => Profile(
    id: id,
    name: name ?? this.name,
    email: email,
    role: role,
    departmentId: departmentId,
    studentId: studentId ?? this.studentId,
    currentSemester: currentSemester ?? this.currentSemester,
    isActive: isActive ?? this.isActive,
  );
}

// -------------------------------------------------------------- departments

class Department {
  const Department({
    this.id,
    required this.name,
    required this.code,
    this.description,
  });

  factory Department.fromJson(Json j) => Department(
    id: j['id'] as String,
    name: j['name'] as String,
    code: j['code'] as String,
    description: j['description'] as String?,
  );

  final String? id;
  final String name;

  /// Unique, upper case: "CSE".
  final String code;
  final String? description;

  Json toJson() =>
      {'name': name, 'code': code, 'description': description}
        ..putIfNotNull('id', id);

  Department copyWith({String? name, String? code, String? description}) =>
      Department(
        id: id,
        name: name ?? this.name,
        code: code ?? this.code,
        description: description ?? this.description,
      );
}

// ---------------------------------------------------------------- semesters

class Semester {
  const Semester({
    this.id,
    required this.departmentId,
    required this.number,
    required this.title,
  });

  factory Semester.fromJson(Json j) => Semester(
    id: j['id'] as String,
    departmentId: j['department_id'] as String,
    number: j['number'] as int,
    title: j['title'] as String,
  );

  final String? id;
  final String departmentId;

  /// 1–8.
  final int number;

  /// e.g. "3rd Year 1st Semester".
  final String title;

  Json toJson() =>
      {'department_id': departmentId, 'number': number, 'title': title}
        ..putIfNotNull('id', id);
}

// ------------------------------------------------------------------ courses

class Course {
  const Course({
    this.id,
    required this.semesterId,
    required this.code,
    required this.title,
    required this.credit,
    this.type = CourseType.theory,
  });

  factory Course.fromJson(Json j) => Course(
    id: j['id'] as String,
    semesterId: j['semester_id'] as String,
    code: j['code'] as String,
    title: j['title'] as String,
    credit: (j['credit'] as num).toDouble(),
    type: CourseType.fromDb(j['type'] as String),
  );

  final String? id;
  final String semesterId;
  final String code;
  final String title;
  final double credit;
  final CourseType type;

  Json toJson() => {
    'semester_id': semesterId,
    'code': code,
    'title': title,
    'credit': credit,
    'type': type.db,
  }..putIfNotNull('id', id);

  Course copyWith({
    String? semesterId,
    String? code,
    String? title,
    double? credit,
    CourseType? type,
  }) => Course(
    id: id,
    semesterId: semesterId ?? this.semesterId,
    code: code ?? this.code,
    title: title ?? this.title,
    credit: credit ?? this.credit,
    type: type ?? this.type,
  );
}

// ----------------------------------------------------------------- syllabus

class Syllabus {
  const Syllabus({
    this.id,
    required this.courseId,
    this.content,
    this.pdfPath,
    this.updatedAt,
  });

  factory Syllabus.fromJson(Json j) => Syllabus(
    id: j['id'] as String,
    courseId: j['course_id'] as String,
    content: j['content'] as String?,
    pdfPath: j['pdf_path'] as String?,
    updatedAt: parseTimestamp(j['updated_at']),
  );

  final String? id;

  /// One syllabus per course.
  final String courseId;
  final String? content;

  /// Path inside the "syllabus" storage bucket.
  final String? pdfPath;
  final DateTime? updatedAt;

  Json toJson() =>
      {'course_id': courseId, 'content': content, 'pdf_path': pdfPath}
        ..putIfNotNull('id', id);
}

// ----------------------------------------------------------------- teachers

class Teacher {
  const Teacher({
    this.id,
    required this.departmentId,
    required this.name,
    required this.designation,
    this.email,
    this.phone,
  });

  factory Teacher.fromJson(Json j) => Teacher(
    id: j['id'] as String,
    departmentId: j['department_id'] as String,
    name: j['name'] as String,
    designation: j['designation'] as String,
    email: j['email'] as String?,
    phone: j['phone'] as String?,
  );

  final String? id;
  final String departmentId;
  final String name;
  final String designation;
  final String? email;
  final String? phone;

  Json toJson() => {
    'department_id': departmentId,
    'name': name,
    'designation': designation,
    'email': email,
    'phone': phone,
  }..putIfNotNull('id', id);

  Teacher copyWith({
    String? name,
    String? designation,
    String? email,
    String? phone,
  }) => Teacher(
    id: id,
    departmentId: departmentId,
    name: name ?? this.name,
    designation: designation ?? this.designation,
    email: email ?? this.email,
    phone: phone ?? this.phone,
  );
}

// -------------------------------------------------------- academic sessions

class AcademicSession {
  const AcademicSession({this.id, required this.name, this.isCurrent = false});

  factory AcademicSession.fromJson(Json j) => AcademicSession(
    id: j['id'] as String,
    name: j['name'] as String,
    isCurrent: j['is_current'] as bool? ?? false,
  );

  final String? id;

  /// e.g. "Fall 2026".
  final String name;
  final bool isCurrent;

  /// is_current is changed only through AcademicSessionRepository.makeCurrent.
  Json toJson() => {'name': name}..putIfNotNull('id', id);
}

// ------------------------------------------------------- course assignments

class CourseAssignment {
  const CourseAssignment({
    required this.courseId,
    required this.teacherId,
    required this.sessionId,
  });

  factory CourseAssignment.fromJson(Json j) => CourseAssignment(
    courseId: j['course_id'] as String,
    teacherId: j['teacher_id'] as String,
    sessionId: j['session_id'] as String,
  );

  final String courseId;
  final String teacherId;
  final String sessionId;

  Json toJson() => {
    'course_id': courseId,
    'teacher_id': teacherId,
    'session_id': sessionId,
  };
}

// ----------------------------------------------------------------- routines

class Routine {
  const Routine({
    this.id,
    required this.departmentId,
    required this.semesterId,
    required this.sessionId,
    required this.type,
    this.isPublished = false,
  });

  factory Routine.fromJson(Json j) => Routine(
    id: j['id'] as String,
    departmentId: j['department_id'] as String,
    semesterId: j['semester_id'] as String,
    sessionId: j['session_id'] as String,
    type: RoutineType.fromDb(j['type'] as String),
    isPublished: j['is_published'] as bool? ?? false,
  );

  final String? id;
  final String departmentId;
  final String semesterId;
  final String sessionId;
  final RoutineType type;

  /// Students only see published routines.
  final bool isPublished;

  Json toJson() => {
    'department_id': departmentId,
    'semester_id': semesterId,
    'session_id': sessionId,
    'type': type.db,
    'is_published': isPublished,
  }..putIfNotNull('id', id);
}

// ---------------------------------------------------------- routine entries

class RoutineEntry {
  const RoutineEntry({
    this.id,
    required this.routineId,
    required this.courseId,
    this.dayOfWeek,
    this.examDate,
    required this.startTime,
    required this.endTime,
    this.room,
  }) : assert(
         (dayOfWeek == null) != (examDate == null),
         'Set exactly one of dayOfWeek (class) or examDate (exam)',
       );

  factory RoutineEntry.fromJson(Json j) => RoutineEntry(
    id: j['id'] as String,
    routineId: j['routine_id'] as String,
    courseId: j['course_id'] as String,
    dayOfWeek: j['day_of_week'] as int?,
    examDate: parseDate(j['exam_date']),
    startTime: ClockTime.parse(j['start_time'] as String),
    endTime: ClockTime.parse(j['end_time'] as String),
    room: j['room'] as String?,
  );

  final String? id;
  final String routineId;
  final String courseId;

  /// Class routines: ISO weekday, 1 = Monday … 7 = Sunday
  /// (same as [DateTime.weekday]).
  final int? dayOfWeek;

  /// Exam routines: the exam day.
  final DateTime? examDate;
  final ClockTime startTime;
  final ClockTime endTime;
  final String? room;

  Json toJson() => {
    'routine_id': routineId,
    'course_id': courseId,
    'day_of_week': dayOfWeek,
    'exam_date': formatDate(examDate),
    'start_time': startTime.toDb(),
    'end_time': endTime.toDb(),
    'room': room,
  }..putIfNotNull('id', id);
}

// -------------------------------------------------------------- exam duties

class ExamDuty {
  const ExamDuty({
    this.id,
    required this.teacherId,
    required this.routineEntryId,
    this.room,
    this.note,
  });

  factory ExamDuty.fromJson(Json j) => ExamDuty(
    id: j['id'] as String,
    teacherId: j['teacher_id'] as String,
    routineEntryId: j['routine_entry_id'] as String,
    room: j['room'] as String?,
    note: j['note'] as String?,
  );

  final String? id;
  final String teacherId;
  final String routineEntryId;
  final String? room;
  final String? note;

  Json toJson() => {
    'teacher_id': teacherId,
    'routine_entry_id': routineEntryId,
    'room': room,
    'note': note,
  }..putIfNotNull('id', id);
}

// ------------------------------------------------------------------ notices

class Notice {
  /// Allowed values of `category` (database check constraint).
  static const categories = [
    'general',
    'academic',
    'exam',
    'class',
    'admission',
    'event',
    'urgent',
  ];

  const Notice({
    this.id,
    this.departmentId,
    required this.title,
    this.body = '',
    this.category = 'general',
    this.isPinned = false,
    this.attachmentPath,
    this.publishedAt,
    this.createdBy,
  });

  factory Notice.fromJson(Json j) => Notice(
    id: j['id'] as String,
    departmentId: j['department_id'] as String?,
    title: j['title'] as String,
    body: j['body'] as String? ?? '',
    category: j['category'] as String? ?? 'general',
    isPinned: j['is_pinned'] as bool? ?? false,
    attachmentPath: j['attachment_path'] as String?,
    publishedAt: parseTimestamp(j['published_at']),
    createdBy: j['created_by'] as String?,
  );

  final String? id;

  /// Null = university-wide (central admin only).
  final String? departmentId;
  final String title;
  final String body;
  final String category;
  final bool isPinned;

  /// Path inside the "notices" storage bucket.
  final String? attachmentPath;

  /// Null = draft. Students see it once this time has passed.
  final DateTime? publishedAt;

  /// Set by the database to the signed-in user.
  final String? createdBy;

  bool get isDraft => publishedAt == null;

  Json toJson() => {
    'department_id': departmentId,
    'title': title,
    'body': body,
    'category': category,
    'is_pinned': isPinned,
    'attachment_path': attachmentPath,
    'published_at': publishedAt == null
        ? null
        : dhakaToUtc(publishedAt!).toIso8601String(),
  }..putIfNotNull('id', id);
}
