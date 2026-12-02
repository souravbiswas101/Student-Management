import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/theme/theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/supabase/models/models.dart';
import '../../../core/formatting.dart';
import '../../../core/routine_logic.dart';
import '../../../providers.dart';
import '../../../routes.dart';
import '../../shared/app_bar_title.dart';
import 'search_providers.dart';

/// A teacher: contact, courses this session, published exam duties.
class TeacherScreen extends ConsumerWidget {
  const TeacherScreen({
    super.key,
    required this.teacherId,
    required this.basePath,
  });

  final String teacherId;

  /// Path of this screen; course pages open under it.
  final String basePath;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final page = ref.watch(teacherOverviewProvider(teacherId));
    final o = page.value;
    return Scaffold(
      appBar: AppBar(
        title: AppBarTitle(
          o?.teacher.name ?? 'Teacher',
          subtitle: o?.departmentName,
        ),
      ),
      body: switch (page) {
        AsyncValue(hasValue: true, value: final o?) => RefreshIndicator(
          onRefresh: () =>
              ref.refresh(teacherOverviewProvider(teacherId).future),
          child: _Body(o, basePath: basePath),
        ),
        AsyncValue(hasValue: true) => const EmptyState(
          icon: LucideIcons.userX,
          title: 'Teacher not found',
        ),
        AsyncError(:final error) => ErrorState(
          message: '$error',
          onRetry: () => ref.invalidate(teacherOverviewProvider(teacherId)),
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

  final TeacherOverview o;
  final String basePath;

  Future<void> _launch(BuildContext context, Uri uri) async {
    final messenger = ScaffoldMessenger.of(context);
    if (!await launchUrl(uri)) {
      messenger.showSnackBar(
        const SnackBar(content: Text('No app on this phone can open it.')),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = o.teacher;
    final now = ref.watch(clockProvider)();
    final upcoming = [
      for (final d in o.duties)
        if (!d.date.isBefore(dateOnly(now))) d,
    ];
    final past = o.duties.length - upcoming.length;

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.screen,
        AppSpace.lg,
        AppSpace.screen,
        AppSpace.xxl,
      ),
      children: [
        Row(
          children: [
            MonogramAvatar(t.name, size: 56),
            const SizedBox(width: AppSpace.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(t.name, style: AppType.title),
                  Text(
                    [t.designation, ?o.departmentCode].join(' · '),
                    style: AppType.bodySmall,
                  ),
                ],
              ),
            ),
          ],
        ),

        const SectionHeader(title: 'Contact'),
        if (t.email == null && t.phone == null)
          const AppCard(
            child: Text('No contact details.', style: AppType.bodySmall),
          )
        else
          AppTileGroup(
            children: [
              if (t.email != null)
                AppNavTile(
                  icon: LucideIcons.mail,
                  title: t.email!,
                  onTap: () =>
                      _launch(context, Uri(scheme: 'mailto', path: t.email)),
                ),
              if (t.phone != null)
                AppNavTile(
                  icon: LucideIcons.phone,
                  title: t.phone!,
                  onTap: () =>
                      _launch(context, Uri(scheme: 'tel', path: t.phone)),
                ),
            ],
          ),

        SectionHeader(
          title: o.session == null ? 'Courses' : 'Courses · ${o.session}',
          count: o.courses.isEmpty ? null : o.courses.length,
        ),
        if (o.courses.isEmpty)
          const AppCard(
            child: Text(
              'No courses assigned this session.',
              style: AppType.bodySmall,
            ),
          )
        else
          AppTileGroup(
            children: [
              for (final c in o.courses)
                AppNavTile(
                  title: '${c.code} · ${c.title}',
                  subtitle: '${ordinal(c.semesterNumber)} semester',
                  onTap: () => context.go(Routes.courseIn(basePath, c.id)),
                ),
            ],
          ),

        SectionHeader(
          title: 'Weekly classes',
          count: o.classes.isEmpty ? null : o.classes.length,
        ),
        if (o.classes.isEmpty)
          const AppCard(
            child: Text(
              'No classes in published routines.',
              style: AppType.bodySmall,
            ),
          )
        else
          AppTileGroup(
            children: [
              for (final c
                  in [...o.classes]..sort((a, b) {
                    final d = weekPosition(a.dayOfWeek)
                        .compareTo(weekPosition(b.dayOfWeek));
                    return d != 0 ? d : a.start.compareTo(b.start);
                  }))
                AppListTile(
                  dense: true,
                  title: '${weekdayName(c.dayOfWeek)} · ${c.courseCode}',
                  subtitle: [
                    timeRange(c.start, c.end),
                    ?c.room,
                    c.courseTitle,
                  ].join(' · '),
                ),
            ],
          ),

        SectionHeader(
          title: 'Exam duties',
          count: upcoming.isEmpty ? null : upcoming.length,
        ),
        if (upcoming.isEmpty)
          AppCard(
            child: Text(
              past > 0
                  ? 'No upcoming duties.'
                  : 'No exam duties in published routines.',
              style: AppType.bodySmall,
            ),
          )
        else
          AppTileGroup(
            children: [
              for (final d in upcoming)
                AppListTile(
                  title: '${d.type.label} · ${shortDate(d.date)}',
                  subtitle: [
                    timeRange(d.start, d.end),
                    ?d.room,
                    d.courseCode,
                    ?d.note,
                  ].join(' · '),
                  trailing: StatusBadge(
                    label: daysUntil(d.date, now),
                    showDot: false,
                  ),
                ),
            ],
          ),
      ],
    );
  }
}
