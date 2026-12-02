/// One repository per table in supabase/migrations.
///
/// ```dart
/// final repos = SupabaseRepositories(Supabase.instance.client);
/// final courses = await repos.courses.bySemester(semesterId);
/// ```
library;

import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/models.dart';
import 'base_repository.dart';
import 'file_store.dart';

export 'base_repository.dart' show ColumnOrder, SupabaseTable, CrudRepository;
export 'file_store.dart';

class SupabaseRepositories {
  factory SupabaseRepositories(SupabaseClient client) =>
      SupabaseRepositories._(client, FileStore(client));

  SupabaseRepositories._(SupabaseClient client, this.files)
    : profiles = ProfileRepository(client),
      departments = DepartmentRepository(client),
      semesters = SemesterRepository(client),
      courses = CourseRepository(client),
      teachers = TeacherRepository(client),
      sessions = AcademicSessionRepository(client),
      assignments = CourseAssignmentRepository(client),
      routines = RoutineRepository(client),
      routineEntries = RoutineEntryRepository(client),
      examDuties = ExamDutyRepository(client),
      syllabus = SyllabusRepository(client, files),
      notices = NoticeRepository(client, files),
      student = StudentRepository(client);

  final FileStore files;
  final ProfileRepository profiles;
  final DepartmentRepository departments;
  final SemesterRepository semesters;
  final CourseRepository courses;
  final SyllabusRepository syllabus;
  final TeacherRepository teachers;
  final AcademicSessionRepository sessions;
  final CourseAssignmentRepository assignments;
  final RoutineRepository routines;
  final RoutineEntryRepository routineEntries;
  final ExamDutyRepository examDuties;
  final NoticeRepository notices;
  final StudentRepository student;
}

// ------------------------------------------------------------ student views

class StudentRepository {
  StudentRepository(this.client);

  final SupabaseClient client;

  /// Raw `student_overview()` JSON (kept as-is for the offline copy).
  /// Null when the signed-in user has no profile.
  Future<Json?> overview(DateTime today) => SupabaseTable.guard(() async {
    final data = await client.rpc<dynamic>(
      'student_overview',
      params: {'p_today': formatDate(today)},
    );
    return data == null ? null : Map<String, dynamic>.from(data as Map);
  });

  /// Teachers, courses and departments matching [text] (2+ characters).
  Future<SearchResults> search(String text, {int limit = 8}) =>
      SupabaseTable.guard(() async {
        final data = await client.rpc<dynamic>(
          'search_catalog',
          params: {'p_query': text, 'p_limit': limit},
        );
        return SearchResults.fromJson(Map<String, dynamic>.from(data as Map));
      });

  /// Everything about one course this session. Null when not found.
  Future<CourseOverview?> courseOverview(String id) =>
      SupabaseTable.guard(() async {
        final data = await client.rpc<dynamic>(
          'course_overview',
          params: {'p_course': id},
        );
        return data == null
            ? null
            : CourseOverview.fromJson(Map<String, dynamic>.from(data as Map));
      });

  /// Null when the teacher does not exist.
  Future<TeacherOverview?> teacher(String id) => SupabaseTable.guard(() async {
    final data = await client.rpc<dynamic>(
      'teacher_overview',
      params: {'p_teacher': id},
    );
    return data == null
        ? null
        : TeacherOverview.fromJson(Map<String, dynamic>.from(data as Map));
  });
}

// ------------------------------------------------------------------ profiles

/// Profiles are created by the database when someone signs up, and removed
/// with their auth account, so there is no insert/delete here.
class ProfileRepository extends SupabaseTable<Profile> {
  ProfileRepository(super.client);

  @override
  String get table => 'profiles';
  @override
  List<ColumnOrder> get defaultSort => const [ColumnOrder('name')];
  @override
  Profile fromJson(Json json) => Profile.fromJson(json);

  /// The signed-in user's profile, or null when signed out.
  Future<Profile?> me() async {
    final uid = client.auth.currentUser?.id;
    if (uid == null) return null;
    return selectOne((q) => q.eq('id', uid));
  }

  Future<Profile?> byId(String id) => selectOne((q) => q.eq('id', id));

