import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/supabase/models/models.dart';
import '../../core/formatting.dart';
import '../../core/routine_logic.dart';
import '../../providers.dart';
import '../student/department/department_data.dart';
import 'lab_data.dart';
import 'lab_widgets.dart';

void _snack(BuildContext context, String text) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(text)));

/// Lab admin: build class / mid-term / final routines per semester for the
/// current session; publish when ready.
class LabRoutinesScreen extends ConsumerStatefulWidget {
  const LabRoutinesScreen({super.key});

  @override
  ConsumerState<LabRoutinesScreen> createState() => _LabRoutinesScreenState();
}

class _LabRoutinesScreenState extends ConsumerState<LabRoutinesScreen> {
  RoutineType _type = RoutineType.classRoutine;
  int? _day; // class routine: selected ISO day

  Future<void> _run(Future<void> Function() action, String done) async {
    try {
      await action();
      if (mounted) _snack(context, done);
    } on AppException catch (e) {
      if (mounted) _snack(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dept = ref.watch(labDeptIdProvider);
    final n = ref.watch(labSemesterProvider);
    final now = ref.watch(clockProvider)();
    final session = ref.watch(currentSessionProvider);
    final semesters = dept == null
        ? const <Semester>[]
        : ref.watch(semestersProvider(dept)).value ?? const [];
    final semester = semesters.where((s) => s.number == n).firstOrNull;
    final key = semester == null
        ? null
        : (semesterId: semester.id!, type: _type);
    final routine = key == null ? null : ref.watch(labRoutineProvider(key));
    final r = routine?.value;
    final entries = r == null
        ? const <RoutineEntry>[]
        : ref.watch(routineEntriesProvider(r.id!)).value ?? const [];
    final courses = semester == null
        ? const <Course>[]
        : ref.watch(semesterCoursesProvider(semester.id!)).value ?? const [];
    final s = session.value;
    final teachers = dept == null
        ? const <Teacher>[]
        : ref.watch(departmentTeachersProvider(dept)).value ?? const [];
    final assignments = s == null
        ? const <CourseAssignment>[]
        : ref.watch(sessionAssignmentsProvider(s.id!)).value ?? const [];
    final teacherOf = teacherNames(assignments, teachers);
    final courseOf = {for (final c in courses) c.id: c};
    final isClass = _type == RoutineType.classRoutine;
    final day = _day ?? (weekDays.contains(now.weekday) ? now.weekday : 6);

    Future<void> addOrEdit([RoutineEntry? e]) async {
      final saved = await showEntryForm(
        context,
        ref,
        routine: r!,
        courses: courses,
        entries: entries,
        dhakaToday: dateOnly(now),
        existing: e,
      );
      if (saved != null && context.mounted) {
        if (isClass) setState(() => _day = saved.dayOfWeek);
        _snack(context, 'Saved');
      }
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Routines')),
      floatingActionButton: r == null
          ? null
          : FloatingActionButton.extended(
              onPressed: addOrEdit,
              icon: const Icon(LucideIcons.plus, size: AppSizes.icon),
              label: Text(isClass ? 'Add class' : 'Add exam'),
            ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 96),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpace.screen,
              AppSpace.sm,
              AppSpace.screen,
              AppSpace.xs,
            ),
            child: SegmentedButton<RoutineType>(
              segments: const [
                ButtonSegment(
                  value: RoutineType.classRoutine,
                  label: Text('Class'),
                ),
                ButtonSegment(
                  value: RoutineType.midTerm,
                  label: Text('Mid-term'),
                ),
                ButtonSegment(
                  value: RoutineType.finalExam,
                  label: Text('Final'),
                ),
              ],
              selected: {_type},
              showSelectedIcon: false,
              onSelectionChanged: (v) => setState(() => _type = v.first),
            ),
          ),
          SemesterChips(
            selected: n,
            onSelect: ref.read(labSemesterProvider.notifier).select,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.screen),
            child: switch ((s, routine)) {
              (null, _) when !session.isLoading => const EmptyState(
                icon: LucideIcons.calendarRange,
                title: 'No current session',
                message: 'The central admin sets the current session.',
              ),
              (_, AsyncValue(hasValue: true, value: null)) => EmptyState(
                icon: LucideIcons.calendarDays,
                title:
                    'No ${_type.label.toLowerCase()} for the '
                    '${ordinal(n)} semester',
                message: 'Create it, add entries, then publish it.',
                action: AppButton(
                  label: 'Create ${_type.label.toLowerCase()}',
                  icon: LucideIcons.plus,
                  onPressed: () => _run(
                    () => ref
                        .read(labActionsProvider)
                        .createRoutine(
                          semesterId: semester!.id!,
                          sessionId: s!.id!,
                          type: _type,
                        ),
                    'Draft created',
                  ),
                ),
              ),
              (_, AsyncValue(:final error?)) => ErrorState(
                message: '$error',
                onRetry: () => ref.invalidate(labRoutineProvider(key!)),
              ),
              (_, AsyncValue(hasValue: true, value: final r?)) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: AppSpace.sm),
                  _PublishBar(
                    routine: r,
                    session: s?.name ?? '',
                    count: entries.length,
                    onToggle: () async {
                      final what =
                          '${_type.label} of the ${ordinal(n)} semester';
                      final ok = await ConfirmDialog.show(
                        context,
                        title: r.isPublished ? 'Unpublish?' : 'Publish?',
                        message: r.isPublished
                            ? 'Students will no longer see the $what.'
                            : 'Students of the department will see the $what '
                                  '(${s?.name ?? ''}).',
                        confirmLabel: r.isPublished ? 'Unpublish' : 'Publish',
                        destructive: r.isPublished,
                      );
                      if (!ok) return;
                      await _run(
                        () => ref
                            .read(labActionsProvider)
                            .setPublished(r.id!, !r.isPublished),
                        r.isPublished ? 'Unpublished' : 'Published',
                      );
                    },
                  ),
                  if (isClass) ...[
                    const SizedBox(height: AppSpace.sm),
                    Wrap(
                      spacing: AppSpace.xs,
                      runSpacing: AppSpace.xs,
                      children: [
                        for (final d in weekDays)
                          ChoiceChip(
                            label: Text(
                              '${weekdayShort(d)} · '
                              '${entries.where((e) => e.dayOfWeek == d).length}',
                            ),
                            tooltip: weekdayName(d),
                            selected: d == day,
                            onSelected: (_) => setState(() => _day = d),
                          ),
                      ],
                    ),
                  ],
                  ..._entryList(
                    isClass
                        ? [
                            for (final e in entries)
                              if (e.dayOfWeek == day) e,
                          ]
                        : entries,
                    isClass: isClass,
                    day: day,
                    courseOf: courseOf,
                    teacherOf: teacherOf,
                    onEdit: addOrEdit,
                    onDelete: (e) async {
                      final ok = await ConfirmDialog.show(
                        context,
                        title: 'Remove this entry?',
                        message:
                            '${courseOf[e.courseId]?.code ?? 'Course'} on '
                            '${slotLabel(e)}',
                        confirmLabel: 'Remove',
                        destructive: true,
                      );
                      if (ok) {
                        await _run(
                          () => ref.read(labActionsProvider).deleteEntry(e.id!),
                          'Removed',
                        );
                      }
                    },
                  ),
                ],
              ),
              _ => Padding(
                padding: const EdgeInsets.only(top: AppSpace.md),
                child: SkeletonLoader.list(count: 3),
              ),
            },
          ),
        ],
      ),
    );
  }

  List<Widget> _entryList(
    List<RoutineEntry> list, {
    required bool isClass,
    required int day,
    required Map<String?, Course> courseOf,
    required Map<String, String> teacherOf,
    required ValueChanged<RoutineEntry> onEdit,
    required ValueChanged<RoutineEntry> onDelete,
  }) {
    final sorted = [...list]
      ..sort((a, b) {
        if (!isClass) {
          final d = a.examDate!.compareTo(b.examDate!);
          if (d != 0) return d;
        }
        return a.startTime.compareTo(b.startTime);
      });
    if (sorted.isEmpty) {
      return [
        const SizedBox(height: AppSpace.sm),
        AppCard(
          child: Text(
            isClass ? 'No classes on ${weekdayName(day)}.' : 'No exams yet.',
            style: AppType.bodySmall,
          ),
        ),
      ];
    }
    return [
      const SizedBox(height: AppSpace.sm),
      AppTileGroup(
        children: [
          for (final e in sorted)
            AppListTile(
              title:
                  '${courseOf[e.courseId]?.code ?? 'Course'} · '
                  '${courseOf[e.courseId]?.title ?? ''}',
              subtitle: [
                if (!isClass) shortDate(e.examDate!),
                timeRange(e.startTime, e.endTime),
                ?e.room,
                if (isClass) teacherOf[e.courseId] ?? 'Teacher not assigned',
              ].join(' · '),
              onTap: () => onEdit(e),
              trailing: IconButton(
                tooltip: 'Remove',
                icon: const Icon(LucideIcons.trash2, size: AppSizes.iconSmall),
                onPressed: () => onDelete(e),
              ),
            ),
        ],
      ),
    ];
  }
}

class _PublishBar extends StatelessWidget {
  const _PublishBar({
    required this.routine,
    required this.session,
    required this.count,
    required this.onToggle,
  });

  final Routine routine;
  final String session;
  final int count;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final published = routine.isPublished;
    return AppCard(
      padding: const EdgeInsets.all(AppSpace.sm),
      child: Row(
        children: [
          StatusBadge(
            label: published ? 'Published' : 'Draft',
            tone: published ? StatusTone.success : StatusTone.neutral,
          ),
          const SizedBox(width: AppSpace.xs),
          Expanded(
            child: Text(
              published
                  ? 'Students see it · $session'
                  : 'Only you see it · '
                        '${count == 1 ? '1 entry' : '$count entries'}',
              style: AppType.caption,
            ),
          ),
          AppButton.secondary(
            label: published ? 'Unpublish' : 'Publish',
            onPressed: count == 0 && !published ? null : onToggle,
          ),
        ],
      ),
    );
  }
}
