import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../core/widgets/widgets.dart';
import 'features/auth/auth_controller.dart';
import 'features/auth/forgot_password_screen.dart';
import 'features/auth/login_screen.dart';
import 'features/auth/reset_password_screen.dart';
import 'features/auth/splash_screen.dart';
import 'features/central_admin/central_admin_shell.dart';
import 'features/central_admin/dashboard/central_dashboard_screen.dart';
import 'features/central_admin/departments/department_detail_screen.dart';
import 'features/central_admin/departments/departments_screen.dart';
import 'features/lab_admin/lab_admin_shell.dart';
import 'features/shared/profile_screen.dart';
import 'features/shared/role_shell.dart';
import 'features/shared/notice_detail_screen.dart';
import 'features/student/department/course_detail_screen.dart';
import 'features/student/department/department_screen.dart';
import 'features/student/department/routine_view_screen.dart';
import 'features/student/department/semester_screen.dart';
import 'features/student/department/syllabus_pdf_screen.dart';
import 'features/student/overview/student_overview_screen.dart';
import 'features/student/search/search_screen.dart';
import 'features/student/search/teacher_screen.dart';
import 'features/student/student_shell.dart';
import 'routes.dart';

/// Re-runs the route guard whenever the auth state changes.
class _AuthRefresh extends ChangeNotifier {
  _AuthRefresh(Ref ref) {
    ref.listen(authControllerProvider, (_, _) => notifyListeners());
  }
}

GoRoute _page(String path, Widget child, {List<RouteBase> routes = const []}) =>
    GoRoute(path: path, builder: (_, _) => child, routes: routes);

/// Sub-page of a tab: [path] is relative to its parent route.
GoRoute _sub(String path, Widget child) =>
    GoRoute(path: path, builder: (_, _) => child);

StatefulShellBranch _tab(
  String path,
  Widget child, {
  List<RouteBase> routes = const [],
}) => StatefulShellBranch(routes: [_page(path, child, routes: routes)]);

PlaceholderScreen _todo(String title, IconData icon, String message) =>
    PlaceholderScreen(title: title, icon: icon, message: message);

/// Department id and base path of a student Department page: the student's
/// own department, or the one in the path (opened from All departments).
class _DeptPage extends ConsumerWidget {
  const _DeptPage({
    required this.state,
    required this.own,
    required this.page,
    this.baseOf = Routes.studentOtherDepartment,
  });

  final GoRouterState state;
  final bool own;
  final Widget Function(String deptId, String base) page;

  /// Base path of a department opened by id.
  final String Function(String deptId) baseOf;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (own) {
      final id = ref.watch(currentProfileProvider)?.departmentId;
      if (id == null) return const SizedBox.shrink();
      return page(id, Routes.studentDepartment);
    }
    final id = state.pathParameters['deptId']!;
    return page(id, baseOf(id));
  }
}

/// Semester → course → PDF, plus routine and notice pages, under a
/// department page.
List<RouteBase> _departmentPages({
  required bool own,
  String Function(String deptId) baseOf = Routes.studentOtherDepartment,
}) => [
  GoRoute(
    path: 'semester/:n',
    builder: (_, state) => _DeptPage(
      state: state,
      own: own,
      baseOf: baseOf,
      page: (deptId, base) {
        final n = int.parse(state.pathParameters['n']!);
        return SemesterScreen(
          departmentId: deptId,
          number: n,
          basePath: '$base/semester/$n',
        );
      },
    ),
    routes: [
      GoRoute(
        path: 'course/:courseId',
        builder: (_, state) => _DeptPage(
          state: state,
          own: own,
          baseOf: baseOf,
          page: (deptId, base) {
            final n = int.parse(state.pathParameters['n']!);
            final id = state.pathParameters['courseId']!;
            return CourseDetailScreen(
              courseId: id,
              departmentId: deptId,
              semesterNumber: n,
              pdfLocation: '$base/semester/$n/course/$id/pdf',
            );
          },
        ),
        routes: [
          GoRoute(
            path: 'pdf',
            builder: (_, state) =>
                SyllabusPdfScreen(courseId: state.pathParameters['courseId']!),
          ),
        ],
      ),
    ],
  ),
  GoRoute(
    path: 'routine/:routineId',
    builder: (_, state) => _DeptPage(
      state: state,
      own: own,
      baseOf: baseOf,
      page: (deptId, _) => RoutineViewScreen(
        routineId: state.pathParameters['routineId']!,
        departmentId: deptId,
      ),
    ),
  ),
  GoRoute(
    path: 'notice/:noticeId',
    builder: (_, state) =>
        NoticeDetailScreen(noticeId: state.pathParameters['noticeId']!),
  ),
  _teacherRoute(),
];

/// Course page reachable from anywhere; dept/semester come as query
/// parameters (see Routes.courseIn).
GoRoute _courseRoute() => GoRoute(
  path: 'course/:courseId',
  builder: (_, state) {
    final q = state.uri.queryParameters;
    return CourseDetailScreen(
      courseId: state.pathParameters['courseId']!,
      departmentId: q['dept'],
      semesterNumber: int.tryParse(q['sem'] ?? ''),
      pdfLocation: Uri(
        path: '${state.uri.path}/pdf',
        queryParameters: q.isEmpty ? null : q,
      ).toString(),
    );
  },
  routes: [
    GoRoute(
      path: 'pdf',
      builder: (_, state) =>
          SyllabusPdfScreen(courseId: state.pathParameters['courseId']!),
    ),
  ],
);