  /// Central admin: everyone. Lab admin: their own department.
  Future<List<Profile>> list({String? departmentId, ProfileRole? role}) =>
      select(
        filter: (q) {
          var f = q;
          if (departmentId != null) f = f.eq('department_id', departmentId);
          if (role != null) f = f.eq('role', role.db);
          return f;
        },
      );

  Future<List<Profile>> students(String departmentId, {int? semester}) =>
      select(
        filter: (q) {
          var f = q
              .eq('department_id', departmentId)
              .eq('role', ProfileRole.student.db);
          if (semester != null) f = f.eq('current_semester', semester);
          return f;
        },
        sort: const [ColumnOrder('student_id'), ColumnOrder('name')],
      );

  /// Name, student id, semester, active flag.
  Future<Profile> updateDetails(Profile profile) =>
      updateRows(profile.toJson(), {'id': profile.id});

  Future<Profile> setActive(String id, bool active) =>
      updateRows({'is_active': active}, {'id': id});

  /// Central admin only (enforced by the database).
  Future<Profile> setRole(
    String id, {
    required ProfileRole role,
    String? departmentId,
  }) {
    if (role == ProfileRole.centralAdmin && departmentId != null) {
      throw ArgumentError('A central admin has no department');
    }
    if (role == ProfileRole.labAdmin && departmentId == null) {
      throw ArgumentError('A lab admin needs a department');
    }
    return updateRows(
      {'role': role.db, 'department_id': departmentId},
      {'id': id},
    );
  }
}

// -------------------------------------------------------------- departments

class DepartmentRepository extends CrudRepository<Department> {
  DepartmentRepository(super.client);

  @override
  String get table => 'departments';
  @override
  List<ColumnOrder> get defaultSort => const [ColumnOrder('name')];
  @override
  Department fromJson(Json json) => Department.fromJson(json);
  @override
  Json toJson(Department item) => item.toJson();
  @override
  String? idOf(Department item) => item.id;

  /// Every department with student count, lab admins and other counts
  /// (complete for the central admin).
  Future<List<DepartmentSummary>> overview() => SupabaseTable.guard(() async {
    final rows = await client.rpc<List<dynamic>>('department_overview');
    return [for (final r in rows) DepartmentSummary.fromJson(r as Json)];
  });

  Future<DepartmentSummary?> overviewOf(String id) =>
      SupabaseTable.guard(() async {
        final rows = await client
            .rpc<List<dynamic>>('department_overview')
            .eq('id', id);
        return rows.isEmpty
            ? null
            : DepartmentSummary.fromJson(rows.first as Json);
      });

  Future<UniversityStats> stats() => SupabaseTable.guard(() async {
    final rows = await client.rpc<List<dynamic>>('university_stats');
    return UniversityStats.fromJson(rows.first as Json);
  });

  Future<Department?> byCode(String code) =>
      selectOne((q) => q.eq('code', code.trim().toUpperCase()));

  Future<List<Department>> search(String text) {
    final t = searchTerm(text);
    if (t.isEmpty) return all();
    return select(filter: (q) => q.or('name.ilike.*$t*,code.ilike.*$t*'));
  }
}

// ---------------------------------------------------------------- semesters

class SemesterRepository extends CrudRepository<Semester> {
  SemesterRepository(super.client);

  @override
  String get table => 'semesters';
  @override
  List<ColumnOrder> get defaultSort => const [ColumnOrder('number')];
  @override
  Semester fromJson(Json json) => Semester.fromJson(json);
  @override
  Json toJson(Semester item) => item.toJson();
  @override
  String? idOf(Semester item) => item.id;

  Future<List<Semester>> byDepartment(String departmentId) =>
      select(filter: (q) => q.eq('department_id', departmentId));
}

// ------------------------------------------------------------------ courses

class CourseRepository extends CrudRepository<Course> {
  CourseRepository(super.client);

  @override
  String get table => 'courses';
  @override
  List<ColumnOrder> get defaultSort => const [ColumnOrder('code')];
  @override
  Course fromJson(Json json) => Course.fromJson(json);
  @override
  Json toJson(Course item) => item.toJson();
  @override
  String? idOf(Course item) => item.id;

  Future<List<Course>> bySemester(String semesterId) =>
      select(filter: (q) => q.eq('semester_id', semesterId));

