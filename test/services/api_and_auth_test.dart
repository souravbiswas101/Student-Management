import 'package:flutter_test/flutter_test.dart';
import 'package:student_management_app/core/errors/app_exception.dart';
import 'package:student_management_app/core/services/key_value_store.dart';
import 'package:student_management_app/core/services/login_service.dart';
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
    auth = AuthProvider(
      store: store,
      api: EduTrackApi(server.client()),
      login: server.login,
    );
  });

  group('AuthProvider (Firebase login)', () {
    test(
      'Continue with Google: student account in the chosen department',
      () async {
        await auth.refreshStatus(); // one department → chosen automatically
        server.googleEmail = 'nusrat@gmail.com';
        final user = await auth.signInWithGoogle(role: UserRole.student);
        expect(user!.role, UserRole.student);
        expect(
          server.requests.map((r) => r.url.path),
          containsAllInOrder(['/api/auth/google', '/api/auth/session']),
        );
      },
    );

    test('Continue with Google as admin on a new server: main admin', () async {
      server.needsSetup = true;
      await auth.refreshStatus();
      expect(auth.needsSetup, isTrue);
      server.googleEmail = 'owner@gmail.com';
      final user = await auth.signInWithGoogle(role: UserRole.admin);
      expect(user!.role, UserRole.admin);
      expect(auth.needsSetup, isFalse);
    });

    test(
      'Login page Google (no role): a new Google user gets an account',
      () async {
        server.googleEmail = 'someone.new@gmail.com';
        final user = await auth.signInWithGoogle();
        expect(user!.role, UserRole.student);
        expect(
          server.requests.map((r) => r.url.path),
          containsAllInOrder(['/api/auth/google', '/api/auth/session']),
        );
      },
    );

    test('Continue with Google: closing the picker does nothing', () async {
      await auth.refreshStatus();
      server.googleEmail = null;
      expect(await auth.signInWithGoogle(role: UserRole.student), isNull);
      expect(auth.isLoggedIn, isFalse);
    });

    test('Continue with Google as teacher uses the existing account', () async {
      server.googleEmail = 'rahima@psy.edu';
      final user = await auth.signInWithGoogle(role: UserRole.teacher);
      expect(user!.role, UserRole.teacher);
      expect(
        server.requests.map((r) => r.url.path),
        isNot(contains('/api/auth/google')),
      );
    });

    test('login sends the Firebase ID token as Bearer', () async {
      await auth.signIn(
        email: 'rahima@psy.edu',
        password: 'teach123',
        role: UserRole.teacher,
      );
      expect(auth.currentUser!.role, UserRole.teacher);
      expect(auth.currentUser!.department!.code, 'PSY');
      expect(server.login.token, startsWith('fb-'));

      await auth.api.me();
      expect(
        server.requests.last.headers['Authorization'],
        'Bearer ${server.login.token}',
      );
    });

    test('server errors come through as readable messages', () async {
      await expectLater(
        auth.signIn(
          email: 'rahima@psy.edu',
          password: 'x',
          role: UserRole.teacher,
        ),
        throwsA(
          isA<LoginException>().having(
            (e) => e.message,
            'message',
            'Wrong email or password.',
          ),
        ),
      );
      // Firebase said no, so the app asked the server to move an old account.
      expect(server.requests.last.url.path, '/api/auth/migrate');
      await expectLater(
        auth.signIn(
          email: 'rahima@psy.edu',
          password: 'teach123',
          role: UserRole.admin,
        ),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 403)),
      );
      expect(auth.isLoggedIn, isFalse);
      // Wrong role: the Firebase login is ended again.
      expect(server.login.hasSession, isFalse);
    });

    test('session survives a restart, even offline', () async {
      await auth.signIn(
        email: 'sadia@psy.edu',
        password: 'study12',
        role: UserRole.student,
      );
      server.offline = true;
      final again = AuthProvider(
        store: store,
        api: EduTrackApi(server.client()),
        login: server.login,
      );
      await again.init();
      expect(again.currentUser!.email, 'sadia@psy.edu');
      expect(again.serverError, isNotNull);
    });

    test('revoked access logs the user out on the next request', () async {
      await auth.signIn(
        email: 'rahima@psy.edu',
        password: 'teach123',
        role: UserRole.teacher,
      );
      server.revoke('rahima@psy.edu');
      await expectLater(auth.api.me(), throwsA(isA<ApiException>()));
      expect(auth.isLoggedIn, isFalse);
      expect(auth.takeKickedOutMessage(), contains('disabled'));
      expect(server.login.hasSession, isFalse);
    });
  });

  group('ApiRepository', () {
    test('uses the offline copy when the server cannot be reached', () async {
      await auth.signIn(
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
      await auth.signIn(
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

    await auth.signIn(
      email: 'admin@psy.edu',
      password: 'secret1',
      role: UserRole.admin,
    );
    await Future<void>.delayed(Duration.zero);
    await sync.reloadAll();
    expect(courses.count, 3);
    expect(schedules.count, 4);
    expect(exams.count, 1);
    expect(users.count, 4); // admin only (incl. the main admin)
    expect(store.getString('cache/courses'), isNotNull);

    await auth.logout();
    expect(courses.count, 0);
    expect(users.count, 0);
    await Future<void>.delayed(Duration.zero);
    expect(store.getString('cache/courses'), isNull);
  });

  test(
    'DataSync reloads when the app comes back (at most once a minute)',
    () async {
      var now = DateTime(2026, 11, 30, 9);
      final repos = AppRepositories.api(auth.client, cache: store);
      final courses = CourseProvider(repos.courses);
      final sync = DataSync(
        auth: auth,
        repositories: repos,
        users: UserProvider(repos.users),
        teachers: TeacherProvider(repos.teachers),
        courses: courses,
        schedules: ScheduleProvider(repos.schedules),
        exams: ExamProvider(repos.exams),
        clock: () => now,
      );
      addTearDown(sync.dispose);

      await sync.onAppResumed(); // logged out: nothing to load
      expect(server.requests, isEmpty);

      await auth.signIn(
        email: 'sadia@psy.edu',
        password: 'study12',
        role: UserRole.student,
      );
      await Future<void>.delayed(Duration.zero);
      await sync.reloadAll();
      final afterLogin = server.requests.length;

      now = now.add(const Duration(seconds: 20));
      await sync.onAppResumed(); // just loaded: skip
      expect(server.requests.length, afterLogin);

      now = now.add(const Duration(minutes: 2));
      await sync.onAppResumed(); // admin may have changed the routine
      expect(
        server.requests.skip(afterLogin).map((r) => r.url.path),
        containsAll(['/api/courses', '/api/schedules', '/api/exams']),
      );
    },
  );
}
