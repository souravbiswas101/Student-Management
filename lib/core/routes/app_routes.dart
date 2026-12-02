import 'package:material_ui/material_ui.dart';

import '../../data/models/app_user.dart';
import '../../data/models/user_role.dart';
import '../../features/admin/admin_shell.dart';
import '../../features/auth/login_screen.dart';
import '../../features/auth/pending_approval_screen.dart';
import '../../features/super_admin/super_admin_shell.dart';
import '../../features/auth/register_screen.dart';
import '../../features/auth/role_select_screen.dart';
import '../../features/auth/setup_admin_screen.dart';
import '../../features/design_preview/design_preview_screen.dart';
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
  static const String pending = '/pending';

  /// The main admin's home: departments + accounts.
  static const String superHome = '/main-admin';

  /// Hidden: long-press the logo on the Login/Register screen.
  static const String designPreview = '/design-preview';

  /// The main admin starts on the department list; an account without a
  /// department starts on the university-wide search.
  static String homeFor(AppUser user) => switch (user.role) {
    _ when !user.isApproved => pending,
    _ when user.isSuper => superHome,
    _ when user.departmentId == null => explore,
    UserRole.admin => adminHome,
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
      // Old name of the main admin's home.
      departments => const SuperAdminShell(),
      explore => const ExploreScreen(),
      pending => const PendingApprovalScreen(),
      superHome => const SuperAdminShell(),
      designPreview => const DesignPreviewScreen(),
      _ => const RoleSelectScreen(),
    };
    return MaterialPageRoute(builder: (_) => page, settings: settings);
  }
}