  /// Every course of a department, through its semesters.
  Future<List<Course>> byDepartment(String departmentId) => select(
    columns: '*, semesters!inner(department_id)',
    filter: (q) => q.eq('semesters.department_id', departmentId),
  );

  /// By code or title, across all departments.
  Future<List<Course>> search(String text, {int limit = 50}) {
    final t = searchTerm(text);
    if (t.isEmpty) return Future.value(const []);
    return select(
      filter: (q) => q.or('code.ilike.*$t*,title.ilike.*$t*'),
      limit: limit,
    );
  }
}

// ----------------------------------------------------------------- syllabus

class SyllabusRepository extends CrudRepository<Syllabus> {
  SyllabusRepository(super.client, this.files);

  final FileStore files;

  @override
  String get table => 'syllabus';
  @override
  List<ColumnOrder> get defaultSort => const [
    ColumnOrder('updated_at', ascending: false),
  ];
  @override
  Syllabus fromJson(Json json) => Syllabus.fromJson(json);
  @override
  Json toJson(Syllabus item) => item.toJson();
  @override
  String? idOf(Syllabus item) => item.id;

  Future<Syllabus?> forCourse(String courseId) =>
      selectOne((q) => q.eq('course_id', courseId));

  /// Creates or replaces the course's syllabus (one per course).
  Future<Syllabus> save(Syllabus syllabus) =>
      upsertRow(syllabus.toJson()..remove('id'), onConflict: 'course_id');

  /// Uploads the PDF to `syllabus/<department>/<course>/<file>` and stores
  /// its path on the course's syllabus.
  Future<Syllabus> attachPdf({
    required String departmentId,
    required String courseId,
    required String fileName,
    required List<int> bytes,
  }) async {
    final path = '$departmentId/$courseId/${FileStore.safeFileName(fileName)}';
    await files.upload(
      FileBucket.syllabus,
      path,
      bytes is Uint8List ? bytes : Uint8List.fromList(bytes),
      contentType: 'application/pdf',
    );
    final current = await forCourse(courseId);
    return save(
      Syllabus(courseId: courseId, content: current?.content, pdfPath: path),
    );
  }

  /// Removes the PDF file; the syllabus row goes too when it has no text.
  Future<Syllabus?> removePdf(Syllabus syllabus) async {
    final path = syllabus.pdfPath;
    if (path != null) await files.remove(FileBucket.syllabus, path);
    final content = syllabus.content?.trim() ?? '';
    if (content.isEmpty) {
      await deleteRows({'course_id': syllabus.courseId});
      return null;
    }
    return save(Syllabus(courseId: syllabus.courseId, content: content));
  }

  Future<String> pdfUrl(Syllabus syllabus) {
    final path = syllabus.pdfPath;
    if (path == null) throw ArgumentError('This syllabus has no PDF');
    return files.signedUrl(FileBucket.syllabus, path);
  }
}

// ----------------------------------------------------------------- teachers

class TeacherRepository extends CrudRepository<Teacher> {
  TeacherRepository(super.client);

  @override
  String get table => 'teachers';
  @override
  List<ColumnOrder> get defaultSort => const [ColumnOrder('name')];
  @override
  Teacher fromJson(Json json) => Teacher.fromJson(json);
  @override
  Json toJson(Teacher item) => item.toJson();
  @override
  String? idOf(Teacher item) => item.id;

  Future<List<Teacher>> byDepartment(String departmentId) =>
      select(filter: (q) => q.eq('department_id', departmentId));
}

// -------------------------------------------------------- academic sessions

class AcademicSessionRepository extends CrudRepository<AcademicSession> {
  AcademicSessionRepository(super.client);

  @override
  String get table => 'academic_sessions';
  @override
  List<ColumnOrder> get defaultSort => const [
    ColumnOrder('created_at', ascending: false),
  ];
  @override
  AcademicSession fromJson(Json json) => AcademicSession.fromJson(json);
  @override
  Json toJson(AcademicSession item) => item.toJson();
  @override
  String? idOf(AcademicSession item) => item.id;

  Future<AcademicSession?> current() =>
      selectOne((q) => q.eq('is_current', true));

