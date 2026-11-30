import 'package:flutter_test/flutter_test.dart';
import 'package:student_management_app/core/errors/app_exception.dart';
import 'package:student_management_app/core/services/key_value_store.dart';
import 'package:student_management_app/data/models/course.dart';
import 'package:student_management_app/data/models/user_role.dart';
import 'package:student_management_app/data/repositories/api_repository.dart';
import 'package:student_management_app/data/repositories/app_repositories.dart';
import 'package:student_management_app/data/services/edutrack_api.dart';
import 'package:student_management_app/providers/auth_provider.dart';
import 'package:student_management_app/providers/course_provider.dart';
import 'package:student_management_app/providers/data_sync.dart';
import 'package:student_management_app/providers/exam_provider.dart';
import 'package:student_management_app/providers/schedule_provider.dart';
import 'package:student_management_app/providers/teacher_provider.dart';
import 'package:student_management_app/providers/user_provider.dart';

import '../fake_backend.dart';

void main() {
  late FakeBackend server;
  late MemoryStore store;
  late AuthProvider auth;

  setUp(() {
    server = FakeBackend();
    store = MemoryStore();
    auth = AuthProvider(store: store, api: EduTrackApi(server.client()));
  });

  group('AuthProvider (JWT)', () {
    test('login stores the token and sends it as Bearer', () async {
      await auth.login(
        email: 'rahima@psy.edu',
        password: 'teach123',
        role: UserRole.teacher,
      );
      expect(auth.currentUser!.role, UserRole.teacher);
      expect(auth.currentUser!.department!.code, 'PSY');
      expect(store.getString('session.token'), startsWith('jwt-'));

      await auth.api.me();
      expect(
        server.requests.last.headers['Authorization'],
        'Bearer ${store.getString('session.token')}',
      );
    });

    test('server errors come through as readable messages', () async {
      await expectLater(
        auth.login(
          email: 'rahima@psy.edu',
          password: 'x',
          role: UserRole.teacher,
        ),
        throwsA(
          isA<ApiException>().having(
            (e) => e.message,
            'message',
            'Wrong email or password.',
          ),
        ),
      );
      await expectLater(
        auth.login(
          email: 'rahima@psy.edu',
          password: 'teach123',
          role: UserRole.admin,
        ),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 403)),
      );
      expect(auth.isLoggedIn, isFalse);
    });

    test('session survives a restart, even offline', () async {
      await auth.login(
        email: 'sadia@psy.edu',
        password: 'study12',
        role: UserRole.student,
      );
      server.offline = true;
      final again = AuthProvider(
        store: store,
        api: EduTrackApi(server.client()),
      );
      await again.init();
      expect(again.currentUser!.email, 'sadia@psy.edu');
      expect(again.serverError, isNotNull);
    });

    test('revoked access logs the user out on the next request', () async {
      await auth.login(
        email: 'rahima@psy.edu',
        password: 'teach123',
        role: UserRole.teacher,
      );
      server.revoke('rahima@psy.edu');
      await expectLater(auth.api.me(), throwsA(isA<ApiException>()));
      expect(auth.isLoggedIn, isFalse);
      expect(auth.takeKickedOutMessage(), contains('disabled'));
      expect(store.getString('session.token'), isNull);
    });
  });

  group('ApiRepository', () {
    test('uses the offline copy when the server cannot be reached', () async {
      await auth.login(
        email: 'sadia@psy.edu',
        password: 'study12',
        role: UserRole.student,
      );
      final repo = ApiRepository<Course>(
        client: auth.client,
        path: '/courses',
        idOf: (c) => c.code,
        toMap: (c) => c.toMap(),
        fromMap: Course.fromMap,
        cache: store,
      );
      expect(await repo.getAll(), hasLength(3));
      server.offline = true;
      expect(await repo.getAll(), hasLength(3));

      await repo.clearCache();
      expect(repo.getAll(), throwsA(isA<NetworkException>()));
    });

    test('students cannot write (403 from server)', () async {
      await auth.login(
        email: 'sadia@psy.edu',
        password: 'study12',
        role: UserRole.student,
      );
      final repos = AppRepositories.api(auth.client);
      await expectLater(
        repos.courses.add(
          const Course(code: 'PSY 999', title: 'X', credit: 3, semester: 1),
        ),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 403)),
      );
    });
  });

  test('DataSync loads data on login and clears it on logout', () async {
    final repos = AppRepositories.api(auth.client, cache: store);
    final users = UserProvider(repos.users);
    final teachers = TeacherProvider(repos.teachers);
    final courses = CourseProvider(repos.courses);
    final schedules = ScheduleProvider(repos.schedules);
    final exams = ExamProvider(repos.exams);
    final sync = DataSync(
      auth: auth,
      repositories: repos,
      users: users,
      teachers: teachers,
      courses: courses,
      schedules: schedules,
      exams: exams,
    );
    addTearDown(sync.dispose);

    await auth.login(
      email: 'admin@psy.edu',
      password: 'secret1',
      role: UserRole.admin,
    );
    await Future<void>.delayed(Duration.zero);
    await sync.reloadAll();
    expect(courses.count, 3);
    expect(schedules.count, 4);
    expect(exams.count, 1);
    expect(users.count, 3); // admin only
    expect(store.getString('cache/courses'), isNotNull);

    await auth.logout();
    expect(courses.count, 0);
    expect(users.count, 0);
    await Future<void>.delayed(Duration.zero);
    expect(store.getString('cache/courses'), isNull);
  });
}
