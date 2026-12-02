import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/supabase/models/models.dart';
import '../../../core/formatting.dart';
import '../../../core/routine_logic.dart';
import '../../../providers.dart';
import '../../../routes.dart';
import '../../auth/auth_controller.dart';
import '../app_bar_title.dart';
import '../syllabus_text.dart';

final courseOverviewProvider = FutureProvider.family<CourseOverview?, String>(
  (ref, id) => ref.watch(repositoriesProvider).student.courseOverview(id),
);

/// Everything about one course, for every role (read-only). Managers of
/// the department also get "Edit" — RLS decides what they can change.
class CourseOverviewScreen extends ConsumerWidget {
  const CourseOverviewScreen({
    super.key,
    required this.courseId,
    required this.basePath,
  });

  final String courseId;

  /// Path of this screen; "pdf" and "edit" open under it.
  final String basePath;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final page = ref.watch(courseOverviewProvider(courseId));
    final o = page.value;
    return Scaffold(
      appBar: AppBar(
        title: AppBarTitle(
          o?.course.code ?? 'Course',
          subtitle: o == null
              ? null
              : '${o.department.code} · ${ordinal(o.semesterNumber)} semester',
        ),
        actions: [
          if (o?.canManage ?? false)
            IconButton(
              tooltip: 'Edit course',
              icon: const Icon(LucideIcons.pencil),
              onPressed: () => context.go('$basePath/edit'),
            ),
        ],
      ),
      body: switch (page) {
        AsyncValue(hasValue: true, value: final o?) => RefreshIndicator(
          onRefresh: () => ref.refresh(courseOverviewProvider(courseId).future),
          child: _Body(o, basePath: basePath),
        ),
        AsyncValue(hasValue: true) => const EmptyState(
          icon: LucideIcons.bookOpen,
          title: 'Course not found',
          message: 'It may have been removed.',
        ),
        AsyncValue(:final error?) => ErrorState(
          message: '$error',
          onRetry: () => ref.invalidate(courseOverviewProvider(courseId)),
        ),
        _ => Padding(
          padding: const EdgeInsets.all(AppSpace.screen),
          child: SkeletonLoader.card(),
        ),
      },
    );
  }
}

class _Body extends ConsumerWidget {
  const _Body(this.o, {required this.basePath});

