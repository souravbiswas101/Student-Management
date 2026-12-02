import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/supabase/models/models.dart';
import '../../../core/formatting.dart';
import '../../../providers.dart';
import '../../../routes.dart';
import '../../auth/auth_controller.dart';
import '../../shared/app_bar_title.dart';
import 'department_data.dart';

/// Builds a list body from an [AsyncValue] with the usual loading / error /
/// empty states.
Widget asyncList<T>(
  AsyncValue<List<T>> value, {
  required VoidCallback onRetry,
  required Widget empty,
  required Widget Function(List<T> items) builder,
}) => switch (value) {
  AsyncValue(hasValue: true, value: final items?) when items.isEmpty => empty,
  AsyncValue(hasValue: true, value: final items?) => builder(items),
  AsyncError(:final error) => ErrorState(message: '$error', onRetry: onRetry),
  _ => Padding(
    padding: const EdgeInsets.all(AppSpace.screen),
    child: SkeletonLoader.list(count: 5),
  ),
};

/// The Department tab's first screen: the student's own department, or
/// every department when the student has none.
class MyDepartmentScreen extends ConsumerWidget {
  const MyDepartmentScreen({super.key, this.initialTab});

  final String? initialTab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final deptId = ref.watch(currentProfileProvider)?.departmentId;
    if (deptId == null) return const AllDepartmentsScreen(isRoot: true);
    return DepartmentScreen(
      departmentId: deptId,
      basePath: Routes.studentDepartment,
      initialTab: initialTab,
      isOwn: true,
    );
  }
}

class AllDepartmentsScreen extends ConsumerWidget {
  const AllDepartmentsScreen({super.key, this.isRoot = false});

