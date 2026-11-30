import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../data/models/course_offering.dart';
import '../../data/models/exam.dart';

/// Course + every class slot (teacher, day, time, room) + its mid-term
/// and final exams.
class CourseOfferingCard extends StatelessWidget {
  const CourseOfferingCard({
    super.key,
    required this.offering,
    this.reminderOn,
    this.onToggleReminder,
    this.trailing,
    this.onTap,
    this.showExams = true,
  });

  final CourseOffering offering;

  /// null = no bell icon.
  final bool? reminderOn;
  final VoidCallback? onToggleReminder;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool showExams;

  @override
  Widget build(BuildContext context) {
    final c = offering.course;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            _Pill(c.code, AppColors.primary, filled: true),
                            _Pill(c.shortSemesterLabel, AppColors.secondary),
                            _Pill('${_fmt(c.credit)} cr', AppColors.accent),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          c.title,
                          style: const TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        if (c.description.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            c.description,
                            style: const TextStyle(
                              fontSize: 13,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (reminderOn != null)
                    IconButton(
                      tooltip: reminderOn! ? 'Turn off reminder' : 'Remind me',
                      onPressed: onToggleReminder,
                      icon: Icon(
                        reminderOn!
                            ? Icons.notifications_active_rounded
                            : Icons.notifications_none_rounded,
                        color: reminderOn!
                            ? AppColors.accent
                            : AppColors.textSecondary,
                      ),
                    ),
                  ?trailing,
                ],
              ),
              const SizedBox(height: 10),
              if (offering.classes.isEmpty)
                const Text(
                  'No class scheduled yet',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontStyle: FontStyle.italic,
                  ),
                )
              else
                for (final sc in offering.classes)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6, right: 8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.background,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 40,
                            child: Text(
                              sc.schedule.day.short,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                color: AppColors.primary,
                              ),
                            ),
                          ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  sc.schedule.timeRange,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                                Text(
                                  '${sc.teacherName} • ${sc.schedule.room}',
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              if (showExams) ...[
                const SizedBox(height: 4),
                for (final type in ExamType.values)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6, right: 8),
                    child: ExamLine(type: type, exams: offering.examsOf(type)),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  static String _fmt(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toString();
}

class _Pill extends StatelessWidget {
  const _Pill(this.text, this.color, {this.filled = false});

  final String text;
  final Color color;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: filled ? color : color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: filled ? Colors.white : color,
        ),
      ),
    );
  }
}

/// "Mid term: Thu, 10 Dec 2026 · 10:00 AM - 12:00 PM · Hall 1"
/// or "Mid term: not scheduled yet".
class ExamLine extends StatelessWidget {
  const ExamLine({super.key, required this.type, required this.exams});

  final ExamType type;
  final List<Exam> exams;

  @override
  Widget build(BuildContext context) {
    final color = type == ExamType.midTerm
        ? AppColors.accent
        : AppColors.primaryDark;
    final scheduled = exams.isNotEmpty;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: scheduled ? color.withValues(alpha: 0.08) : AppColors.background,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            scheduled ? Icons.event_note_rounded : Icons.event_busy_outlined,
            size: 20,
            color: scheduled ? color : AppColors.textSecondary,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  scheduled ? type.label : '${type.label}: not scheduled yet',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: scheduled ? color : AppColors.textSecondary,
                  ),
                ),
                for (final e in exams)
                  Text(
                    [
                      Exam.formatDate(e.date),
                      e.timeRange,
                      if (e.room.isNotEmpty) e.room,
                      if (!e.isUpcoming()) 'done',
                    ].join(' • '),
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.textPrimary,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
