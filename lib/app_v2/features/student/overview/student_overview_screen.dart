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
import 'student_overview_provider.dart';

/// First screen after a student signs in.
class StudentOverviewScreen extends ConsumerWidget {
  const StudentOverviewScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final overview = ref.watch(studentOverviewProvider);
    final now = ref.watch(clockProvider)();

    Future<void> reload() => ref.refresh(studentOverviewProvider.future);

    return Scaffold(
      appBar: AppBar(title: const Text('Overview')),
      body: switch (overview) {
        AsyncValue(hasValue: true, value: final state?) => RefreshIndicator(
          onRefresh: () => reload().catchError((_) => state),
          child: _Content(state: state, now: now),
        ),
        AsyncError(:final error) => ErrorState(
          title: 'Couldn\'t load your overview',
          message: '$error',
          onRetry: () => ref.invalidate(studentOverviewProvider),
        ),
        _ => const _LoadingOverview(),
      },
    );
  }
}

class _Content extends StatelessWidget {
  const _Content({required this.state, required this.now});

  final OverviewState state;
  final DateTime now;

  String get _header {
    final o = state.data;
    return [
      '${greeting(now)}, ${firstName(o.name)}',
      ?o.departmentCode,
      if (o.semester != null) '${ordinal(o.semester!)} semester',
      ?o.session,
    ].join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final o = state.data;
    final today = o.classesOn(now);
    final exams = o.examsFrom(now);

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(
        AppSpace.screen,
        AppSpace.md,
        AppSpace.screen,
        AppSpace.xxl,
      ),
      children: [
        if (state.offline) ...[
          _OfflineLabel(savedAt: state.savedAt, now: now),
          const SizedBox(height: AppSpace.xs),
        ],
        Text(_header, style: AppType.bodySmall),

        // ------------------------------------------------ today's classes
        SectionHeader(
          title: 'Today\'s classes',
          count: o.hasPlacement && today.isNotEmpty ? today.length : null,
        ),
        if (!o.hasPlacement)
          const InlineAlert(
            tone: InlineAlertTone.info,
            message:
                'Your department or semester is not set yet. Ask your '
                'department office to update your account.',
          )
        else if (today.isEmpty)
          AppCard(
            child: EmptyState(
              icon: LucideIcons.calendarCheck,
              title: 'No classes today',
              message: o.classes.isEmpty
                  ? 'The class routine has not been published yet.'
                  : 'Nothing on the routine for ${weekdayName(now.weekday)}.',
            ),
          )
        else
          AppTileGroup(
            children: [for (final c in today) _ClassRow(c, now: now)],
          ),

        // ------------------------------------------------ upcoming exams
        const SectionHeader(title: 'Upcoming exams'),
        if (exams.isEmpty)
          const AppCard(
            child: Text('No exams scheduled.', style: AppType.bodySmall),
          )
        else
          AppTileGroup(
            children: [for (final e in exams) _ExamRow(e, now: now)],
          ),

        // ------------------------------------------------------- notices
        SectionHeader(
          title: 'Notices',
          count: o.notices.isEmpty ? null : o.notices.length,
        ),
        if (o.notices.isEmpty)
          const AppCard(
            child: Text('No notices yet.', style: AppType.bodySmall),
          )
        else
          AppTileGroup(
            children: [
              for (final n in o.notices)
                _NoticeRow(
                  n,
                  now: now,
                  onTap: () => context.go(Routes.studentOverviewNotice(n.id!)),
                ),
            ],
          ),

        // ----------------------------------------------------- shortcuts
        const SectionHeader(title: 'Shortcuts'),
        Row(
          children: [
            Expanded(
              child: _Shortcut(
                icon: LucideIcons.bookOpen,
                label: 'My Courses',
                onTap: o.semester == null
                    ? null
                    : () => context.go(Routes.studentSemester(o.semester!)),
              ),
            ),
            const SizedBox(width: AppSpace.xs),
            Expanded(
              child: _Shortcut(
                icon: LucideIcons.calendarDays,
                label: 'Routines',
                onTap: o.departmentId == null
                    ? null
                    : () => context.go(Routes.studentDepartmentTab('routines')),
              ),
            ),
            const SizedBox(width: AppSpace.xs),
            Expanded(
              child: _Shortcut(
                icon: LucideIcons.fileText,
                label: 'Syllabus',
                onTap: o.departmentId == null
                    ? null
                    : () =>
                          context.go(Routes.studentDepartmentTab('semesters')),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _OfflineLabel extends StatelessWidget {
  const _OfflineLabel({required this.savedAt, required this.now});

  final DateTime savedAt;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const StatusBadge(label: 'Offline'),
        const SizedBox(width: AppSpace.xs),
        Expanded(
          child: Text(
            'Showing what was saved ${timeAgo(savedAt, now)}',
            style: AppType.caption,
          ),
        ),
      ],
    );
  }
}

class _ClassRow extends StatelessWidget {
  const _ClassRow(this.c, {required this.now});

  final ClassSlot c;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final minute = now.hour * 60 + now.minute;
    final ongoing =
        minute >= c.start.minutesOfDay && minute < c.end.minutesOfDay;
    final done = minute >= c.end.minutesOfDay;
    final details = [?c.room, ?c.teacher].join(' · ');

    return Opacity(
      opacity: done ? 0.6 : 1,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.md,
          vertical: AppSpace.sm,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 72,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    time12(c.start),
                    style: AppType.label.copyWith(
                      fontFeatures: AppType.tabular,
                    ),
                  ),
                  Text(
                    time12(c.end),
                    style: AppType.caption.copyWith(
                      fontFeatures: AppType.tabular,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpace.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${c.courseCode} · ${c.courseTitle}',
                    style: AppType.label,
                  ),
                  if (details.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(details, style: AppType.caption),
                  ],
                ],
              ),
            ),
            if (ongoing)
              const StatusBadge(label: 'Now', tone: StatusTone.info)
            else if (c.courseType == CourseType.lab)
              const StatusBadge(label: 'Lab', showDot: false),
          ],
        ),
      ),
    );
  }
}

