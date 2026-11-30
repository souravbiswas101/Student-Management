import '../core/errors/app_exception.dart';
import '../data/models/app_user.dart';
import '../data/models/teacher.dart';
import '../data/services/edutrack_api.dart';
import 'course_provider.dart';
import 'exam_provider.dart';
import 'schedule_provider.dart';
import 'teacher_provider.dart';
import 'user_provider.dart';

/// Admin operations that go to the server and touch more than one list
/// (e.g. deleting a teacher also deletes their classes and login).
/// After each one, the affected lists are reloaded from the server.
class AdminActions {
  AdminActions({
    required this.api,
    required this.users,
    required this.teachers,
    required this.courses,
    required this.schedules,
    required this.exams,
  });

  final EduTrackApi api;
  final UserProvider users;
  final TeacherProvider teachers;
  final CourseProvider courses;
  final ScheduleProvider schedules;
  final ExamProvider exams;

  /// Creates or updates a teacher profile and its login account.
  /// [password] is required for new teachers; for existing ones,
  /// leave it empty to keep the old password.
  Future<void> saveTeacher({
    Teacher? existing,
    required String name,
    required String email,
    required String designation,
    required String phone,
    required String password,
    required bool hasAccess,
  }) async {
    if (existing == null && password.isEmpty) {
      throw const ValidationException('Set a login password for the teacher.');
    }
    await api.saveTeacher(
      id: existing?.id,
      name: name,
      email: email,
      designation: designation,
      phone: phone,
      password: password,
      hasAccess: hasAccess,
    );
    await Future.wait([teachers.load(), users.load()]);
  }

  Future<void> deleteTeacher(Teacher teacher) async {
    await api.client.delete('/teachers/${Uri.encodeComponent(teacher.id)}');
    await Future.wait([teachers.load(), schedules.load(), users.load()]);
  }

  Future<void> deleteCourse(String code) async {
    await api.client.delete('/courses/${Uri.encodeComponent(code)}');
    await Future.wait([courses.load(), schedules.load(), exams.load()]);
  }

  Future<void> createAdmin({
    required String name,
    required String email,
    required String password,
  }) async {
    await api.createAdmin(name: name, email: email, password: password);
    await users.load();
  }

  Future<void> setAccess(AppUser user, bool isActive) async {
    await api.setAccess(user.id, isActive);
    await users.load();
  }

  Future<void> setPassword(AppUser user, String password) =>
      api.setPassword(user.id, password);

  Future<void> deleteAccount(AppUser user) async {
    await api.client.delete('/users/${Uri.encodeComponent(user.id)}');
    await users.load();
  }

  Future<UploadResult> uploadRoutine(
    String csv, {
    required bool replace,
  }) async {
    final r = await api.uploadRoutine(csv, replace: replace);
    await schedules.load();
    return r;
  }

  Future<UploadResult> uploadSyllabus(String csv) async {
    final r = await api.uploadSyllabus(csv);
    await courses.load();
    return r;
  }

  Future<UploadResult> uploadExams(
    String csv, {
    String? defaultType,
    required bool replace,
  }) async {
    final r = await api.uploadExams(
      csv,
      defaultType: defaultType,
      replace: replace,
    );
    await exams.load();
    return r;
  }

  Future<void> deleteWholeRoutine() async {
    await api.deleteWholeRoutine();
    await schedules.load();
  }

  /// Deletes all teachers, the routine and exams. The syllabus and
  /// admin/student accounts stay.
  Future<void> eraseAllData() async {
    await api.eraseDepartmentData();
    await Future.wait([
      teachers.load(),
      schedules.load(),
      exams.load(),
      users.load(),
    ]);
  }
}