  /// Central admin only. Unsets the previous current session.
  Future<void> makeCurrent(String sessionId) => SupabaseTable.guard(
    () => client.rpc<void>(
      'set_current_session',
      params: {'p_session_id': sessionId},
    ),
  );
}

// ------------------------------------------------------- course assignments

/// Composite key (course_id, session_id): one teacher per course per session.
class CourseAssignmentRepository extends SupabaseTable<CourseAssignment> {
  CourseAssignmentRepository(super.client);

  @override
  String get table => 'course_assignments';
  @override
  List<ColumnOrder> get defaultSort => const [ColumnOrder('created_at')];
  @override
  CourseAssignment fromJson(Json json) => CourseAssignment.fromJson(json);

  Future<List<CourseAssignment>> forSession(String sessionId) =>
      select(filter: (q) => q.eq('session_id', sessionId));

  Future<List<CourseAssignment>> forTeacher(
    String teacherId, {
    String? sessionId,
  }) => select(
    filter: (q) {
      var f = q.eq('teacher_id', teacherId);
      if (sessionId != null) f = f.eq('session_id', sessionId);
      return f;
    },
  );

  Future<CourseAssignment?> forCourse(String courseId, String sessionId) =>
      selectOne((q) => q.eq('course_id', courseId).eq('session_id', sessionId));

  /// Sets (or replaces) the teacher of a course for a session.
  Future<CourseAssignment> assign(CourseAssignment assignment) =>
      upsertRow(assignment.toJson(), onConflict: 'course_id,session_id');

  Future<void> unassign(String courseId, String sessionId) =>
      deleteRows({'course_id': courseId, 'session_id': sessionId});
}

// ----------------------------------------------------------------- routines

class RoutineRepository extends CrudRepository<Routine> {
  RoutineRepository(super.client);

  @override
  String get table => 'routines';
  @override
  List<ColumnOrder> get defaultSort => const [ColumnOrder('created_at')];
  @override
  Routine fromJson(Json json) => Routine.fromJson(json);
  @override
  Json toJson(Routine item) => item.toJson();
  @override
  String? idOf(Routine item) => item.id;

  /// Students only ever receive published routines (RLS); admins also see
  /// drafts unless [publishedOnly].
  Future<List<Routine>> forDepartment(
    String departmentId, {
    String? sessionId,
    String? semesterId,
    RoutineType? type,
    bool publishedOnly = false,
  }) => select(
    filter: (q) {
      var f = q.eq('department_id', departmentId);
      if (sessionId != null) f = f.eq('session_id', sessionId);
      if (semesterId != null) f = f.eq('semester_id', semesterId);
      if (type != null) f = f.eq('type', type.db);
      if (publishedOnly) f = f.eq('is_published', true);
      return f;
    },
  );

  Future<Routine> setPublished(String id, bool published) =>
      updateRows({'is_published': published}, {'id': id});
}

// ---------------------------------------------------------- routine entries

class RoutineEntryRepository extends CrudRepository<RoutineEntry> {
  RoutineEntryRepository(super.client);

  @override
  String get table => 'routine_entries';
  @override
  List<ColumnOrder> get defaultSort => const [
    ColumnOrder('day_of_week'),
    ColumnOrder('exam_date'),
    ColumnOrder('start_time'),
  ];
  @override
  RoutineEntry fromJson(Json json) => RoutineEntry.fromJson(json);
  @override
  Json toJson(RoutineEntry item) => item.toJson();
  @override
  String? idOf(RoutineEntry item) => item.id;

  Future<List<RoutineEntry>> forRoutine(String routineId) =>
      select(filter: (q) => q.eq('routine_id', routineId));

  Future<List<RoutineEntry>> forCourse(String courseId) =>
      select(filter: (q) => q.eq('course_id', courseId));

  /// A course's entries in [sessionId]'s routines, with each routine's type.
  /// Students get published routines only (RLS).
  Future<List<(RoutineEntry, RoutineType)>> forCourseInSession(
    String courseId,
    String sessionId,
  ) => SupabaseTable.guard(() async {
    final data = await rows
        .select('*, routines!inner(type, session_id)')
        .eq('course_id', courseId)
        .eq('routines.session_id', sessionId)
        .order('exam_date')
        .order('day_of_week')
        .order('start_time');
    return [
      for (final r in data)
        (
          RoutineEntry.fromJson(r),
          RoutineType.fromDb((r['routines'] as Json)['type'] as String),
        ),
    ];
  });

