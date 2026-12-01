import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:student_management_app/app.dart';
import 'package:student_management_app/core/constants/app_constants.dart';
import 'package:student_management_app/core/services/key_value_store.dart';
import 'package:student_management_app/core/services/notification_service.dart';
import 'package:student_management_app/data/repositories/app_repositories.dart';
import 'package:student_management_app/data/services/edutrack_api.dart';

import 'fake_backend.dart';
import 'fixtures.dart';

Future<void> _startApp(WidgetTester tester, FakeBackend server) async {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 2.6;
  addTearDown(tester.view.reset);

  final store = MemoryStore();
  final client = server.client();
  await tester.pumpWidget(
    EduTrackApp(
      store: store,
      api: EduTrackApi(client),
      repositories: AppRepositories.api(client, cache: store),
      notifications: FakeNotificationService(),
      login: server.login,
    ),
  );
  expect(find.text(AppConstants.appName), findsOneWidget);
  await tester.pump(AppConstants.splashDuration);
  await tester.pumpAndSettle();
  expect(find.byKey(const Key('open-login')), findsOneWidget);
  expect(find.byKey(const Key('open-register')), findsOneWidget);
}

/// One Login button for everyone: the server's role opens the right home.
Future<void> _login(WidgetTester tester, String email, String password) async {
  await tester.tap(find.byKey(const Key('open-login')));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextFormField).at(0), email);
  await tester.enterText(find.byType(TextFormField).at(1), password);
  await tester.tap(find.widgetWithText(FilledButton, 'Login'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('student: search teacher → routine, course code → exams', (
    tester,
  ) async {
    await _startApp(tester, FakeBackend());
    await _login(tester, 'sadia@psy.edu', 'study12');
    expect(find.text('Hello, Sadia 👋'), findsOneWidget);

    await tester.tap(find.text('Search').last);
    await tester.pumpAndSettle();

    // Teacher name → whole routine.
    await tester.enterText(find.byType(TextField).first, 'rahima');
    await tester.pumpAndSettle();
    expect(find.text('Teachers (1)'), findsOneWidget);
    expect(find.textContaining('PSY 150 — Introduction'), findsOneWidget);
    expect(find.textContaining('3 classes / week'), findsOneWidget);

    // Course code → mid term scheduled, final not yet.
    await tester.enterText(find.byType(TextField).first, 'psy 112');
    await tester.pumpAndSettle();
    expect(find.text('Developmental Psychology I'), findsOneWidget);
    expect(find.text('Mid term'), findsOneWidget);
    expect(find.textContaining('Thu, 10 Dec 2099'), findsOneWidget);
    expect(find.text('Final exam: not scheduled yet'), findsOneWidget);

    // Students are read-only.
    expect(find.byType(FloatingActionButton), findsNothing);
  });

  testWidgets('teacher sees only their own routine (read-only)', (
    tester,
  ) async {
    await _startApp(tester, FakeBackend());
    await _login(tester, 'rahima@psy.edu', 'teach123');
    expect(find.text('Hello, Dr. Rahima Khatun 👋'), findsOneWidget);

    await tester.tap(find.text('Routine').last);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Options'), findsNothing);
    expect(find.byType(FloatingActionButton), findsNothing);
  });

  testWidgets('admin sees the exams tab with an add button', (tester) async {
    await _startApp(tester, FakeBackend());
    await _login(tester, 'admin@psy.edu', 'secret1');
    expect(find.text('Hello, Main 👋'), findsOneWidget);

    await tester.tap(find.text('Exams').last);
    await tester.pumpAndSettle();
    expect(find.textContaining('PSY 112 — Developmental'), findsOneWidget);
    expect(find.text('Add exam'), findsOneWidget);
  });

  testWidgets(
    'wrong password shows the server message, then any role logs in',
    (tester) async {
      await _startApp(tester, FakeBackend());
      await _login(tester, 'admin@psy.edu', 'wrongpass');
      expect(find.text('Wrong email or password.'), findsOneWidget);

      await tester.enterText(find.byType(TextFormField).at(0), 'sadia@psy.edu');
      await tester.enterText(find.byType(TextFormField).at(1), 'study12');
      await tester.tap(find.widgetWithText(FilledButton, 'Login'));
      await tester.pumpAndSettle();
      expect(find.text('Hello, Sadia 👋'), findsOneWidget);
    },
  );

  testWidgets(
    'register without a department → search every department → open one',
    (tester) async {
      await _startApp(tester, FakeBackend());
      await tester.tap(find.byKey(const Key('open-register')));
      await tester.pumpAndSettle();
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'Nabila Rahman');
      await tester.enterText(fields.at(1), 'nabila@gmail.com');
      await tester.enterText(fields.at(2), 'secret12');
      await tester.enterText(fields.at(3), 'secret12');
      await tester.tap(find.widgetWithText(FilledButton, 'Create account'));
      await tester.pumpAndSettle();

      // No department → the university-wide search is the home page.
      expect(find.text('Search all departments'), findsOneWidget);
      expect(find.text('Hello, Nabila 👋'), findsOneWidget);
      expect(find.text('All departments (1)'), findsOneWidget);

      // Course code → the course with its exams, from any department.
      await tester.enterText(find.byType(TextField).first, 'psy 112');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(find.text('Courses (1)'), findsOneWidget);
      expect(find.textContaining('Developmental Psychology I'), findsWidgets);

      // Department name → open it: routine, courses, exams, teachers.
      await tester.enterText(find.byType(TextField).first, 'psycho');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      await tester.tap(find.text(Fixtures.dept).first);
      await tester.pumpAndSettle();
      for (final tab in ['Routine', 'Courses', 'Exams', 'Teachers']) {
        expect(find.widgetWithText(Tab, tab), findsOneWidget);
      }
      await tester.tap(find.widgetWithText(Tab, 'Exams'));
      await tester.pumpAndSettle();
      expect(find.textContaining('PSY 112'), findsWidgets);
      await tester.tap(find.widgetWithText(Tab, 'Teachers'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Rahima'), findsWidgets);
      // Read-only: only the main admin gets the manage button.
      expect(find.byKey(const Key('manage-department')), findsNothing);
    },
  );

  testWidgets('a student with a department opens search from the app bar', (
    tester,
  ) async {
    await _startApp(tester, FakeBackend());
    await _login(tester, 'sadia@psy.edu', 'study12');
    await tester.tap(find.byKey(const Key('open-explore')));
    await tester.pumpAndSettle();
    expect(find.text('Search all departments'), findsOneWidget);
    expect(find.text('All departments (1)'), findsOneWidget);
  });

  testWidgets('main admin adds, edits and deletes a department from search', (
    tester,
  ) async {
    final server = FakeBackend();
    await _startApp(tester, server);
    await _login(tester, 'owner@uni.edu', 'owner12');
    await tester.tap(find.byKey(const Key('open-explore')));
    await tester.pumpAndSettle();
    expect(find.text('All departments (1)'), findsOneWidget);

    // Create.
    await tester.tap(find.byKey(const Key('add-department')));
    await tester.pumpAndSettle();
    final dialog = find.byType(AlertDialog);
    await tester.enterText(
      find.descendant(of: dialog, matching: find.byType(TextFormField)).at(0),
      'Department of Computer Science',
    );
    await tester.enterText(
      find.descendant(of: dialog, matching: find.byType(TextFormField)).at(1),
      'CSE',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect(find.text('All departments (2)'), findsOneWidget);
    expect(find.text('Department of Computer Science'), findsOneWidget);

    // Edit.
    await tester.tap(find.byKey(const Key('department-menu-CSE')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit name / code / faculty'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(of: dialog, matching: find.byType(TextFormField)).at(0),
      'Department of CSE',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect(find.text('Department of CSE'), findsOneWidget);
    expect(server.departments.last['name'], 'Department of CSE');

    // Delete.
    await tester.tap(find.byKey(const Key('department-menu-CSE')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(find.text('All departments (1)'), findsOneWidget);
    expect(server.departments, hasLength(1));
  });

  testWidgets('main admin makes a registered account a department admin', (
    tester,
  ) async {
    final server = FakeBackend();
    await _startApp(tester, server);
    await _login(tester, 'owner@uni.edu', 'owner12');
    await tester.tap(find.byKey(const Key('open-explore')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('department-menu-PSY')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Department admins'));
    await tester.pumpAndSettle();
    expect(find.text('PSY admins'), findsOneWidget);
    expect(find.text('Main Admin'), findsOneWidget); // admin@psy.edu

    // Registered account → admin with just the email.
    await tester.tap(find.byKey(const Key('add-department-admin')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextFormField),
      ),
      'sadia@psy.edu',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Make admin'));
    await tester.pumpAndSettle();
    expect(find.text('Sadia Islam'), findsOneWidget);
    expect(server.accountRole('sadia@psy.edu'), 'admin');

    // Remove again → back to student.
    await tester.tap(find.byTooltip('Remove as admin').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Remove'));
    await tester.pumpAndSettle();
    expect(find.text('Sadia Islam'), findsNothing);
    expect(server.accountRole('sadia@psy.edu'), 'student');
  });
}
