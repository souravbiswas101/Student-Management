import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/supabase/models/models.dart';
import '../../../core/formatting.dart';
import '../../shared/app_bar_title.dart';
import 'department_data.dart';

/// A published routine, read-only: classes by day (Saturday first) or
/// exams by date.
class RoutineViewScreen extends ConsumerWidget {
  const RoutineViewScreen({
    super.key,
    required this.routineId,
    required this.departmentId,
  });

  final String routineId;
  final String departmentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final routine = ref.watch(routineProvider(routineId)).value;
    final entries = ref.watch(routineEntriesProvider(routineId));
    final courses =
        ref.watch(departmentCoursesProvider(departmentId)).value ?? const [];
    final semesters =
        ref.watch(semestersProvider(departmentId)).value ?? const [];
    final dept = ref.watch(departmentByIdProvider(departmentId)).value;

    final semester = semesters.where((s) => s.id == routine?.semesterId);
    final subtitle = [
      ?dept?.code,
      if (semester.isNotEmpty) '${ordinal(semester.first.number)} semester',
    ].join(' · ');
    final courseById = {for (final c in courses) c.id: c};

    return Scaffold(
      appBar: AppBar(
        title: AppBarTitle(
          routine?.type.label ?? 'Routine',
          subtitle: subtitle.isEmpty ? null : subtitle,
        ),
      ),
      body: switch (entries) {
        AsyncValue(hasValue: true, value: final list?) when list.isEmpty =>
          const EmptyState(
            icon: LucideIcons.calendarDays,
            title: 'Nothing on this routine yet',
          ),
        AsyncValue(hasValue: true, value: final list?) => ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpace.screen,
            0,
            AppSpace.screen,
            AppSpace.xxl,
          ),
          children: [
            for (final group in _groups(list)) ...[
              SectionHeader(title: group.title),
              AppTileGroup(
                children: [
                  for (final e in group.entries)
                    AppListTile(
                      title: _courseName(courseById[e.courseId]),
                      subtitle: [
                        timeRange(e.startTime, e.endTime),
                        ?e.room,
                      ].join(' · '),
                    ),
                ],
              ),
            ],
          ],
        ),
        AsyncError(:final error) => ErrorState(
          message: '$error',
          onRetry: () => ref.invalidate(routineEntriesProvider(routineId)),
        ),
        _ => Padding(
          padding: const EdgeInsets.all(AppSpace.screen),
          child: SkeletonLoader.list(count: 6),
        ),
      },
    );
  }

  static String _courseName(Course? c) =>
      c == null ? 'Course' : '${c.code} · ${c.title}';

  static List<({String title, List<RoutineEntry> entries})> _groups(
    List<RoutineEntry> list,
  ) {
    final byKey = <String, List<RoutineEntry>>{};
    final sortKey = <String, num>{};
    for (final e in list) {
      final String key;
      if (e.dayOfWeek != null) {
        key = weekdayName(e.dayOfWeek!);
        sortKey[key] = weekOrder(e.dayOfWeek!);
      } else {
        key = shortDate(e.examDate!);
        sortKey[key] = e.examDate!.millisecondsSinceEpoch;
      }
      byKey.putIfAbsent(key, () => []).add(e);
    }
    final keys = byKey.keys.toList()
      ..sort((a, b) => sortKey[a]!.compareTo(sortKey[b]!));
    return [
      for (final k in keys)
        (
          title: k,
          entries: byKey[k]!
            ..sort((a, b) => a.startTime.compareTo(b.startTime)),
        ),
    ];
  }
}