  Future<List<RoutineEntry>> insertAll(List<RoutineEntry> entries) =>
      insertRows([for (final e in entries) e.toJson()]);

  Future<void> deleteAllOf(String routineId) =>
      SupabaseTable.guard(() => rows.delete().eq('routine_id', routineId));
}

// -------------------------------------------------------------- exam duties

/// Visible to department admins only (not students).
class ExamDutyRepository extends CrudRepository<ExamDuty> {
  ExamDutyRepository(super.client);

  @override
  String get table => 'exam_duties';
  @override
  List<ColumnOrder> get defaultSort => const [ColumnOrder('room')];
  @override
  ExamDuty fromJson(Json json) => ExamDuty.fromJson(json);
  @override
  Json toJson(ExamDuty item) => item.toJson();
  @override
  String? idOf(ExamDuty item) => item.id;

  Future<List<ExamDuty>> forEntry(String routineEntryId) =>
      select(filter: (q) => q.eq('routine_entry_id', routineEntryId));

  Future<List<ExamDuty>> forTeacher(String teacherId) =>
      select(filter: (q) => q.eq('teacher_id', teacherId));
}

// ------------------------------------------------------------------ notices

class NoticeRepository extends CrudRepository<Notice> {
  NoticeRepository(super.client, this.files);

  final FileStore files;

  @override
  String get table => 'notices';
  @override
  List<ColumnOrder> get defaultSort => const [
    ColumnOrder('is_pinned', ascending: false),
    ColumnOrder('published_at', ascending: false),
  ];
  @override
  Notice fromJson(Json json) => Notice.fromJson(json);
  @override
  Json toJson(Notice item) => item.toJson();
  @override
  String? idOf(Notice item) => item.id;

  /// Published notices: university-wide ones plus [departmentId]'s
  /// (or every department's when null). Pinned first, newest first.
  Future<List<Notice>> feed({
    String? departmentId,
    String? category,
    int limit = 50,
  }) => select(
    limit: limit,
    filter: (q) {
      var f = q
          .not('published_at', 'is', null)
          .lte('published_at', DateTime.now().toUtc().toIso8601String());
      if (departmentId != null) {
        f = f.or('department_id.is.null,department_id.eq.$departmentId');
      }
      if (category != null) f = f.eq('category', category);
      return f;
    },
  );

  /// Unpublished notices of a department (admins only).
  Future<List<Notice>> drafts(String? departmentId) => select(
    filter: (q) {
      final f = q.isFilter('published_at', null);
      return departmentId == null
          ? f.isFilter('department_id', null)
          : f.eq('department_id', departmentId);
    },
    sort: const [ColumnOrder('created_at', ascending: false)],
  );

  Future<Notice> publish(String id, {DateTime? at}) => updateRows(
    {'published_at': (at ?? DateTime.now()).toUtc().toIso8601String()},
    {'id': id},
  );

  Future<Notice> setPinned(String id, bool pinned) =>
      updateRows({'is_pinned': pinned}, {'id': id});

  /// Uploads to `notices/<department or "university">/<notice>/<file>` and
  /// stores the path on the notice.
  Future<Notice> attachFile(
    Notice notice, {
    required String fileName,
    required List<int> bytes,
    required String contentType,
  }) async {
    final id = notice.id;
    if (id == null) throw ArgumentError('Save the notice first');
    final folder = notice.departmentId ?? 'university';
    final path = '$folder/$id/${FileStore.safeFileName(fileName)}';
    await files.upload(
      FileBucket.notices,
      path,
      bytes is Uint8List ? bytes : Uint8List.fromList(bytes),
      contentType: contentType,
    );
    return updateRows({'attachment_path': path}, {'id': id});
  }

  Future<String> attachmentUrl(Notice notice) {
    final path = notice.attachmentPath;
    if (path == null) throw ArgumentError('This notice has no attachment');
    return files.signedUrl(FileBucket.notices, path);
  }
}