class _ExamRow extends StatelessWidget {
  const _ExamRow(this.e, {required this.now});

  final ExamSlot e;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final soon = dateOnly(e.date).difference(dateOnly(now)).inDays <= 1;
    return AppListTile(
      leading: _DateBox(e.date),
      title: '${e.courseCode} · ${e.courseTitle}',
      subtitle: [e.type.label, timeRange(e.start, e.end), ?e.room].join(' · '),
      trailing: StatusBadge(
        label: daysUntil(e.date, now),
        tone: soon ? StatusTone.warning : StatusTone.neutral,
      ),
    );
  }
}

class _DateBox extends StatelessWidget {
  const _DateBox(this.date);

  final DateTime date;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: AppSizes.avatar + 4,
      padding: const EdgeInsets.symmetric(vertical: AppSpace.xxs),
      decoration: BoxDecoration(
        borderRadius: AppRadius.card,
        border: Border.all(color: AppPalette.border),
      ),
      child: Column(
        children: [
          Text(
            '${date.day}',
            style: AppType.heading.copyWith(
              height: 1.1,
              fontFeatures: AppType.tabular,
            ),
          ),
          Text(
            monthShort(date.month).toUpperCase(),
            style: AppType.caption.copyWith(fontSize: 10, height: 1.2),
          ),
        ],
      ),
    );
  }
}

class _NoticeRow extends StatelessWidget {
  const _NoticeRow(this.n, {required this.now, required this.onTap});

  final Notice n;
  final DateTime now;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AppListTile(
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
        _categoryLabel(n.category),
        if (n.publishedAt != null) timeAgo(n.publishedAt!, now),
      ].join(' · '),
      onTap: onTap,
      trailing: const Icon(
        LucideIcons.chevronRight,
        size: AppSizes.iconSmall,
        color: AppPalette.textSubtle,
      ),
    );
  }
}

String _categoryLabel(String c) =>
    c.isEmpty ? c : '${c[0].toUpperCase()}${c.substring(1)}';

class _Shortcut extends StatelessWidget {
  const _Shortcut({required this.icon, required this.label, this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      excludeSemantics: true,
      child: AppCard(
        onTap: onTap,
        padding: const EdgeInsets.symmetric(
          vertical: AppSpace.md,
          horizontal: AppSpace.xs,
        ),
        child: Column(
          children: [
            Icon(
              icon,
              size: AppSizes.icon,
              color: enabled ? AppPalette.accent : AppPalette.textSubtle,
            ),
            const SizedBox(height: AppSpace.xs),
            Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppType.label.copyWith(
                color: enabled ? AppPalette.text : AppPalette.textSubtle,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LoadingOverview extends StatelessWidget {
  const _LoadingOverview();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(AppSpace.screen),
      children: [
        const SkeletonLoader(child: SkeletonBox(width: 260, height: 14)),
        const SizedBox(height: AppSpace.lg),
        SkeletonLoader.list(count: 3),
        const SizedBox(height: AppSpace.lg),
        SkeletonLoader.list(count: 2),
        const SizedBox(height: AppSpace.lg),
        SkeletonLoader.card(),
      ],
    );
  }
}
