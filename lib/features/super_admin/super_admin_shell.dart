import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_v2/features/shared/app_bottom_nav.dart';
import '../../data/models/user_role.dart';
import '../auth/auth_guard.dart';
import 'accounts_tab.dart';
import 'super_departments_tab.dart';

/// The university's main admin. Two jobs only: departments (create, edit,
/// assign the lab admin) and accounts (accept new ones). It never opens a
/// department's courses, routine or teachers.
class SuperAdminShell extends StatefulWidget {
  const SuperAdminShell({super.key});

  @override
  State<SuperAdminShell> createState() => _SuperAdminShellState();
}

class _SuperAdminShellState extends State<SuperAdminShell> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    return AuthGuard(
      role: UserRole.admin,
      superOnly: true,
      builder: (context, user) => Scaffold(
        body: IndexedStack(
          index: _tab,
          children: const [SuperDepartmentsTab(), AccountsTab()],
        ),
        bottomNavigationBar: AppBottomNav(
          currentIndex: _tab,
          onSelect: (i) => setState(() => _tab = i),
          items: const [
            BottomNavItem('Departments', LucideIcons.building2),
            BottomNavItem('Accounts', LucideIcons.users),
          ],
        ),
      ),
    );
  }
}
