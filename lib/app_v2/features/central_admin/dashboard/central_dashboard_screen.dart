import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../routes.dart';
import '../../shared/stat_tile.dart';
import '../departments/department_providers.dart';
import '../departments/department_tile.dart';

class CentralDashboardScreen extends ConsumerWidget {
  const CentralDashboardScreen({super.key});

  Future<void> _reload(WidgetRef ref) => Future.wait([
    ref.refresh(universityStatsProvider.future),
    ref.refresh(departmentOverviewProvider.future),
  ]);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(universityStatsProvider);
    final departments = ref.watch(departmentOverviewProvider);

    if (stats.hasError && !stats.hasValue) {
      return Scaffold(
        appBar: AppBar(title: const Text('Dashboard')),
        body: ErrorState(
          title: 'Couldn\'t load the dashboard',
          message: '${stats.error}',
          onRetry: () => _reload(ref),
        ),
      );
    }

    final s = stats.value;
    final missing = [
      for (final d in departments.value ?? const [])
        if (!d.hasLabAdmin) d,
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('Dashboard')),
      body: RefreshIndicator(
        onRefresh: () => _reload(ref),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpace.screen,
            AppSpace.md,
            AppSpace.screen,
            AppSpace.xxl,
          ),
          children: [
            Row(
              children: [
                Expanded(
                  child: StatTile(
                    label: 'Departments',
                    value: s?.departments,
                    onTap: () => context.go(Routes.centralDepartments),
                  ),
                ),
                const SizedBox(width: AppSpace.xs),
                Expanded(
                  child: StatTile(label: 'Students', value: s?.students),
                ),
                const SizedBox(width: AppSpace.xs),
                Expanded(
                  child: StatTile(label: 'Lab admins', value: s?.labAdmins),
                ),
              ],
            ),
            SectionHeader(
              title: 'Missing a lab admin',
              count: departments.hasValue ? missing.length : null,
            ),
            switch (departments) {
              AsyncValue(hasValue: true) when missing.isEmpty =>
                const InlineAlert(
                  tone: InlineAlertTone.success,
                  message: 'Every department has a lab admin.',
                ),
              AsyncValue(hasValue: true) => AppTileGroup(
                children: [
                  for (final d in missing)
                    DepartmentTile(
                      summary: d,
                      onTap: () =>
                          context.go(Routes.centralDepartmentDetail(d.id)),
                    ),
                ],
              ),
              AsyncError(:final error) => InlineAlert(message: '$error'),
              _ => SkeletonLoader.list(count: 2),
            },
          ],
        ),
      ),
    );
  }
}
