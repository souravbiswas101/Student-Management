import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/constants/app_constants.dart';
import '../../core/routes/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_logo.dart';
import '../../data/models/department.dart';
import '../../providers/auth_provider.dart';
import 'department_picker.dart';

/// Entry screen: choose the department (searchable, remembered on this
/// phone), then Login or Register. The account's role (admin / teacher /
/// student) comes from the server after login and opens its own pages.
class RoleSelectScreen extends StatelessWidget {
  const RoleSelectScreen({super.key});

  Future<Department?> _chooseDepartment(BuildContext context) async {
    final auth = context.read<AuthProvider>();
    final d = await pickDepartment(
      context,
      auth.departments,
      selected: auth.selectedDepartment,
    );
    if (d != null) await auth.selectDepartment(d);
    return d;
  }

  Future<void> _open(BuildContext context, String route) async {
    final auth = context.read<AuthProvider>();
    if (auth.selectedDepartment == null && auth.departments.isNotEmpty) {
      final d = await _chooseDepartment(context);
      if (d == null || !context.mounted) return;
    }
    if (!context.mounted) return;
    Navigator.of(context).pushNamed(route);
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final dept = auth.selectedDepartment;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 40, 24, 24),
          children: [
            const Center(child: AppLogo(size: 88)),
            const SizedBox(height: 20),
            const Text(
              'Welcome to ${AppConstants.appName}',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 24),
            if (auth.departments.isNotEmpty) ...[
              _DepartmentCard(
                department: dept,
                count: auth.departments.length,
                onTap: () => _chooseDepartment(context),
              ),
              const SizedBox(height: 22),
            ],
            if (auth.serverError != null) ...[
              Card(
                color: Theme.of(context).colorScheme.errorContainer,
                child: ListTile(
                  leading: const Icon(Icons.cloud_off_rounded),
                  title: Text(auth.serverError!),
                  trailing: TextButton(
                    onPressed: auth.refreshStatus,
                    child: const Text('Retry'),
                  ),
                ),
              ),
              const SizedBox(height: 14),
            ],
            FilledButton.icon(
              key: const Key('open-login'),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(54),
              ),
              onPressed: () => _open(context, AppRoutes.login),
              icon: const Icon(Icons.login_rounded),
              label: const Text('Login', style: TextStyle(fontSize: 16)),
            ),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              key: const Key('open-register'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(54),
              ),
              onPressed: () => _open(context, AppRoutes.register),
              icon: const Icon(Icons.person_add_alt_1_rounded),
              label: const Text('Register', style: TextStyle(fontSize: 16)),
            ),
            const SizedBox(height: 10),
            const Text(
              'Register is for students. Teachers and admins get their '
              'login from the admin.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 14),
            if (auth.needsSetup)
              TextButton.icon(
                onPressed: () =>
                    Navigator.of(context).pushNamed(AppRoutes.setup),
                icon: const Icon(Icons.add_business_outlined),
                label: const Text('First time? Set up the main admin'),
              ),
          ],
        ),
      ),
    );
  }
}

class _DepartmentCard extends StatelessWidget {
  const _DepartmentCard({
    required this.department,
    required this.count,
    required this.onTap,
  });

  final Department? department;
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final d = department;
    return Card(
      clipBehavior: Clip.antiAlias,
      color: AppColors.primary.withValues(alpha: 0.06),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        onTap: onTap,
        leading: d == null
            ? const Icon(
                Icons.apartment_rounded,
                size: 34,
                color: AppColors.primary,
              )
            : DepartmentBadge(code: d.code),
        title: Text(
          d?.name ?? 'Choose your department',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: Text(
          d == null
              ? '$count department${count == 1 ? '' : 's'} available'
              : (d.faculty.isEmpty ? 'Tap to change' : d.faculty),
        ),
        trailing: TextButton(
          onPressed: onTap,
          child: Text(d == null ? 'Choose' : 'Change'),
        ),
      ),
    );
  }
}
