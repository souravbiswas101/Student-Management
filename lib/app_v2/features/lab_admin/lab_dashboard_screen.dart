import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/supabase/models/models.dart';
import '../../core/formatting.dart';
import '../../providers.dart';
import '../../routes.dart';
import '../shared/stat_tile.dart';
import '../student/department/department_data.dart';
import 'lab_data.dart';

class LabDashboard {
  const LabDashboard({
    required this.courses,
    required this.teachers,
    required this.published,
    required this.today,
    required this.exams,
    required this.unassigned,
    required this.semestersWithoutRoutine,
    this.session,
  });

  final int courses;
  final int teachers;
  final int published;

  /// Today's classes in every semester (published or draft), by time.
  final List<({RoutineEntry entry, Course course, int semester, bool draft})>
  today;

  /// Next exams (published or draft), soonest first.
  final List<({RoutineEntry entry, Course course, RoutineType type})> exams;

  /// Courses with no teacher this session.
  final int unassigned;

  /// Semesters that have courses but no class routine this session.
  final List<int> semestersWithoutRoutine;
  final String? session;
}

/// Everything on the lab admin's dashboard, for their own department.
final labDashboardProvider = FutureProvider<LabDashboard>((ref) async {
  final dept = ref.watch(labDeptIdProvider);
  if (dept == null) throw StateError('No department');
  final repos = ref.watch(repositoriesProvider);
  final now = ref.watch(clockProvider)();
  final today = dateOnly(now);

  final session = await ref.watch(currentSessionProvider.future);
  final (courses, teachers, semesters) = await (
    ref.watch(departmentCoursesProvider(dept).future),
    ref.watch(departmentTeachersProvider(dept).future),
    ref.watch(semestersProvider(dept).future),
  ).wait;
  final routines = session == null
      ? const <Routine>[]
      : await repos.routines.forDepartment(dept, sessionId: session.id);
  final assignments = session == null
      ? const <CourseAssignment>[]
      : await ref.watch(sessionAssignmentsProvider(session.id!).future);
  final entries = {
    for (final r in routines)
      r.id!: await repos.routineEntries.forRoutine(r.id!),
  };

  final courseOf = {for (final c in courses) c.id: c};
  final semesterOf = {for (final s in semesters) s.id: s.number};

  final todays = [
    for (final r in routines)
      if (r.type == RoutineType.classRoutine)
        for (final e in entries[r.id]!)
          if (e.dayOfWeek == now.weekday && courseOf[e.courseId] != null)
            (
              entry: e,
              course: courseOf[e.courseId]!,
              semester: semesterOf[r.semesterId] ?? 0,
              draft: !r.isPublished,
            ),
  ]..sort((a, b) => a.entry.startTime.compareTo(b.entry.startTime));

  final exams =
      [
        for (final r in routines)
          if (r.type.isExam)
            for (final e in entries[r.id]!)
              if (!e.examDate!.isBefore(today) && courseOf[e.courseId] != null)
                (entry: e, course: courseOf[e.courseId]!, type: r.type),
      ]..sort((a, b) {
        final d = a.entry.examDate!.compareTo(b.entry.examDate!);
        return d != 0 ? d : a.entry.startTime.compareTo(b.entry.startTime);
      });

  final assigned = {for (final a in assignments) a.courseId};
  final withRoutine = {
    for (final r in routines)
      if (r.type == RoutineType.classRoutine) r.semesterId,
  };
  return LabDashboard(
    courses: courses.length,
    teachers: teachers.length,
    published: routines.where((r) => r.isPublished).length,
    today: todays,
    exams: exams.take(5).toList(),
    unassigned: session == null
        ? 0
        : courses.where((c) => !assigned.contains(c.id)).length,
    semestersWithoutRoutine: [
      for (final s in semesters)
        if (courses.any((c) => c.semesterId == s.id) &&
            !withRoutine.contains(s.id))
          s.number,
    ],
    session: session?.name,
  );
});

