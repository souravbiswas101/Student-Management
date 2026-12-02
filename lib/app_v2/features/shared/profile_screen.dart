import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/supabase/models/models.dart';
import '../../providers.dart';
import '../auth/auth_controller.dart';

/// The signed-in user's department (null for the central admin).
final myDepartmentProvider = FutureProvider<Department?>((ref) async {
  final id = ref.watch(currentProfileProvider)?.departmentId;
  if (id == null) return null;
  return ref.watch(repositoriesProvider).departments.byId(id);
});

/// Same for every role: who is signed in, and sign out.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
    final ok = await ConfirmDialog.show(
      context,
      title: 'Sign out?',
      message: 'You will need your email and password to sign in again.',
      confirmLabel: 'Sign out',
    );
    if (ok) await ref.read(authControllerProvider.notifier).signOut();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(currentProfileProvider);
    if (profile == null) return const Scaffold();
    final department = ref.watch(myDepartmentProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpace.screen),
        children: [
          AppTileGroup(
            children: [
              AppPersonTile(name: profile.name, detail: profile.email),
            ],
          ),
          const SectionHeader(title: 'Details'),
          AppTileGroup(
            children: [
              AppKeyValueTile(label: 'Role', value: profile.role.label),
              if (profile.departmentId != null)
                AppKeyValueTile(
                  label: 'Department',
                  value: switch (department) {
                    AsyncData(:final value) => value?.name ?? '—',
                    AsyncError() => '—',
                    _ => '…',
                  },
                ),
              if (profile.studentId != null)
                AppKeyValueTile(label: 'Student ID', value: profile.studentId!),
              if (profile.currentSemester != null)
                AppKeyValueTile(
                  label: 'Semester',
                  value: '${profile.currentSemester}',
                ),
            ],
          ),
          const SizedBox(height: AppSpace.xl),
          AppButton.secondary(
            label: 'Sign out',
            icon: LucideIcons.logOut,
            expand: true,
            onPressed: () => _signOut(context, ref),
          ),
        ],
      ),
    );
  }
}