  /// Shown as the tab's first screen (student without a department).
  final bool isRoot;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final departments = ref.watch(allDepartmentsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('All departments')),
      body: asyncList(
        departments,
        onRetry: () => ref.invalidate(allDepartmentsProvider),
        empty: const EmptyState(
          icon: LucideIcons.building2,
          title: 'No departments yet',
        ),
        builder: (list) => RefreshIndicator(
          onRefresh: () => ref.refresh(allDepartmentsProvider.future),
          child: ListView(
            padding: const EdgeInsets.all(AppSpace.screen),
            children: [
              AppTileGroup(
                children: [
                  for (final d in list)
                    AppNavTile(
                      title: d.name,
                      value: d.code,
                      onTap: () =>
                          context.go(Routes.studentOtherDepartment(d.id!)),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A department with tabs: Semesters, Routines, Notices, Teachers.
class DepartmentScreen extends ConsumerWidget {
  const DepartmentScreen({
    super.key,
    required this.departmentId,
    required this.basePath,
    this.initialTab,
    this.isOwn = false,
  });

  final String departmentId;

  /// Path of this screen; sub-pages are pushed under it.
  final String basePath;
  final String? initialTab;
  final bool isOwn;

  static const tabs = ['semesters', 'routines', 'notices', 'teachers'];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dept = ref.watch(departmentByIdProvider(departmentId)).value;
    final start = tabs.indexOf(initialTab ?? '');

    return DefaultTabController(
      // Rebuild on a new initial tab (shortcut from the Overview).
      key: ValueKey(initialTab),
      length: tabs.length,
      initialIndex: start < 0 ? 0 : start,
      child: Scaffold(
        appBar: AppBar(
          title: AppBarTitle(dept?.code ?? 'Department', subtitle: dept?.name),
          actions: [
            if (isOwn)
              AppButton.tertiary(
                label: 'All departments',
                onPressed: () => context.go(Routes.studentAllDepartments),
              ),
          ],
          // Four fixed tabs: all visible on a 360px-wide phone.
          bottom: const TabBar(
            labelPadding: EdgeInsets.symmetric(horizontal: AppSpace.xxs),
            tabs: [
              Tab(text: 'Semesters'),
              Tab(text: 'Routines'),
              Tab(text: 'Notices'),
              Tab(text: 'Teachers'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _SemestersTab(departmentId, basePath),
            _RoutinesTab(departmentId, basePath),
            _NoticesTab(departmentId, basePath),
            _TeachersTab(departmentId, basePath),
          ],
        ),
      ),
    );
  }
}

class _SemestersTab extends ConsumerWidget {
  const _SemestersTab(this.deptId, this.basePath);

  final String deptId;
  final String basePath;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final semesters = ref.watch(semestersProvider(deptId));
    final courses = ref.watch(departmentCoursesProvider(deptId)).value;
    final mine = ref.watch(currentProfileProvider);
    final mySemester = mine?.departmentId == deptId
        ? mine?.currentSemester
        : null;

    return asyncList(
      semesters,
      onRetry: () => ref.invalidate(semestersProvider(deptId)),
      empty: const EmptyState(
        icon: LucideIcons.layers,
        title: 'No semesters yet',
      ),
      builder: (list) => ListView(
        padding: const EdgeInsets.all(AppSpace.screen),
        children: [
          AppTileGroup(
            children: [
              for (final s in list)
                AppListTile(
                  title: '${ordinal(s.number)} semester',
                  subtitle: [
                    s.title,
                    if (courses != null)
                      pluralCount(
                        courses.where((c) => c.semesterId == s.id).length,
                        'course',
                      ),
                  ].join(' · '),
                  onTap: () => context.go('$basePath/semester/${s.number}'),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (s.number == mySemester)
                        const StatusBadge(
                          label: 'Yours',
                          tone: StatusTone.info,
                          showDot: false,
                        ),
                      const SizedBox(width: AppSpace.xxs),
                      const Icon(
                        LucideIcons.chevronRight,
                        size: AppSizes.iconSmall,
                        color: AppPalette.textSubtle,
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RoutinesTab extends ConsumerWidget {
  const _RoutinesTab(this.deptId, this.basePath);

  final String deptId;
  final String basePath;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final routines = ref.watch(publishedRoutinesProvider(deptId));
    final semesters = ref.watch(semestersProvider(deptId)).value ?? const [];
    final session = ref.watch(currentSessionProvider).value;
    final numberOf = {for (final s in semesters) s.id: s.number};

    return asyncList(
      routines,
      onRetry: () => ref.invalidate(publishedRoutinesProvider(deptId)),
      empty: EmptyState(
        icon: LucideIcons.calendarDays,
        title: 'No published routines',
        message: session == null
            ? 'No academic session is running.'
            : 'Routines for ${session.name} will appear here once published.',
      ),
      builder: (list) {
        final sorted = [...list]
          ..sort((a, b) {
            final n = (numberOf[a.semesterId] ?? 0).compareTo(
              numberOf[b.semesterId] ?? 0,
            );
            return n != 0 ? n : a.type.index.compareTo(b.type.index);
          });
        return ListView(
          padding: const EdgeInsets.all(AppSpace.screen),
          children: [
            if (session != null)
              SectionHeader(
                title: session.name,
                count: sorted.length,
                padding: const EdgeInsets.fromLTRB(
                  AppSpace.xxs,
                  0,
                  0,
                  AppSpace.xs,
                ),
              ),
            AppTileGroup(
              children: [
                for (final r in sorted)
                  AppNavTile(
                    icon: r.type.isExam
                        ? LucideIcons.clipboardList
                        : LucideIcons.calendarDays,
                    title: r.type.label,
                    subtitle: numberOf[r.semesterId] == null
                        ? null
                        : '${ordinal(numberOf[r.semesterId]!)} semester',
                    onTap: () => context.go('$basePath/routine/${r.id}'),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _NoticesTab extends ConsumerWidget {
  const _NoticesTab(this.deptId, this.basePath);

  final String deptId;
  final String basePath;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notices = ref.watch(departmentNoticesProvider(deptId));
    final now = ref.watch(clockProvider)();
    return asyncList(
      notices,
      onRetry: () => ref.invalidate(departmentNoticesProvider(deptId)),
      empty: const EmptyState(icon: LucideIcons.megaphone, title: 'No notices'),
      builder: (list) => ListView(
        padding: const EdgeInsets.all(AppSpace.screen),
        children: [
          AppTileGroup(
            children: [
              for (final n in list)
                AppListTile(
                  leading: n.isPinned
                      ? const Icon(
                          LucideIcons.pin,
                          size: AppSizes.iconSmall,
                          color: AppPalette.secondary,
                        )
                      : null,
                  title: n.title,
                  subtitle: [
                    if (n.departmentId == null) 'University',
                    if (n.publishedAt != null) timeAgo(n.publishedAt!, now),
                  ].join(' · '),
                  onTap: () => context.go('$basePath/notice/${n.id}'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TeachersTab extends ConsumerWidget {
  const _TeachersTab(this.deptId, this.basePath);

  final String deptId;
  final String basePath;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final teachers = ref.watch(departmentTeachersProvider(deptId));
    return asyncList(
      teachers,
      onRetry: () => ref.invalidate(departmentTeachersProvider(deptId)),
      empty: const EmptyState(icon: LucideIcons.users, title: 'No teachers'),
      builder: (list) => ListView(
        padding: const EdgeInsets.all(AppSpace.screen),
        children: [
          AppTileGroup(
            children: [
              for (final t in list)
                AppPersonTile(
                  name: t.name,
                  detail: [t.designation, ?t.email].join(' · '),
                  onTap: () => context.go('$basePath/teacher/${t.id}'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