  final CourseOverview o;
  final String basePath;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(clockProvider)();
    final role = ref.watch(currentProfileProvider)?.role;
    final search = role == null ? null : Routes.searchOf(role);
    final c = o.course;
    final content = o.syllabusContent?.trim() ?? '';
    final state = nowAndNext(o.classEntries, now);
    final slots = [...o.classes]
      ..sort((a, b) {
        final d = weekPosition(a.dayOfWeek)
            .compareTo(weekPosition(b.dayOfWeek));
        return d != 0 ? d : a.start.compareTo(b.start);
      });

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.screen,
        AppSpace.lg,
        AppSpace.screen,
        AppSpace.xxl,
      ),
      children: [
        Text(c.title, style: AppType.display),
        const SizedBox(height: AppSpace.xs),
        Wrap(
          spacing: AppSpace.xs,
          runSpacing: AppSpace.xs,
          children: [
            StatusBadge(label: '${_credit(c.credit)} credits', showDot: false),
            StatusBadge(label: c.type.label, showDot: false),
            if (o.session != null)
              StatusBadge(label: o.session!, showDot: false),
          ],
        ),
        const SizedBox(height: AppSpace.md),
        AppTileGroup(
          children: [
            AppNavTile(
              icon: LucideIcons.building2,
              title: o.department.name,
              subtitle:
                  '${o.department.code} · '
                  '${ordinal(o.semesterNumber)} semester',
              onTap: search == null
                  ? () {}
                  : () => context.go(
                      Routes.departmentIn(search, o.department.id!),
                    ),
            ),
          ],
        ),

        // ------------------------------------------------------- teachers
        const SectionHeader(title: 'Teacher'),
        if (o.teachers.isEmpty)
          const AppCard(
            child: Text(
              'No teacher assigned this session.',
              style: AppType.bodySmall,
            ),
          )
        else
          AppTileGroup(
            children: [
              for (final t in o.teachers)
                AppPersonTile(
                  name: t.name,
                  detail: t.designation,
                  onTap: search == null
                      ? null
                      : () => context.go(Routes.teacherIn(search, t.id)),
                ),
            ],
          ),

        // -------------------------------------------------------- classes
        const SectionHeader(title: 'Class schedule'),
        if (slots.isEmpty)
          const AppCard(
            child: Text(
              'Not on a published class routine yet.',
              style: AppType.bodySmall,
            ),
          )
        else ...[
          _NowNextBanner(state: state, now: now),
          const SizedBox(height: AppSpace.xs),
          AppTileGroup(
            children: [
              for (final s in slots)
                AppListTile(
                  dense: true,
                  title: weekdayName(s.dayOfWeek),
                  subtitle: [timeRange(s.start, s.end), ?s.room].join(' · '),
                  trailing: s.draft
                      ? const StatusBadge(label: 'Draft', showDot: false)
                      : null,
                ),
            ],
          ),
        ],

        // ---------------------------------------------------------- exams
        const SectionHeader(title: 'Exams'),
        if (o.exams.isEmpty)
          const AppCard(
            child: Text('No exam scheduled yet.', style: AppType.bodySmall),
          )
        else
          AppTileGroup(
            children: [
              for (final e in o.exams)
                AppListTile(
                  title: '${e.type.label} · ${shortDate(e.date)}',
                  subtitle: [timeRange(e.start, e.end), ?e.room].join(' · '),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (e.draft) ...[
                        const StatusBadge(label: 'Draft', showDot: false),
                        const SizedBox(width: AppSpace.xxs),
                      ],
                      _Countdown(date: e.date, end: e.end, now: now),
                    ],
                  ),
                ),
            ],
          ),

        // ------------------------------------------------------- syllabus
        const SectionHeader(title: 'Syllabus'),
        if (content.isEmpty && o.syllabusPdfPath == null)
          const AppCard(
            child: Text(
              'The syllabus has not been added yet.',
              style: AppType.bodySmall,
            ),
          ),
        if (content.isNotEmpty) AppCard(child: SyllabusText(content)),
        if (o.syllabusPdfPath != null) ...[
          const SizedBox(height: AppSpace.xs),
          AppButton.secondary(
            label: 'View syllabus PDF',
            icon: LucideIcons.fileText,
            expand: true,
            onPressed: () => context.go('$basePath/pdf'),
          ),
        ],
      ],
    );
  }

  static String _credit(double c) =>
      c == c.roundToDouble() ? c.toInt().toString() : c.toStringAsFixed(1);
}

/// "Now running" or "Next class: Sunday 10:00–11:00, Room 301 (in 2 days)".
class _NowNextBanner extends StatelessWidget {
  const _NowNextBanner({required this.state, required this.now});

  final NowNext state;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final running = state.now;
    if (running != null) {
      return InlineAlert(
        tone: InlineAlertTone.success,
        message:
            'Now running: until ${time12(running.endTime)}'
            '${running.room == null ? '' : ', ${running.room}'}',
      );
    }
    final next = state.next;
    if (next == null) return const SizedBox.shrink();
    final when = switch (state.nextInDays) {
      0 => 'today',
      1 => 'tomorrow',
      final n => 'in $n days',
    };
    return InlineAlert(
      tone: InlineAlertTone.info,
      message:
          'Next class: ${weekdayName(next.dayOfWeek!)} '
          '${next.startTime.toDb()}–${next.endTime.toDb()}'
          '${next.room == null ? '' : ', ${next.room}'} ($when)',
    );
  }
}

class _Countdown extends StatelessWidget {
  const _Countdown({required this.date, required this.end, required this.now});

  final DateTime date;
  final ClockTime end;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final today = dateOnly(now);
    final day = dateOnly(date);
    final finished =
        day.isBefore(today) ||
        (day == today && now.hour * 60 + now.minute >= end.minutesOfDay);
    if (finished) return const StatusBadge(label: 'Finished', showDot: false);
    final days = day.difference(today).inDays;
    return StatusBadge(
      label: daysUntil(date, now),
      tone: days <= 1 ? StatusTone.warning : StatusTone.neutral,
    );
  }
}