class LabDashboardScreen extends ConsumerWidget {
  const LabDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dash = ref.watch(labDashboardProvider);
    final now = ref.watch(clockProvider)();
    return Scaffold(
      appBar: AppBar(title: const Text('Dashboard')),
      body: switch (dash) {
        AsyncValue(hasValue: true, value: final d?) => RefreshIndicator(
          onRefresh: () => ref.refresh(labDashboardProvider.future),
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
                      label: 'Courses',
                      value: d.courses,
                      onTap: () => context.go(Routes.labCourses),
                    ),
                  ),
                  const SizedBox(width: AppSpace.xs),
                  Expanded(
                    child: StatTile(
                      label: 'Teachers',
                      value: d.teachers,
                      onTap: () => context.go(Routes.labTeachers),
                    ),
                  ),
                  const SizedBox(width: AppSpace.xs),
                  Expanded(
                    child: StatTile(
                      label: 'Published',
                      value: d.published,
                      onTap: () => context.go(Routes.labRoutines),
                    ),
                  ),
                ],
              ),

              if (d.unassigned > 0 || d.semestersWithoutRoutine.isNotEmpty) ...[
                const SectionHeader(title: 'Needs attention'),
                AppTileGroup(
                  children: [
                    if (d.unassigned > 0)
                      AppNavTile(
                        icon: LucideIcons.userX,
                        title:
                            '${pluralCount(d.unassigned, 'course')} without a '
                            'teacher',
                        subtitle: d.session,
                        onTap: () => context.go(Routes.labCourseAssignment),
                      ),
                    if (d.semestersWithoutRoutine.isNotEmpty)
                      AppNavTile(
                        icon: LucideIcons.calendarX,
                        title: 'No class routine yet',
                        subtitle: d.semestersWithoutRoutine
                            .map((n) => '${ordinal(n)} semester')
                            .join(', '),
                        onTap: () {
                          ref
                              .read(labSemesterProvider.notifier)
                              .select(d.semestersWithoutRoutine.first);
                          context.go(Routes.labRoutines);
                        },
                      ),
                  ],
                ),
              ],

              SectionHeader(
                title: 'Today · ${weekdayName(now.weekday)}',
                count: d.today.isEmpty ? null : d.today.length,
              ),
              if (d.today.isEmpty)
                const AppCard(
                  child: Text('No classes today.', style: AppType.bodySmall),
                )
              else
                AppTileGroup(
                  children: [
                    for (final t in d.today)
                      AppListTile(
                        title: '${t.course.code} · ${t.course.title}',
                        subtitle: [
                          timeRange(t.entry.startTime, t.entry.endTime),
                          '${ordinal(t.semester)} semester',
                          ?t.entry.room,
                        ].join(' · '),
                        onTap: () {
                          ref
                              .read(labSemesterProvider.notifier)
                              .select(t.semester);
                          context.go(Routes.labRoutines);
                        },
                        trailing: t.draft
                            ? const StatusBadge(label: 'Draft', showDot: false)
                            : null,
                      ),
                  ],
                ),

              const SectionHeader(title: 'Upcoming exams'),
              if (d.exams.isEmpty)
                const AppCard(
                  child: Text('No exams ahead.', style: AppType.bodySmall),
                )
              else
                AppTileGroup(
                  children: [
                    for (final x in d.exams)
                      AppListTile(
                        title: '${x.course.code} · ${x.course.title}',
                        subtitle: [
                          x.type.label,
                          shortDate(x.entry.examDate!),
                          timeRange(x.entry.startTime, x.entry.endTime),
                          ?x.entry.room,
                        ].join(' · '),
                        onTap: () => context.go(Routes.labRoutines),
                        trailing: StatusBadge(
                          label: daysUntil(x.entry.examDate!, now),
                          showDot: false,
                        ),
                      ),
                  ],
                ),
            ],
          ),
        ),
        AsyncValue(:final error?) => ErrorState(
          title: 'Couldn\'t load the dashboard',
          message: '$error',
          onRetry: () => ref.invalidate(labDashboardProvider),
        ),
        _ => Padding(
          padding: const EdgeInsets.all(AppSpace.screen),
          child: SkeletonLoader.list(count: 5),
        ),
      },
    );
  }
}
