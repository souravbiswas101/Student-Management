/// Shared test setup for the Supabase app: fake auth backend + app start.
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:student_management_app/app_v2/app.dart';
import 'package:student_management_app/app_v2/features/auth/auth_controller.dart';
import 'package:student_management_app/app_v2/features/auth/auth_gateway.dart';
import 'package:student_management_app/app_v2/features/auth/profile_cache.dart';
import 'package:student_management_app/app_v2/features/shared/profile_screen.dart';
import 'package:student_management_app/app_v2/core/json_cache.dart';
import 'package:student_management_app/app_v2/providers.dart';
import 'package:student_management_app/app_v2/router.dart';
import 'package:student_management_app/data/supabase/models/models.dart';

import 'fake_supabase.dart';

const kCse = 'd0000000-0000-4000-8000-000000000001';

const kAdmin = Profile(
  id: 'u-admin',
  name: 'Central Admin',
  email: 'admin@example.edu',
  role: ProfileRole.centralAdmin,
);
const kLab = Profile(
  id: 'u-lab',
  name: 'CSE Lab Admin',
  email: 'labadmin.cse@example.edu',
  role: ProfileRole.labAdmin,
  departmentId: kCse,
);
const kStudent = Profile(
  id: 'u-student',
  name: 'Arif Hossain',
  email: 'student.cse@example.edu',
  role: ProfileRole.student,
  departmentId: kCse,
  studentId: 'CSE-2023-0142',
  currentSemester: 5,
);

class FakeAuthGateway implements AuthGateway {
  FakeAuthGateway({this.currentUserId});

  final profiles = <String, Profile>{
    for (final p in [kAdmin, kLab, kStudent]) p.id: p,
  };
  final _events = StreamController<AuthEvent>.broadcast();
  bool offline = false;
  int signOutCalls = 0;
  final resetEmails = <String>[];
  String? newPassword;

  @override
  String? currentUserId;

  @override
  Stream<AuthEvent> get events => _events.stream;

  void emit(AuthEvent e) => _events.add(e);

  @override
  Future<String> signIn({
    required String email,
    required String password,
  }) async {
    if (offline) throw const AuthFailure.network();
    final p = profiles.values.where((p) => p.email == email.trim());
    if (p.isEmpty || password != 'Dev-Pass-2026') {
      throw const AuthFailure.wrongCredentials();
    }
    currentUserId = p.first.id;
    return p.first.id;
  }

  @override
  Future<void> signOut() async {
    signOutCalls++;
    currentUserId = null;
  }

  @override
  Future<Profile?> fetchProfile(String userId) async {
    if (offline) throw const AuthFailure.network();
    return profiles[userId];
  }

  @override
  Future<void> sendPasswordReset(String email) async {
    if (offline) throw const AuthFailure.network();
    resetEmails.add(email);
  }

  @override
  Future<void> updatePassword(String password) async => newPassword = password;
}

class AppHarness {
  AppHarness(this.tester, this.gateway, this.cache);

  final WidgetTester tester;
  final FakeAuthGateway gateway;
  final MemoryProfileCache cache;

  ProviderContainer get container => ProviderScope.containerOf(
    tester.element(find.byType(StudentManagementApp)),
  );
  GoRouter get router => container.read(routerProvider);
  String get location =>
      router.routerDelegate.currentConfiguration.uri.toString();

  Future<void> settle() async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle();
  }

  Future<void> signIn(String email, [String password = 'Dev-Pass-2026']) async {
    await tester.enterText(find.byType(TextFormField).at(0), email);
    await tester.enterText(find.byType(TextFormField).at(1), password);
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await settle();
  }
}

Future<AppHarness> startApp(
  WidgetTester tester, {
  FakeAuthGateway? gateway,
  MemoryProfileCache? cache,
  FakeSupabase? db,
  MemoryJsonCache? jsonCache,
  DateTime Function()? clock,
}) async {
  final data = db ?? FakeSupabase();
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);

  final g = gateway ?? FakeAuthGateway();
  final c = cache ?? MemoryProfileCache();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authGatewayProvider.overrideWithValue(g),
        repositoriesProvider.overrideWithValue(data.repos()),
        jsonCacheProvider.overrideWithValue(jsonCache ?? MemoryJsonCache()),
        if (clock != null) clockProvider.overrideWithValue(clock),
        profileCacheProvider.overrideWithValue(c),
        splashDurationProvider.overrideWithValue(
          const Duration(milliseconds: 10),
        ),
        myDepartmentProvider.overrideWith(
          (ref) async => const Department(
            id: kCse,
            name: 'Computer Science and Engineering',
            code: 'CSE',
          ),
        ),
      ],
      child: const StudentManagementApp(),
    ),
  );
  final h = AppHarness(tester, g, c);
  await h.settle();
  return h;
}
