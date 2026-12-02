import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../routes.dart';
import '../shared/role_shell.dart';

/// One department's administration.
class LabAdminShell extends StatelessWidget {
  const LabAdminShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  /// Same order as the branches in router.dart.
  static const items = [
    BottomNavItem('Dashboard', LucideIcons.layoutDashboard),
    BottomNavItem('Courses', LucideIcons.bookOpen),
    BottomNavItem('Routines', LucideIcons.calendarDays),
    BottomNavItem('Search', LucideIcons.search),
    BottomNavItem('More', LucideIcons.ellipsis),
  ];

  @override
  Widget build(BuildContext context) => RoleShell(shell: shell, items: items);
}

/// The "More" tab: less frequent screens. They open inside this tab, so
/// its back stack is kept when switching tabs.
class LabMoreScreen extends StatelessWidget {
  const LabMoreScreen({super.key});

  static const entries = [
    (
      'Notices',
      'Notices for your department',
      LucideIcons.megaphone,
      Routes.labNotices,
    ),
    (
      'Teachers',
      'Add and edit teachers of the department',
      LucideIcons.users,
      Routes.labTeachers,
    ),
    (
      'Course Assignment',
      'Who teaches which course this session',
      LucideIcons.userCheck,
      Routes.labCourseAssignment,
    ),
    (
      'Exam Duty',
      'Invigilation for mid-term and final exams',
      LucideIcons.clipboardCheck,
      Routes.labExamDuty,
    ),
    (
      'Session',
      'Academic sessions',
      LucideIcons.calendarRange,
      Routes.labSession,
    ),
    (
      'Profile',
      'Your account and sign out',
      LucideIcons.circleUser,
      Routes.labProfile,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('More')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpace.screen),
        children: [
          AppTileGroup(
            children: [
              for (final (title, subtitle, icon, path) in entries)
                AppNavTile(
                  title: title,
                  subtitle: subtitle,
                  icon: icon,
                  onTap: () => context.go(path),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
