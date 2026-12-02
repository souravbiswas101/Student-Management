import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/errors/app_exception.dart';
import '../../../../core/theme/theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/supabase/models/models.dart';
import '../../../routes.dart';
import 'department_form.dart';
import 'department_providers.dart';

class DepartmentDetailScreen extends ConsumerWidget {
  const DepartmentDetailScreen({super.key, required this.departmentId});

  final String departmentId;

  void _snack(BuildContext context, String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    DepartmentSummary d,
  ) async {
    final ok = await ConfirmDialog.show(
      context,
      title: 'Delete ${d.code}?',
      message:
          '${d.name} and its empty semesters will be removed. '
          'This can\'t be undone.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!ok || !context.mounted) return;
    try {
      await ref.read(departmentActionsProvider).delete(d.id);
      if (!context.mounted) return;
      _snack(context, '${d.code} deleted');
      context.go(Routes.centralDepartments);
    } on AppException catch (e) {
      if (context.mounted) {
        await ConfirmDialog.show(
          context,
          title: 'Can\'t delete ${d.code}',
          message: e.message,
          confirmLabel: 'OK',
          cancelLabel: 'Close',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summary = ref.watch(departmentSummaryProvider(departmentId));
    final d = summary.value;

    return Scaffold(
      appBar: AppBar(
        title: Text(d?.code ?? 'Department'),
        actions: [
          if (d != null)
            IconButton(
              tooltip: 'Edit department',
              icon: const Icon(LucideIcons.pencil),
              onPressed: () async {
                final saved = await showDepartmentForm(
                  context,
                  ref,
                  existing: d,
                );
                if (saved != null && context.mounted) {
                  _snack(context, 'Changes saved');
                }
              },
            ),
        ],
      ),
      body: switch (summary) {
        AsyncValue(hasValue: true, value: final d?) => RefreshIndicator(
          onRefresh: () =>
              ref.refresh(departmentSummaryProvider(departmentId).future),
          child: _Details(d, onDelete: () => _delete(context, ref, d)),
        ),
        AsyncValue(hasValue: true) => EmptyState(
          icon: LucideIcons.building2,
          title: 'Department not found',
          message: 'It may have been deleted.',
          action: AppButton.secondary(
            label: 'Back to departments',
            onPressed: () => context.go(Routes.centralDepartments),
          ),
        ),
        AsyncError(:final error) => ErrorState(
          title: 'Couldn\'t load this department',
          message: '$error',
          onRetry: () =>
              ref.invalidate(departmentSummaryProvider(departmentId)),
        ),
        _ => Padding(
          padding: const EdgeInsets.all(AppSpace.screen),
          child: SkeletonLoader.card(),
        ),
      },
    );
  }
}

class _Details extends StatelessWidget {
  const _Details(this.d, {required this.onDelete});

  final DepartmentSummary d;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final blocked = d.deleteBlockedReason;
    final description = d.department.description;

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.screen,
        AppSpace.lg,
        AppSpace.screen,
        AppSpace.xxl,
      ),
      children: [
        Text(d.name, style: AppType.display),
        if (description != null) ...[
          const SizedBox(height: AppSpace.xs),
          Text(description, style: AppType.bodySmall),
        ],

        const SectionHeader(title: 'Lab admin'),
        if (d.hasLabAdmin)
          AppTileGroup(
            children: [
              for (final a in d.labAdmins)
                AppPersonTile(name: a.name, detail: a.email),
            ],
          )
        else
          const InlineAlert(
            tone: InlineAlertTone.warning,
            message:
                'No lab admin yet. Until one is assigned (Users tab), only '
                'you can manage this department.',
          ),

        const SectionHeader(title: 'At a glance'),
        AppTileGroup(
          children: [
            AppKeyValueTile(label: 'Students', value: '${d.studentCount}'),
            AppKeyValueTile(label: 'Teachers', value: '${d.teacherCount}'),
            AppKeyValueTile(label: 'Courses', value: '${d.courseCount}'),
            AppKeyValueTile(label: 'Routines', value: '${d.routineCount}'),
            AppKeyValueTile(label: 'Notices', value: '${d.noticeCount}'),
          ],
        ),

        const SectionHeader(title: 'Delete'),
        if (blocked != null) ...[
          InlineAlert(tone: InlineAlertTone.info, message: blocked),
          const SizedBox(height: AppSpace.sm),
        ],
        AppButton.danger(
          label: 'Delete department',
          icon: LucideIcons.trash2,
          expand: true,
          onPressed: blocked == null ? onDelete : null,
        ),
      ],
    );
  }
}
