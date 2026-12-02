import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../shared/role_shell.dart';

/// Read-only app for students.
class StudentShell extends StatelessWidget {
  const StudentShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  /// Same order as the branches in router.dart.
  static const items = [
    BottomNavItem('Overview', LucideIcons.house),
    BottomNavItem('Search', LucideIcons.search),
    BottomNavItem('Department', LucideIcons.building2),
    BottomNavItem('Profile', LucideIcons.circleUser),
  ];

  @override
  Widget build(BuildContext context) => RoleShell(shell: shell, items: items);
}
