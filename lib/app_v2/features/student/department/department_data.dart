import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../data/supabase/models/models.dart';
import '../../../providers.dart';

/// Read-only data for the student Department pages.
final departmentByIdProvider = FutureProvider.family<Department?, String>(
  (ref, id) => ref.watch(repositoriesProvider).departments.byId(id),
);

final allDepartmentsProvider = FutureProvider<List<Department>>(
  (ref) => ref.watch(repositoriesProvider).departments.all(),
);

final currentSessionProvider = FutureProvider<AcademicSession?>(
  (ref) => ref.watch(repositoriesProvider).sessions.current(),
);

final semestersProvider = FutureProvider.family<List<Semester>, String>(
  (ref, deptId) =>
      ref.watch(repositoriesProvider).semesters.byDepartment(deptId),
);

final departmentCoursesProvider = FutureProvider.family<List<Course>, String>(
  (ref, deptId) => ref.watch(repositoriesProvider).courses.byDepartment(deptId),
);

final departmentTeachersProvider = FutureProvider.family<List<Teacher>, String>(
  (ref, deptId) =>
      ref.watch(repositoriesProvider).teachers.byDepartment(deptId),
);

final departmentNoticesProvider = FutureProvider.family<List<Notice>, String>(
  (ref, deptId) =>
      ref.watch(repositoriesProvider).notices.feed(departmentId: deptId),
);

/// Published routines of the current session.
final publishedRoutinesProvider = FutureProvider.family<List<Routine>, String>((
  ref,
  deptId,
) async {
  final session = await ref.watch(currentSessionProvider.future);
  if (session == null) return const [];
  return ref
      .watch(repositoriesProvider)
      .routines
      .forDepartment(deptId, sessionId: session.id, publishedOnly: true);
});

final routineProvider = FutureProvider.family<Routine?, String>(
  (ref, id) => ref.watch(repositoriesProvider).routines.byId(id),
);

final routineEntriesProvider =
    FutureProvider.family<List<RoutineEntry>, String>(
      (ref, routineId) =>
          ref.watch(repositoriesProvider).routineEntries.forRoutine(routineId),
    );

typedef SemesterKey = ({String deptId, int number});

class CourseRow {
  const CourseRow(this.course, this.teacher);

  final Course course;

  /// Teacher for the current session, if assigned.
  final Teacher? teacher;
}

class SemesterPage {
  const SemesterPage(this.semester, this.courses);

  final Semester semester;
  final List<CourseRow> courses;
}

/// A semester's courses with this session's teachers.
final semesterPageProvider = FutureProvider.family<SemesterPage?, SemesterKey>((
  ref,
  key,
) async {
  final semesters = await ref.watch(semestersProvider(key.deptId).future);
  final match = semesters.where((s) => s.number == key.number);
  if (match.isEmpty) return null;
  final semester = match.first;

  final repos = ref.watch(repositoriesProvider);
  final session = await ref.watch(currentSessionProvider.future);
  final (courses, teachers, assignments) = await (
    repos.courses.bySemester(semester.id!),
    ref.watch(departmentTeachersProvider(key.deptId).future),
    session == null
        ? Future.value(const <CourseAssignment>[])
        : repos.assignments.forSession(session.id!),
  ).wait;

  final teacherById = {for (final t in teachers) t.id!: t};
  final teacherOfCourse = {
    for (final a in assignments) a.courseId: teacherById[a.teacherId],
  };
  return SemesterPage(semester, [
    for (final c in courses) CourseRow(c, teacherOfCourse[c.id]),
  ]);
});

class CoursePage {
  const CoursePage({
    required this.course,
    this.teacher,
    this.syllabus,
    this.classes = const [],
    this.exams = const [],
  });

  final Course course;
  final Teacher? teacher;
  final Syllabus? syllabus;
  final List<RoutineEntry> classes;
  final List<(RoutineEntry, RoutineType)> exams;
}

/// Everything on a course page.
final coursePageProvider = FutureProvider.family<CoursePage?, String>((
  ref,
  courseId,
) async {
  final repos = ref.watch(repositoriesProvider);
  final course = await repos.courses.byId(courseId);
  if (course == null) return null;
  final session = await ref.watch(currentSessionProvider.future);
  final sid = session?.id;

  final (syllabus, assignment, entries) = await (
    repos.syllabus.forCourse(courseId),
    sid == null
        ? Future<CourseAssignment?>.value()
        : repos.assignments.forCourse(courseId, sid),
    sid == null
        ? Future.value(const <(RoutineEntry, RoutineType)>[])
        : repos.routineEntries.forCourseInSession(courseId, sid),
  ).wait;

  final teacher = assignment == null
      ? null
      : await repos.teachers.byId(assignment.teacherId);

  return CoursePage(
    course: course,
    teacher: teacher,
    syllabus: syllabus,
    classes:
        [
          for (final (e, type) in entries)
            if (type == RoutineType.classRoutine) e,
        ]..sort(
          (a, b) =>
              _weekOrder(a.dayOfWeek!).compareTo(_weekOrder(b.dayOfWeek!)) != 0
              ? _weekOrder(a.dayOfWeek!).compareTo(_weekOrder(b.dayOfWeek!))
              : a.startTime.compareTo(b.startTime),
        ),
    exams: [
      for (final x in entries)
        if (x.$2.isExam) x,
    ],
  );
});

/// Bangladesh week order: Saturday first, Friday last.
int _weekOrder(int isoDay) => (isoDay + 1) % 7;

/// Same order, for screens.
int weekOrder(int isoDay) => _weekOrder(isoDay);

final syllabusPdfUrlProvider = FutureProvider.family<String, String>((
  ref,
  courseId,
) async {
  final repos = ref.watch(repositoriesProvider);
  final syllabus = await repos.syllabus.forCourse(courseId);
  if (syllabus?.pdfPath == null) throw StateError('No PDF for this course');
  return repos.syllabus.pdfUrl(syllabus!);
});
