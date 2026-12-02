import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/supabase/models/models.dart';
import '../../../core/formatting.dart';
import '../../../core/routine_logic.dart';
import '../../../providers.dart';
import '../../auth/auth_controller.dart';
import '../../lab_admin/lab_data.dart' show sessionAssignmentsProvider;
import 'department_data.dart';

/// Read-only routines of a department for one semester (published only:
/// the database never returns drafts to students).
///  - "Now / Next" for today (Asia/Dhaka time),
///  - the weekly class routine (Saturday first),
///  - upcoming mid-term and final exams with a countdown.
class StudentRoutineView extends ConsumerStatefulWidget {
  const StudentRoutineView({super.key, required this.departmentId});

  final String departmentId;

  @override
  ConsumerState<StudentRoutineView> createState() => _StudentRoutineViewState();
}

class _StudentRoutineViewState extends ConsumerState<StudentRoutineView> {
  int? _semester;

  @override
  Widget build(BuildContext context) {
    final dept = widget.departmentId;
    final me = ref.watch(currentProfileProvider);
    final mine = me?.departmentId == dept ? me?.currentSemester : null;
    final n = _semester ?? mine ?? 1;
    final now = ref.watch(clockProvider)();

    final routines = ref.watch(publishedRoutinesProvider(dept));
    final semesters = ref.watch(semestersProvider(dept)).value ?? const [];
    final courses =
        ref.watch(departmentCoursesProvider(dept)).value ?? const <Course>[];
    final teachers =
        ref.watch(departmentTeachersProvider(dept)).value ?? const <Teacher>[];
    final session = ref.watch(currentSessionProvider).value;
    final assignments = session == null
        ? const <CourseAssignment>[]
        : ref.watch(sessionAssignmentsProvider(session.id!)).value ?? const [];
    final semester = semesters.where((s) => s.number == n).firstOrNull;
    final mineRoutines = [
      for (final r in routines.value ?? const <Routine>[])
        if (r.semesterId == semester?.id) r,
    ];
    final classRoutine = mineRoutines
        .where((r) => r.type == RoutineType.classRoutine)
        .firstOrNull;
    final examRoutines = [
      for (final r in mineRoutines)
        if (r.type.isExam) r,
    ];

    final classes = classRoutine == null
        ? const <RoutineEntry>[]
        : ref.watch(routineEntriesProvider(classRoutine.id!)).value ?? const [];
    final exams =
        <(RoutineEntry, RoutineType)>[
          for (final r in examRoutines)
            for (final e
                in ref.watch(routineEntriesProvider(r.id!)).value ??
                    const <RoutineEntry>[])
              if (!e.examDate!.isBefore(dateOnly(now))) (e, r.type),
        ]..sort((a, b) {
          final d = a.$1.examDate!.compareTo(b.$1.examDate!);
          return d != 0 ? d : a.$1.startTime.compareTo(b.$1.startTime);
        });

    final courseOf = {for (final c in courses) c.id: c};
    final teacherOf = teacherNames(assignments, teachers);
    String name(RoutineEntry e) {
      final c = courseOf[e.courseId];
      return c == null ? 'Course' : '${c.code} · ${c.title}';
    }

    String details(RoutineEntry e) => [
      timeRange(e.startTime, e.endTime),
      ?e.room,
      ?teacherOf[e.courseId],
    ].join(' · ');

    return RefreshIndicator(
      onRefresh: () => ref.refresh(publishedRoutinesProvider(dept).future),
      child: ListView(
        padding: const EdgeInsets.only(bottom: AppSpace.xxl),
        children: [
          const SizedBox(height: AppSpace.sm),
          _SemesterRow(
            selected: n,
            mine: mine,
            onSelect: (v) => setState(() => _semester = v),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.screen),
            child: routines.isLoading && !routines.hasValue
                ? Padding(
                    padding: const EdgeInsets.only(top: AppSpace.md),
                    child: SkeletonLoader.list(count: 4),
                  )
                : routines.hasError && !routines.hasValue
                ? ErrorState(
                    message: '${routines.error}',
                    onRetry: () =>
                        ref.invalidate(publishedRoutinesProvider(dept)),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // --------------------------------------------- today
                      const SectionHeader(title: 'Today'),
                      if (classRoutine == null)
                        AppCard(
                          child: Text(
                            session == null
                                ? 'No academic session is running.'
                                : 'The class routine of the ${ordinal(n)} '
                                      'semester is not published yet.',
                            style: AppType.bodySmall,
                          ),
                        )
                      else
                        _TodayCard(
                          state: nowAndNext(classes, now),
                          name: name,
                          details: details,
                        ),

                      // -------------------------------------------- weekly
                      if (classRoutine != null) ...[
                        const SectionHeader(title: 'This week'),
                        for (final d in weekDays)
                          if (classes.any((e) => e.dayOfWeek == d))
                            _DayBlock(
                              day: d,
                              isToday: d == now.weekday,
                              entries:
                                  [
                                    for (final e in classes)
                                      if (e.dayOfWeek == d) e,
                                  ]..sort(
                                    (a, b) =>
                                        a.startTime.compareTo(b.startTime),
                                  ),
                              name: name,
                              details: details,
                            ),
                      ],

                      // --------------------------------------------- exams
                      SectionHeader(
                        title: 'Upcoming exams',
                        count: exams.isEmpty ? null : exams.length,
                      ),
                      if (exams.isEmpty)
                        const AppCard(
                          child: Text(
                            'No published exams ahead.',
                            style: AppType.bodySmall,
                          ),
                        )
                      else
                        AppTileGroup(
                          children: [
                            for (final (e, type) in exams)
                              AppListTile(
                                title: name(e),
                                subtitle: [
                                  type.label,
                                  shortDate(e.examDate!),
                                  timeRange(e.startTime, e.endTime),
                                  ?e.room,
                                ].join(' · '),
                                trailing: StatusBadge(
                                  label: daysUntil(e.examDate!, now),
                                  tone:
                                      dateOnly(e.examDate!)
                                              .difference(dateOnly(now))
                                              .inDays <=
                                          1
                                      ? StatusTone.warning
                                      : StatusTone.neutral,
                                ),
                              ),
                          ],
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _SemesterRow extends StatelessWidget {
  const _SemesterRow({
    required this.selected,
    required this.mine,
    required this.onSelect,
  });

  final int selected;
  final int? mine;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.screen),
      child: Wrap(
        spacing: AppSpace.xs,
        runSpacing: AppSpace.xxs,
        children: [
          for (var n = 1; n <= 8; n++)
            ChoiceChip(
              label: Text(n == mine ? '${ordinal(n)} (yours)' : ordinal(n)),
              tooltip: '${ordinal(n)} semester',
              selected: n == selected,
              onSelected: (_) => onSelect(n),
            ),
        ],
      ),
    );
  }
}

class _TodayCard extends StatelessWidget {
  const _TodayCard({
    required this.state,
    required this.name,
    required this.details,
  });

  final NowNext state;
  final String Function(RoutineEntry) name;
  final String Function(RoutineEntry) details;

  @override
  Widget build(BuildContext context) {
    final next = state.next;
    final when = switch (state.nextInDays) {
      0 => 'Later today',
      1 => 'Tomorrow',
      _ when next != null => weekdayName(next.dayOfWeek!),
      _ => '',
    };
    return AppTileGroup(
      children: [
        AppListTile(
          leading: const StatusBadge(label: 'Now', tone: StatusTone.info),
          title: state.now == null ? 'No class right now' : name(state.now!),
          subtitle: state.now == null ? null : details(state.now!),
        ),
        AppListTile(
          leading: const StatusBadge(label: 'Next', showDot: false),
          title: next == null ? 'No more classes this week' : name(next),
          subtitle: next == null ? null : '$when · ${details(next)}',
        ),
      ],
    );
  }
}

class _DayBlock extends StatelessWidget {
  const _DayBlock({
    required this.day,
    required this.isToday,
    required this.entries,
    required this.name,
    required this.details,
  });

  final int day;
  final bool isToday;
  final List<RoutineEntry> entries;
  final String Function(RoutineEntry) name;
  final String Function(RoutineEntry) details;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpace.xxs,
              AppSpace.xs,
              0,
              AppSpace.xxs,
            ),
            child: Row(
              children: [
                Text(weekdayName(day), style: AppType.label),
                if (isToday) ...[
                  const SizedBox(width: AppSpace.xs),
                  const StatusBadge(
                    label: 'Today',
                    tone: StatusTone.info,
                    showDot: false,
                  ),
                ],
              ],
            ),
          ),
          AppTileGroup(
            children: [
              for (final e in entries)
                AppListTile(
                  dense: true,
                  leading: const Icon(
                    LucideIcons.clock,
                    size: AppSizes.iconSmall,
                  ),
                  title: name(e),
                  subtitle: details(e),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
