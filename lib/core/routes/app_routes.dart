import 'package:material_ui/material_ui.dart';

import '../../data/models/app_user.dart';
import '../../data/models/user_role.dart';
import '../../features/admin/departments/departments_screen.dart';
import '../../features/admin/admin_shell.dart';
import '../../features/auth/login_screen.dart';
import '../../features/auth/register_screen.dart';
import '../../features/auth/role_select_screen.dart';
import '../../features/auth/setup_admin_screen.dart';
import '../../features/explore/explore_screen.dart';
import '../../features/splash/splash_screen.dart';
import '../../features/student/student_shell.dart';
import '../../features/teacher/teacher_shell.dart';

/// All named routes live here, so navigation is easy to find and change.
class AppRoutes {
  AppRoutes._();

  static const String splash = '/';
  static const String setup = '/setup';
  static const String roleSelect = '/role-select';
  static const String login = '/login';
  static const String register = '/register';
  static const String adminHome = '/admin';
  static const String teacherHome = '/teacher';
  static const String studentHome = '/student';
  static const String departments = '/departments';
  static const String explore = '/explore';

  /// The main admin starts on the department list; an account without a
  /// department starts on the university-wide search.
  static String homeFor(AppUser user) => switch (user.role) {
    _ when !user.isSuper && user.departmentId == null => explore,
    UserRole.admin => user.isSuper ? departments : adminHome,
    UserRole.teacher => teacherHome,
    UserRole.student => studentHome,
  };

  static Route<dynamic> onGenerateRoute(RouteSettings settings) {
    final Widget page = switch (settings.name) {
      splash => const SplashScreen(),
      setup => const SetupAdminScreen(),
      roleSelect => const RoleSelectScreen(),
      login => LoginScreen(role: settings.arguments as UserRole?),
      register => const RegisterScreen(),
      adminHome => const AdminShell(),
      teacherHome => const TeacherShell(),
      studentHome => const StudentShell(),
      departments => const DepartmentsScreen(),
      explore => const ExploreScreen(),
      _ => const RoleSelectScreen(),
    };
    return MaterialPageRoute(builder: (_) => page, settings: settings);
  }
}
