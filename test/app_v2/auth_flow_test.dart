import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:student_management_app/app_v2/features/auth/auth_controller.dart';
import 'package:student_management_app/app_v2/features/auth/auth_gateway.dart';
import 'package:student_management_app/app_v2/features/auth/profile_cache.dart';
import 'package:student_management_app/app_v2/routes.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show AuthApiException, AuthRetryableFetchException;

import 'harness.dart';

void main() {
  group('route guard', () {
    test('each state allows only its own pages', () {
      const out = SignedOut();
      expect(authRedirect(const AuthChecking(), '/login'), Routes.splash);
      expect(authRedirect(const AuthChecking(), Routes.splash), isNull);
      expect(authRedirect(out, Routes.studentOverview), Routes.login);
      expect(authRedirect(out, Routes.forgotPassword), isNull);
      expect(
        authRedirect(const PasswordRecovery(), Routes.labDashboard),
        Routes.resetPassword,
      );

      const student = SignedIn(kStudent);
      expect(authRedirect(student, Routes.studentSearch), isNull);
      expect(
        authRedirect(student, Routes.centralUsers),
        Routes.studentOverview,
      );
      expect(authRedirect(student, Routes.labRoutines), Routes.studentOverview);
      expect(authRedirect(student, '/studentx'), Routes.studentOverview);
      expect(authRedirect(student, Routes.login), Routes.studentOverview);

      const lab = SignedIn(kLab);
      expect(authRedirect(lab, Routes.centralDepartments), Routes.labDashboard);
      expect(authRedirect(lab, Routes.labNotices), isNull);

      const admin = SignedIn(kAdmin);
      expect(authRedirect(admin, Routes.labDashboard), Routes.centralDashboard);
      expect(authRedirect(admin, Routes.root), Routes.centralDashboard);
    });
  });

  test('Supabase auth errors become plain messages', () {
    AuthFailureKind kind(Object e) =>
        SupabaseAuthGateway.mapAuthException(e as dynamic).kind;
    expect(
      kind(const AuthApiException('x', code: 'invalid_credentials')),
      AuthFailureKind.wrongCredentials,
    );
    expect(
      kind(
        const AuthApiException('Invalid login credentials', statusCode: '400'),
      ),
      AuthFailureKind.wrongCredentials,
    );
    expect(kind(AuthRetryableFetchException()), AuthFailureKind.network);
    expect(
      kind(const AuthApiException('x', code: 'email_not_confirmed')),
      AuthFailureKind.emailNotConfirmed,
    );
    expect(
      kind(const AuthApiException('x', code: 'over_request_rate_limit')),
      AuthFailureKind.rateLimited,
    );
  });

  testWidgets('no saved session: splash, then login', (tester) async {
    final h = await startApp(tester);
    expect(h.location, Routes.login);
    expect(find.text('Student Management System'), findsOneWidget);
    expect(find.text('Forgot password?'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Sign in'), findsOneWidget);
  });

  testWidgets('empty form shows field errors, nothing is sent', (tester) async {
    final h = await startApp(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await h.settle();
    expect(find.text('Enter your email'), findsOneWidget);
    expect(find.text('Enter your password'), findsOneWidget);
  });

  testWidgets('wrong password: inline message, stays on login', (tester) async {
    final h = await startApp(tester);
    await h.signIn('student.cse@example.edu', 'nope');
    expect(find.text('Wrong email or password.'), findsOneWidget);
    expect(h.location, Routes.login);
  });

  testWidgets('no internet: inline message', (tester) async {
    final h = await startApp(
      tester,
      gateway: FakeAuthGateway()..offline = true,
    );
    await h.signIn('student.cse@example.edu');
    expect(
      find.text('No internet connection. Check your connection and try again.'),
      findsOneWidget,
    );
    expect(h.location, Routes.login);
  });

  testWidgets('student signs in to StudentShell and cannot leave it', (
    tester,
  ) async {
    final h = await startApp(tester);
    await h.signIn('student.cse@example.edu');
    expect(h.location, Routes.studentOverview);
    expect(find.text('Overview'), findsWidgets);
    expect(h.cache.saved?.id, kStudent.id);

    for (final forbidden in [
      Routes.centralDepartments,
      Routes.centralUsers,
      Routes.labDashboard,
      Routes.login,
    ]) {
      h.router.go(forbidden);
      await h.settle();
      expect(h.location, Routes.studentOverview, reason: forbidden);
    }
  });

  testWidgets('central admin lands on CentralAdminShell', (tester) async {
    final h = await startApp(tester);
    await h.signIn('admin@example.edu');
    expect(h.location, Routes.centralDashboard);
    expect(find.text('Users'), findsOneWidget);
    h.router.go(Routes.studentOverview);
    await h.settle();
    expect(h.location, Routes.centralDashboard);
  });

  testWidgets('saved session opens LabAdminShell after restart', (
    tester,
  ) async {
    final h = await startApp(
      tester,
      gateway: FakeAuthGateway(currentUserId: kLab.id),
    );
    expect(h.location, Routes.labDashboard);
    expect(find.text('Routines'), findsOneWidget);
  });

  testWidgets('inactive account: signed out with inline message', (
    tester,
  ) async {
    final g = FakeAuthGateway();
    g.profiles[kStudent.id] = kStudent.copyWith(isActive: false);
    final h = await startApp(tester, gateway: g);
    await h.signIn('student.cse@example.edu');

    expect(
      find.text('Your account is inactive, contact admin.'),
      findsOneWidget,
    );
    expect(h.location, Routes.login);
    expect(g.signOutCalls, greaterThan(0));
    expect(g.currentUserId, isNull);
  });

  testWidgets('saved session of a now-inactive account is signed out', (
    tester,
  ) async {
    final g = FakeAuthGateway(currentUserId: kLab.id);
    g.profiles[kLab.id] = kLab.copyWith(isActive: false);
    final h = await startApp(tester, gateway: g);
    expect(h.location, Routes.login);
    expect(
      find.text('Your account is inactive, contact admin.'),
      findsOneWidget,
    );
    expect(g.currentUserId, isNull);
  });

  testWidgets('deactivated while using the app: signed out on refresh', (
    tester,
  ) async {
    final g = FakeAuthGateway(currentUserId: kStudent.id);
    final h = await startApp(tester, gateway: g);
    expect(h.location, Routes.studentOverview);

    g.profiles[kStudent.id] = kStudent.copyWith(isActive: false);
    g.emit(AuthEvent.refreshed);
    await h.settle();
    expect(h.location, Routes.login);
    expect(
      find.text('Your account is inactive, contact admin.'),
      findsOneWidget,
    );
  });

  testWidgets('offline restart uses the saved profile', (tester) async {
    final cache = MemoryProfileCache()..saved = kStudent;
    final h = await startApp(
      tester,
      gateway: FakeAuthGateway(currentUserId: kStudent.id)..offline = true,
      cache: cache,
    );
    expect(h.location, Routes.studentOverview);
    expect(
      find.text('You are offline. Showing saved information.'),
      findsOneWidget,
    );
  });

  testWidgets('sign out from Account asks first, then shows login', (
    tester,
  ) async {
    final g = FakeAuthGateway(currentUserId: kStudent.id);
    final h = await startApp(tester, gateway: g);

    await tester.tap(find.text('Profile'));
    await h.settle();
    expect(find.text('CSE-2023-0142'), findsOneWidget);
    expect(find.text('Computer Science and Engineering'), findsOneWidget);

    await tester.tap(find.widgetWithText(OutlinedButton, 'Sign out'));
    await h.settle();
    expect(find.text('Sign out?'), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.widgetWithText(FilledButton, 'Sign out'),
      ),
    );
    await h.settle();

    expect(h.location, Routes.login);
    expect(g.currentUserId, isNull);
    expect(h.cache.saved, isNull);
  });

  testWidgets('forgot password sends a link, errors stay inline', (
    tester,
  ) async {
    final g = FakeAuthGateway();
    final h = await startApp(tester, gateway: g);
    await tester.enterText(
      find.byType(TextFormField).first,
      'student.cse@example.edu',
    );
    await tester.tap(find.text('Forgot password?'));
    await h.settle();
    expect(find.text('Reset password'), findsOneWidget);
    // Email carried over from the login form.
    expect(find.text('student.cse@example.edu'), findsOneWidget);

    g.offline = true;
    await tester.tap(find.widgetWithText(FilledButton, 'Send reset link'));
    await h.settle();
    expect(find.textContaining('No internet connection'), findsOneWidget);

    g.offline = false;
    await tester.tap(find.widgetWithText(FilledButton, 'Send reset link'));
    await h.settle();
    expect(g.resetEmails, ['student.cse@example.edu']);
    expect(find.textContaining('a reset link is on its way'), findsOneWidget);
  });

  testWidgets('reset link opens "Set a new password", then the shell', (
    tester,
  ) async {
    final g = FakeAuthGateway();
    final h = await startApp(tester, gateway: g);

    g.currentUserId = kLab.id;
    g.emit(AuthEvent.passwordRecovery);
    await h.settle();
    expect(h.location, Routes.resetPassword);

    await tester.enterText(find.byType(TextFormField).at(0), 'new-pass-123');
    await tester.enterText(find.byType(TextFormField).at(1), 'different');
    await tester.tap(find.widgetWithText(FilledButton, 'Save password'));
    await h.settle();
    expect(find.text('Passwords do not match'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).at(1), 'new-pass-123');
    await tester.tap(find.widgetWithText(FilledButton, 'Save password'));
    await h.settle();
    expect(g.newPassword, 'new-pass-123');
    expect(h.location, Routes.labDashboard);
  });
}
