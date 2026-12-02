import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/supabase/models/models.dart';
import '../../../core/formatting.dart';
import '../../shared/app_bar_title.dart';
import 'department_data.dart';

/// A semester's courses, each with this session's teacher.
class SemesterScreen extends ConsumerWidget {
  const SemesterScreen({
    super.key,
    required this.departmentId,
    required this.number,
    required this.basePath,
  });

  final String departmentId;
  final int number;

  /// Path of this screen.
  final String basePath;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = (deptId: departmentId, number: number);
    final page = ref.watch(semesterPageProvider(key));
    final dept = ref.watch(departmentByIdProvider(departmentId)).value;
    final session = ref.watch(currentSessionProvider).value;

    return Scaffold(
      appBar: AppBar(
        title: AppBarTitle('${ordinal(number)} semester', subtitle: dept?.name),
      ),
      body: switch (page) {
        AsyncValue(hasValue: true, value: final p?) when p.courses.isEmpty =>
          const EmptyState(
            icon: LucideIcons.bookOpen,
            title: 'No courses yet',
            message: 'The department has not added courses for this semester.',
          ),
        AsyncValue(hasValue: true, value: final p?) => RefreshIndicator(
          onRefresh: () => ref.refresh(semesterPageProvider(key).future),
          child: ListView(
            padding: const EdgeInsets.all(AppSpace.screen),
            children: [
              Text(
                [
                  p.semester.title,
                  pluralCount(p.courses.length, 'course'),
                  '${_credits(p.courses)} credits',
                ].join(' · '),
                style: AppType.bodySmall,
              ),
              SectionHeader(
                title: session == null
                    ? 'Courses'
                    : 'Courses · ${session.name}',
              ),
              AppTileGroup(
                children: [
                  for (final row in p.courses)
                    _CourseTile(
                      row,
                      onTap: () =>
                          context.go('$basePath/course/${row.course.id}'),
                    ),
                ],
              ),
            ],
          ),
        ),
        AsyncValue(hasValue: true) => const EmptyState(
          icon: LucideIcons.layers,
          title: 'Semester not found',
        ),
        AsyncError(:final error) => ErrorState(
          message: '$error',
          onRetry: () => ref.invalidate(semesterPageProvider(key)),
        ),
        _ => Padding(
          padding: const EdgeInsets.all(AppSpace.screen),
          child: SkeletonLoader.list(count: 6),
        ),
      },
    );
  }

  static String _credits(List<CourseRow> rows) {
    final total = rows.fold<double>(0, (n, r) => n + r.course.credit);
    return total == total.roundToDouble()
        ? total.toInt().toString()
        : total.toStringAsFixed(1);
  }
}

class _CourseTile extends StatelessWidget {
  const _CourseTile(this.row, {required this.onTap});

  final CourseRow row;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = row.course;
    return AppListTile(
      title: '${c.code} · ${c.title}',
      subtitle: [
        '${_credit(c.credit)} credits',
        row.teacher?.name ?? 'Teacher not assigned',
      ].join(' · '),
      onTap: onTap,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (c.type == CourseType.lab)
            const StatusBadge(label: 'Lab', showDot: false),
          const SizedBox(width: AppSpace.xxs),
          const Icon(
            LucideIcons.chevronRight,
            size: AppSizes.iconSmall,
            color: AppPalette.textSubtle,
          ),
        ],
      ),
    );
  }
}

String _credit(double c) =>
    c == c.roundToDouble() ? c.toInt().toString() : c.toStringAsFixed(1);
