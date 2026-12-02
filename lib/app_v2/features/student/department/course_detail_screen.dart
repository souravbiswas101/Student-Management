import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../core/formatting.dart';
import '../../shared/app_bar_title.dart';
import '../../shared/syllabus_text.dart';
import 'department_data.dart';

class CourseDetailScreen extends ConsumerWidget {
  const CourseDetailScreen({
    super.key,
    required this.courseId,
    required this.pdfLocation,
    this.departmentId,
    this.semesterNumber,
  });

  final String courseId;
  final String? departmentId;
  final int? semesterNumber;

  /// Where "View syllabus PDF" goes.
  final String pdfLocation;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final page = ref.watch(coursePageProvider(courseId));
    final dept = departmentId == null
        ? null
        : ref.watch(departmentByIdProvider(departmentId!)).value;
    final subtitle = [
      ?dept?.code,
      if (semesterNumber != null) '${ordinal(semesterNumber!)} semester',
    ].join(' · ');

    return Scaffold(
      appBar: AppBar(
        title: AppBarTitle(
          page.value?.course.code ?? 'Course',
          subtitle: subtitle.isEmpty ? null : subtitle,
        ),
      ),
      body: switch (page) {
        AsyncValue(hasValue: true, value: final p?) => RefreshIndicator(
          onRefresh: () => ref.refresh(coursePageProvider(courseId).future),
          child: _Body(p, onOpenPdf: () => context.go(pdfLocation)),
        ),
        AsyncValue(hasValue: true) => const EmptyState(
          icon: LucideIcons.bookOpen,
          title: 'Course not found',
        ),
        AsyncError(:final error) => ErrorState(
          message: '$error',
          onRetry: () => ref.invalidate(coursePageProvider(courseId)),
        ),
        _ => Padding(
          padding: const EdgeInsets.all(AppSpace.screen),
          child: SkeletonLoader.card(),
        ),
      },
    );
  }
}

class _Body extends StatelessWidget {
  const _Body(this.p, {required this.onOpenPdf});

  final CoursePage p;
  final VoidCallback onOpenPdf;

  @override
  Widget build(BuildContext context) {
    final c = p.course;
    final content = p.syllabus?.content?.trim();
    final hasPdf = p.syllabus?.pdfPath != null;

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.screen,
        AppSpace.lg,
        AppSpace.screen,
        AppSpace.xxl,
      ),
      children: [
        Text(c.title, style: AppType.display),
        const SizedBox(height: AppSpace.md),
        AppTileGroup(
          children: [
            AppKeyValueTile(label: 'Code', value: c.code),
            AppKeyValueTile(
              label: 'Credit',
              value: c.credit == c.credit.roundToDouble()
                  ? c.credit.toInt().toString()
                  : c.credit.toStringAsFixed(1),
            ),
            AppKeyValueTile(label: 'Type', value: c.type.label),
            AppKeyValueTile(
              label: 'Teacher',
              value: p.teacher == null
                  ? 'Not assigned'
                  : '${p.teacher!.name}\n${p.teacher!.designation}',
            ),
          ],
        ),

        const SectionHeader(title: 'Syllabus'),
        if (content == null || content.isEmpty)
          if (!hasPdf)
            const AppCard(
              child: Text(
                'The syllabus has not been added yet.',
                style: AppType.bodySmall,
              ),
            )
          else
            const SizedBox.shrink()
        else
          AppCard(child: SyllabusText(content)),
        if (hasPdf) ...[
          const SizedBox(height: AppSpace.xs),
          AppButton.secondary(
            label: 'View syllabus PDF',
            icon: LucideIcons.fileText,
            expand: true,
            onPressed: onOpenPdf,
          ),
        ],

        const SectionHeader(title: 'Class times'),
        if (p.classes.isEmpty)
          const AppCard(
            child: Text(
              'Not on a published class routine.',
              style: AppType.bodySmall,
            ),
          )
        else
          AppTileGroup(
            children: [
              for (final e in p.classes)
                AppListTile(
                  dense: true,
                  title: weekdayName(e.dayOfWeek!),
                  subtitle: [
                    timeRange(e.startTime, e.endTime),
                    ?e.room,
                  ].join(' · '),
                ),
            ],
          ),

        const SectionHeader(title: 'Exam dates'),
        if (p.exams.isEmpty)
          const AppCard(
            child: Text('No exams scheduled.', style: AppType.bodySmall),
          )
        else
          AppTileGroup(
            children: [
              for (final (e, type) in p.exams)
                AppListTile(
                  dense: true,
                  title: '${type.label} · ${shortDate(e.examDate!)}',
                  subtitle: [
                    timeRange(e.startTime, e.endTime),
                    ?e.room,
                  ].join(' · '),
                ),
            ],
          ),
      ],
    );
  }
}
