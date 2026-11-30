import 'package:student_management_app/core/services/key_value_store.dart';
import 'package:student_management_app/core/services/notification_service.dart';
import 'package:student_management_app/data/repositories/app_repositories.dart';
import 'package:student_management_app/providers/course_provider.dart';
import 'package:student_management_app/providers/exam_provider.dart';
import 'package:student_management_app/providers/schedule_provider.dart';
import 'package:student_management_app/providers/teacher_provider.dart';

import 'fixtures.dart';

/// Providers on in-memory repositories, filled with [Fixtures].
class TestEnv {
  TestEnv._(this.repos)
    : teachers = TeacherProvider(repos.teachers),
      courses = CourseProvider(repos.courses),
      schedules = ScheduleProvider(repos.schedules),
      exams = ExamProvider(repos.exams);

  final store = MemoryStore();
  final notifications = FakeNotificationService();
  final AppRepositories repos;
  final TeacherProvider teachers;
  final CourseProvider courses;
  final ScheduleProvider schedules;
  final ExamProvider exams;

  static Future<TestEnv> create() async {
    final repos = AppRepositories.inMemory();
    for (final t in Fixtures.teachers) {
      await repos.teachers.add(t);
    }
    for (final c in Fixtures.courses) {
      await repos.courses.add(c);
    }
    for (final s in Fixtures.schedules) {
      await repos.schedules.add(s);
    }
    for (final e in Fixtures.exams) {
      await repos.exams.add(e);
    }
    final env = TestEnv._(repos);
    await Future.wait([
      env.teachers.load(),
      env.courses.load(),
      env.schedules.load(),
      env.exams.load(),
    ]);
    return env;
  }
}
