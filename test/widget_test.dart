import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:student_management_app/app.dart';
import 'package:student_management_app/core/constants/app_constants.dart';
import 'package:student_management_app/core/services/key_value_store.dart';
import 'package:student_management_app/core/services/notification_service.dart';
import 'package:student_management_app/data/repositories/app_repositories.dart';
import 'package:student_management_app/data/services/edutrack_api.dart';

import 'fake_backend.dart';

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
}