GoRoute _teacherRoute() => GoRoute(
  path: 'teacher/:teacherId',
  builder: (_, state) => TeacherScreen(
    teacherId: state.pathParameters['teacherId']!,
    basePath: state.uri.path,
  ),
  routes: [_courseRoute()],
);

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = _AuthRefresh(ref);
  final router = GoRouter(
    initialLocation: Routes.splash,
    refreshListenable: refresh,
    redirect: (context, state) =>
        authRedirect(ref.read(authControllerProvider), state.matchedLocation),
    errorBuilder: (context, state) => Scaffold(
      body: EmptyState(
        icon: LucideIcons.fileQuestion,
        title: 'Page not found',
        action: AppButton.secondary(
          label: 'Go to home',
          onPressed: () => context.go(Routes.root),
        ),
      ),
    ),
    routes: [
      _page(Routes.root, const SplashScreen()),
      _page(Routes.splash, const SplashScreen()),
      _page(Routes.login, const LoginScreen()),
      GoRoute(
        path: Routes.forgotPassword,
        builder: (_, state) =>
            ForgotPasswordScreen(initialEmail: state.extra as String?),
      ),
      _page(Routes.resetPassword, const ResetPasswordScreen()),

      // ------------------------------------------------- central admin
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => CentralAdminShell(shell: shell),
        branches: [
          _tab(Routes.centralDashboard, const CentralDashboardScreen()),
          _tab(
            Routes.centralDepartments,
            const DepartmentsScreen(),
            routes: [
              GoRoute(
                path: ':id',
                builder: (_, state) => DepartmentDetailScreen(
                  departmentId: state.pathParameters['id']!,
                ),
              ),
            ],
          ),
          _tab(
            Routes.centralUsers,
            _todo(
              'Users',
              LucideIcons.users,
              'Accounts, roles and lab admins.',
            ),
          ),
          _tab(Routes.centralProfile, const ProfileScreen()),
        ],
      ),

      // ----------------------------------------------------- lab admin
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => LabAdminShell(shell: shell),
        branches: [
          _tab(
            Routes.labDashboard,
            _todo(
              'Dashboard',
              LucideIcons.layoutDashboard,
              'Your department at a glance.',
            ),
          ),
          _tab(
            Routes.labCourses,
            _todo(
              'Courses',
              LucideIcons.bookOpen,
              'Courses and syllabus by semester.',
            ),
          ),
          _tab(
            Routes.labRoutines,
            _todo(
              'Routines',
              LucideIcons.calendarDays,
              'Class, mid-term and final routines.',
            ),
          ),
          _tab(
            Routes.labNotices,
            _todo(
              'Notices',
              LucideIcons.megaphone,
              'Notices for your department.',
            ),
          ),
          _tab(
            Routes.labMore,
            const LabMoreScreen(),
            routes: [
              _sub(
                'teachers',
                _todo(
                  'Teachers',
                  LucideIcons.users,
                  'Teachers of your department.',
                ),
              ),
              _sub(
                'course-assignment',
                _todo(
                  'Course Assignment',
                  LucideIcons.userCheck,
                  'Who teaches which course this session.',
                ),
              ),
              _sub(
                'exam-duty',
                _todo(
                  'Exam Duty',
                  LucideIcons.clipboardCheck,
                  'Invigilation duties for exams.',
                ),
              ),
              _sub(
                'session',
                _todo(
                  'Session',
                  LucideIcons.calendarRange,
                  'Academic sessions.',
                ),
              ),
              _sub('profile', const ProfileScreen()),
            ],
          ),
        ],
      ),

      // ------------------------------------------------------- student
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => StudentShell(shell: shell),
        branches: [
          _tab(
            Routes.studentOverview,
            const StudentOverviewScreen(),
            routes: [
              GoRoute(
                path: 'notice/:noticeId',
                builder: (_, state) => NoticeDetailScreen(
                  noticeId: state.pathParameters['noticeId']!,
                ),
              ),
            ],
          ),
          _tab(
            Routes.studentSearch,
            const SearchScreen(),
            routes: [
              _courseRoute(),
              _teacherRoute(),
              GoRoute(
                path: 'department/:deptId',
                builder: (_, state) {
                  final id = state.pathParameters['deptId']!;
                  return DepartmentScreen(
                    departmentId: id,
                    basePath: Routes.studentSearchDepartment(id),
                  );
                },
                routes: _departmentPages(
                  own: false,
                  baseOf: Routes.studentSearchDepartment,
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.studentDepartment,
                builder: (_, state) => MyDepartmentScreen(
                  initialTab: state.uri.queryParameters['tab'],
                ),
                routes: [
                  ..._departmentPages(own: true),
                  GoRoute(
                    path: 'all',
                    builder: (_, _) => const AllDepartmentsScreen(),
                    routes: [
                      GoRoute(
                        path: ':deptId',
                        builder: (_, state) {
                          final id = state.pathParameters['deptId']!;
                          return DepartmentScreen(
                            departmentId: id,
                            basePath: Routes.studentOtherDepartment(id),
                          );
                        },
                        routes: _departmentPages(own: false),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          _tab(Routes.studentProfile, const ProfileScreen()),
        ],
      ),
    ],
  );
  ref.onDispose(() {
    router.dispose();
    refresh.dispose();
  });
  return router;
});
