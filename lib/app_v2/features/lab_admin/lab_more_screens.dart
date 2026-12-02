import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/supabase/models/models.dart';
import '../../core/formatting.dart';
import '../student/department/department_data.dart';
import 'lab_data.dart';
import 'lab_widgets.dart';

void _snack(BuildContext context, String text) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(text)));

// --------------------------------------------------------------- teachers

class LabTeachersScreen extends ConsumerStatefulWidget {
  const LabTeachersScreen({super.key});

  @override
  ConsumerState<LabTeachersScreen> createState() => _LabTeachersScreenState();
}

class _LabTeachersScreenState extends ConsumerState<LabTeachersScreen> {
  String _query = '';

  Future<void> _delete(Teacher t) async {
    final ok = await ConfirmDialog.show(
      context,
      title: 'Delete ${t.name}?',
      message: 'Their course assignments and exam duties are removed too.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!ok || !mounted) return;
    try {
      await ref.read(labActionsProvider).deleteTeacher(t.id!);
      if (mounted) _snack(context, '${t.name} deleted');
    } on AppException catch (e) {
      if (mounted) _snack(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dept = ref.watch(labDeptIdProvider);
    if (dept == null) return const SizedBox.shrink();
    final teachers = ref.watch(departmentTeachersProvider(dept));
    final courses =
        ref.watch(departmentCoursesProvider(dept)).value ?? const <Course>[];
    final session = ref.watch(currentSessionProvider).value;
    final assignments = session == null
        ? const <CourseAssignment>[]
        : ref.watch(sessionAssignmentsProvider(session.id!)).value ?? const [];
    final codeOf = {for (final c in courses) c.id: c.code};
    List<String> coursesOf(Teacher t) => [
      for (final a in assignments)
        if (a.teacherId == t.id && codeOf[a.courseId] != null)
          codeOf[a.courseId]!,
    ]..sort();
    final q = _query.trim().toLowerCase();

    return Scaffold(
      appBar: AppBar(title: const Text('Teachers')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showTeacherForm(context, ref, departmentId: dept),
        icon: const Icon(LucideIcons.plus, size: AppSizes.icon),
        label: const Text('Add teacher'),
      ),
      body: switch (teachers) {
        AsyncValue(hasValue: true, value: final all?) when all.isEmpty =>
          const EmptyState(
            icon: LucideIcons.users,
            title: 'No teachers yet',
            message: 'Add the department\'s teachers, then assign courses.',
          ),
        AsyncValue(hasValue: true, value: final all?) => () {
          final list = [
            for (final t in all)
              if (q.isEmpty ||
                  t.name.toLowerCase().contains(q) ||
                  t.designation.toLowerCase().contains(q) ||
                  (t.email ?? '').toLowerCase().contains(q) ||
                  coursesOf(t).any((c) => c.toLowerCase().contains(q)))
                t,
          ];
          return ListView(
            padding: const EdgeInsets.fromLTRB(
              AppSpace.screen,
              AppSpace.sm,
              AppSpace.screen,
              96,
            ),
            children: [
              TextField(
                onChanged: (v) => setState(() => _query = v),
                style: AppType.body,
                decoration: const InputDecoration(
                  hintText: 'Search name, designation, email or course',
                  prefixIcon: Icon(
                    LucideIcons.search,
                    size: AppSizes.iconSmall,
                  ),
                ),
              ),
              SectionHeader(title: 'Teachers', count: list.length),
              if (list.isEmpty)
                const AppCard(
                  child: Text('No teacher matches.', style: AppType.bodySmall),
                )
              else
                AppTileGroup(
                  children: [
                    for (final t in list)
                      AppPersonTile(
                        name: t.name,
                        detail: [
                          t.designation,
                          if (coursesOf(t).isNotEmpty)
                            coursesOf(t).join(', ')
                          else
                            'No course this session',
                          ?t.email,
                        ].join(' · '),
                        onTap: () => showTeacherForm(
                          context,
                          ref,
                          departmentId: dept,
                          existing: t,
                        ),
                        trailing: IconButton(
                          tooltip: 'Delete ${t.name}',
                          icon: const Icon(
                            LucideIcons.trash2,
                            size: AppSizes.iconSmall,
                          ),
                          onPressed: () => _delete(t),
                        ),
                      ),
                  ],
                ),
            ],
          );
        }(),
        AsyncValue(:final error?) => ErrorState(
          message: '$error',
          onRetry: () => ref.invalidate(departmentTeachersProvider(dept)),
        ),
        _ => Padding(
          padding: const EdgeInsets.all(AppSpace.screen),
          child: SkeletonLoader.list(count: 5),
        ),
      },
    );
  }
}

// ------------------------------------------------------ course assignment

/// This session: every course by semester with its teacher, or an amber
/// "Unassigned". Tap to pick the teacher.
class LabCourseAssignmentScreen extends ConsumerWidget {
  const LabCourseAssignmentScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dept = ref.watch(labDeptIdProvider);
    final session = ref.watch(currentSessionProvider);
    if (dept == null) return const SizedBox.shrink();
    final s = session.value;
    final courses = ref.watch(departmentCoursesProvider(dept));
    final semesters = ref.watch(semestersProvider(dept)).value ?? const [];
    final teachers =
        ref.watch(departmentTeachersProvider(dept)).value ?? const <Teacher>[];
    final assignments = s == null
        ? const <CourseAssignment>[]
        : ref.watch(sessionAssignmentsProvider(s.id!)).value ?? const [];

    final teacherOf = {
      for (final a in assignments)
        a.courseId: teachers.where((t) => t.id == a.teacherId).firstOrNull,
    };
    final list = courses.value ?? const <Course>[];
    final unassigned = list.where((c) => teacherOf[c.id] == null).length;

    return Scaffold(
      appBar: AppBar(title: const Text('Course Assignment')),
      body: s == null && !session.isLoading
          ? const EmptyState(
              icon: LucideIcons.calendarRange,
              title: 'No current session',
              message: 'The central admin sets the current academic session.',
            )
          : courses.isLoading && list.isEmpty
          ? Padding(
              padding: const EdgeInsets.all(AppSpace.screen),
              child: SkeletonLoader.list(count: 6),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpace.screen,
                AppSpace.md,
                AppSpace.screen,
                AppSpace.xxl,
              ),
              children: [
                Text(s?.name ?? '', style: AppType.title),
                const SizedBox(height: AppSpace.xs),
                if (list.isEmpty)
                  const InlineAlert(
                    tone: InlineAlertTone.info,
                    message: 'Add courses first (Courses tab).',
                  )
                else
                  InlineAlert(
                    tone: unassigned == 0
                        ? InlineAlertTone.success
                        : InlineAlertTone.warning,
                    message: unassigned == 0
                        ? 'Every course has a teacher.'
                        : '${pluralCount(unassigned, 'course')} unassigned.',
                  ),
                for (final sem in semesters) ...[
                  if (list.any((c) => c.semesterId == sem.id)) ...[
                    SectionHeader(title: '${ordinal(sem.number)} semester'),
                    AppTileGroup(
                      children: [
                        for (final c in list.where(
                          (c) => c.semesterId == sem.id,
                        ))
                          AppListTile(
                            title: '${c.code} · ${c.title}',
                            subtitle: teacherOf[c.id]?.name,
                            onTap: () async {
                              final picked = await showTeacherPicker(
                                context,
                                courseLabel: c.code,
                                teachers: teachers,
                                currentTeacherId: teacherOf[c.id]?.id,
                              );
                              if (picked == null || !context.mounted) return;
                              try {
                                await ref
                                    .read(labActionsProvider)
                                    .assignTeacher(
                                      courseId: c.id!,
                                      sessionId: s!.id!,
                                      teacherId: picked.isEmpty ? null : picked,
                                    );
                              } on AppException catch (e) {
                                if (context.mounted) _snack(context, e.message);
                              }
                            },
                            trailing: teacherOf[c.id] == null
                                ? const StatusBadge(
                                    label: 'Unassigned',
                                    tone: StatusTone.warning,
                                  )
                                : const Icon(
                                    LucideIcons.chevronRight,
                                    size: AppSizes.iconSmall,
                                    color: AppPalette.textSubtle,
                                  ),
                          ),
                      ],
                    ),
                  ],
                ],
              ],
            ),
    );
  }
}

// ---------------------------------------------------------------- session

/// Academic sessions, read-only: only the central admin changes them.
class LabSessionScreen extends ConsumerWidget {
  const LabSessionScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sessions = ref.watch(allSessionsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Session')),
      body: switch (sessions) {
        AsyncValue(hasValue: true, value: final list?) => ListView(
          padding: const EdgeInsets.all(AppSpace.screen),
          children: [
            const InlineAlert(
              tone: InlineAlertTone.info,
              message:
                  'The central admin sets the current session for the whole '
                  'university. Routines and course assignments use it.',
            ),
            const SizedBox(height: AppSpace.md),
            if (list.isEmpty)
              const EmptyState(
                icon: LucideIcons.calendarRange,
                title: 'No sessions yet',
              )
            else
              AppTileGroup(
                children: [
                  for (final s in list)
                    AppListTile(
                      dense: true,
                      title: s.name,
                      trailing: s.isCurrent
                          ? const StatusBadge(
                              label: 'Current',
                              tone: StatusTone.success,
                            )
                          : null,
                    ),
                ],
              ),
          ],
        ),
        AsyncValue(:final error?) => ErrorState(
          message: '$error',
          onRetry: () => ref.invalidate(allSessionsProvider),
        ),
        _ => Padding(
          padding: const EdgeInsets.all(AppSpace.screen),
          child: SkeletonLoader.list(count: 3),
        ),
      },
    );
  }
}
