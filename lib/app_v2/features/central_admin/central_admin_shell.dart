import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../shared/role_shell.dart';

/// University-wide administration.
class CentralAdminShell extends StatelessWidget {
  const CentralAdminShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  /// Same order as the branches in router.dart.
  static const items = [
    BottomNavItem('Dashboard', LucideIcons.layoutDashboard),
    BottomNavItem('Departments', LucideIcons.building2),
    BottomNavItem('Users', LucideIcons.users),
    BottomNavItem('Search', LucideIcons.search),
    BottomNavItem('Profile', LucideIcons.circleUser),
  ];

  @override
  Widget build(BuildContext context) => RoleShell(shell: shell, items: items);
}
