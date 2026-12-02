import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../routes.dart';
import 'department_form.dart';
import 'department_providers.dart';
import 'department_tile.dart';

class DepartmentsScreen extends ConsumerWidget {
  const DepartmentsScreen({super.key});

  Future<void> _add(BuildContext context, WidgetRef ref) async {
    final saved = await showDepartmentForm(context, ref);
    if (saved != null && context.mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('${saved.code} added with semesters 1–8')),
        );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final departments = ref.watch(departmentOverviewProvider);
    final hasList = departments.value?.isNotEmpty ?? false;

    return Scaffold(
      appBar: AppBar(title: const Text('Departments')),
      floatingActionButton: hasList
          ? FloatingActionButton.extended(
              onPressed: () => _add(context, ref),
              icon: const Icon(LucideIcons.plus, size: AppSizes.icon),
              label: const Text('Add'),
              tooltip: 'Add department',
            )
          : null,
      body: switch (departments) {
        AsyncValue(hasValue: true, value: final list?) when list.isEmpty =>
          EmptyState(
            icon: LucideIcons.building2,
            title: 'No departments yet',
            message: 'Add the first department to get started.',
            action: AppButton(
              label: 'Add department',
              icon: LucideIcons.plus,
              onPressed: () => _add(context, ref),
            ),
          ),
        AsyncValue(hasValue: true, value: final list?) => RefreshIndicator(
          onRefresh: () => ref.refresh(departmentOverviewProvider.future),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              AppSpace.screen,
              AppSpace.xs,
              AppSpace.screen,
              96, // room for the Add button
            ),
            children: [
              SectionHeader(title: 'All departments', count: list.length),
              AppTileGroup(
                children: [
                  for (final d in list)
                    DepartmentTile(
                      summary: d,
                      onTap: () =>
                          context.go(Routes.centralDepartmentDetail(d.id)),
                    ),
                ],
              ),
            ],
          ),
        ),
        AsyncError(:final error) => ErrorState(
          title: 'Couldn\'t load departments',
          message: '$error',
          onRetry: () => ref.invalidate(departmentOverviewProvider),
        ),
        _ => Padding(
          padding: const EdgeInsets.all(AppSpace.screen),
          child: SkeletonLoader.list(count: 5),
        ),
      },
    );
  }
}
