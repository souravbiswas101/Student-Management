import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/supabase/models/models.dart';
import '../../../data/supabase/repositories/repositories.dart';
import '../../providers.dart';
import '../auth/auth_controller.dart';
import '../student/department/department_data.dart';
import '../shared/course/course_overview_screen.dart';
import '../shared/search/search_providers.dart';
import 'lab_dashboard_screen.dart';

/// The lab admin's own department. Every query below is scoped to it, and
/// the database (RLS) refuses anything else anyway.
final labDeptIdProvider = Provider<String?>(
  (ref) => ref.watch(currentProfileProvider)?.departmentId,
);

/// Semester picked on the Courses / Routines tabs (1–8).
final labSemesterProvider = NotifierProvider<SelectedSemester, int>(
  SelectedSemester.new,
);

class SelectedSemester extends Notifier<int> {
  @override
  int build() => 1;

  void select(int number) => state = number.clamp(1, 8);
}

final semesterCoursesProvider = FutureProvider.family<List<Course>, String>(
  (ref, semesterId) =>
      ref.watch(repositoriesProvider).courses.bySemester(semesterId),
);

final sessionAssignmentsProvider =
    FutureProvider.family<List<CourseAssignment>, String>(
      (ref, sessionId) =>
          ref.watch(repositoriesProvider).assignments.forSession(sessionId),
    );

final allSessionsProvider = FutureProvider<List<AcademicSession>>(
  (ref) => ref.watch(repositoriesProvider).sessions.all(),
);

final syllabusProvider = FutureProvider.family<Syllabus?, String>(
  (ref, courseId) =>
      ref.watch(repositoriesProvider).syllabus.forCourse(courseId),
);

final courseByIdProvider = FutureProvider.family<Course?, String>(
  (ref, id) => ref.watch(repositoriesProvider).courses.byId(id),
);

typedef RoutineKey = ({String semesterId, RoutineType type});

/// This session's routine of [RoutineKey] (draft or published), if made.
final labRoutineProvider = FutureProvider.family<Routine?, RoutineKey>((
  ref,
  key,
) async {
  final dept = ref.watch(labDeptIdProvider);
  final session = await ref.watch(currentSessionProvider.future);
  if (dept == null || session == null) return null;
  final list = await ref
      .watch(repositoriesProvider)
      .routines
      .forDepartment(
        dept,
        sessionId: session.id,
        semesterId: key.semesterId,
        type: key.type,
      );
  return list.isEmpty ? null : list.first;
});

final labActionsProvider = Provider<LabActions>(LabActions.new);

/// Every write the lab admin makes, followed by a refresh of what shows it.
/// Errors (RLS, clashes, duplicates) come back as AppException messages.
class LabActions {
  LabActions(this._ref);

  final Ref _ref;

  SupabaseRepositories get _repos => _ref.read(repositoriesProvider);

  void _refresh() {
    for (final p in [
      semestersProvider,
      departmentCoursesProvider,
      departmentTeachersProvider,
      semesterCoursesProvider,
      sessionAssignmentsProvider,
      syllabusProvider,
      courseByIdProvider,
      labRoutineProvider,
      routineEntriesProvider,
      routineProvider,
      publishedRoutinesProvider,
      semesterPageProvider,
      coursePageProvider,
      labDashboardProvider,
      courseOverviewProvider,
      teacherOverviewProvider,
      searchResultsProvider,
    ]) {
      _ref.invalidate(p);
    }
  }

  Future<T> _do<T>(Future<T> Function() action) async {
    final result = await action();
    _refresh();
    return result;
  }

  // Courses
  Future<Course> saveCourse(Course c) => _do(
    () => c.id == null ? _repos.courses.insert(c) : _repos.courses.update(c),
  );
  Future<void> deleteCourse(String id) => _do(() => _repos.courses.delete(id));

  // Syllabus
  Future<Syllabus> saveSyllabusText(
    String courseId,
    String text, {
    String? pdfPath,
  }) => _do(
    () => _repos.syllabus.save(
      Syllabus(courseId: courseId, content: text.trim(), pdfPath: pdfPath),
    ),
  );
  Future<Syllabus> uploadSyllabusPdf({
    String? departmentId,
    required String courseId,
    required String fileName,
    required Uint8List bytes,
  }) => _do(
    () => _repos.syllabus.attachPdf(
      departmentId: departmentId ?? _ref.read(labDeptIdProvider)!,
      courseId: courseId,
      fileName: fileName,
      bytes: bytes,
    ),
  );
  Future<Syllabus?> removeSyllabusPdf(Syllabus s) =>
      _do(() => _repos.syllabus.removePdf(s));

  // Teachers
  Future<Teacher> saveTeacher(Teacher t) => _do(
    () => t.id == null ? _repos.teachers.insert(t) : _repos.teachers.update(t),
  );
  Future<void> deleteTeacher(String id) =>
      _do(() => _repos.teachers.delete(id));

  // Course assignment (current session)
  Future<void> assignTeacher({
    required String courseId,
    required String sessionId,
    required String? teacherId,
  }) => _do(
    () => teacherId == null
        ? _repos.assignments.unassign(courseId, sessionId)
        : _repos.assignments.assign(
            CourseAssignment(
              courseId: courseId,
              teacherId: teacherId,
              sessionId: sessionId,
            ),
          ),
  );

  // Routines
  Future<Routine> createRoutine({
    required String semesterId,
    required String sessionId,
    required RoutineType type,
  }) => _do(
    () => _repos.routines.insert(
      Routine(
        departmentId: _ref.read(labDeptIdProvider)!,
        semesterId: semesterId,
        sessionId: sessionId,
        type: type,
      ),
    ),
  );
  Future<Routine> setPublished(String routineId, bool published) =>
      _do(() => _repos.routines.setPublished(routineId, published));

  Future<RoutineEntry> saveEntry(RoutineEntry e) => _do(
    () => e.id == null
        ? _repos.routineEntries.insert(e)
        : _repos.routineEntries.update(e),
  );
  Future<void> deleteEntry(String id) =>
      _do(() => _repos.routineEntries.delete(id));
}
