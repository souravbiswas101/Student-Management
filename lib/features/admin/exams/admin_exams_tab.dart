import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/feedback.dart';
import '../../../data/models/exam.dart';
import '../../../providers/course_provider.dart';
import '../../../providers/exam_provider.dart';
import 'exam_form_screen.dart';

/// Admin: every mid-term and final exam — add / edit / delete.
class AdminExamsTab extends StatefulWidget {
  const AdminExamsTab({super.key});

  static Future<void> openForm(
    BuildContext context, {
    Exam? existing,
    String? courseCode,
  }) => Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) =>
          ExamFormScreen(existing: existing, initialCourseCode: courseCode),
    ),
  );

  @override
  State<AdminExamsTab> createState() => _AdminExamsTabState();
}

class _AdminExamsTabState extends State<AdminExamsTab> {
  bool _showPast = false;

  Future<void> _delete(Exam e) async {
    final ok = await confirmDialog(
      context,
      title: 'Delete exam?',
      message:
          '${e.type.label} of ${e.courseCode} on ${Exam.formatDate(e.date)} '
          'will be removed.',
    );
    if (!ok || !mounted) return;
    await runWithFeedback(
      context,
      () => context.read<ExamProvider>().delete(e.id),
      success: 'Exam deleted',
    );
  }

  @override
  Widget build(BuildContext context) {
    final exams = context.watch<ExamProvider>();
    final courses = context.watch<CourseProvider>();
    final list = _showPast ? exams.sorted : exams.upcoming;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '${exams.upcoming.length} upcoming • ${exams.count} total',
                  style: const TextStyle(color: AppColors.textSecondary),
                ),
              ),
              FilterChip(
                label: const Text('Show past'),
                selected: _showPast,
                onSelected: (v) => setState(() => _showPast = v),
              ),
            ],
          ),
        ),
        Expanded(
          child: list.isEmpty
              ? const EmptyState(
                  icon: Icons.event_note_rounded,
                  title: 'No exams scheduled',
                  message: 'Tap “Add exam” to set a mid-term or final.',
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                  itemCount: list.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, i) {
                    final e = list[i];
                    final course = courses.byCode(e.courseCode);
                    final color = e.type == ExamType.midTerm
                        ? AppColors.accent
                        : AppColors.primaryDark;
                    return Card(
                      child: ListTile(
                        onTap: () =>
                            AdminExamsTab.openForm(context, existing: e),
                        leading: CircleAvatar(
                          backgroundColor: color.withValues(alpha: 0.15),
                          child: Text(
                            e.type == ExamType.midTerm ? 'MID' : 'FIN',
                            style: TextStyle(
                              color: color,
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        title: Text(
                          '${e.courseCode}'
                          '${course == null ? '' : ' — ${course.title}'}',
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          [
                            Exam.formatDate(e.date),
                            e.timeRange,
                            if (e.room.isNotEmpty) e.room,
                          ].join(' • '),
                        ),
                        trailing: IconButton(
                          tooltip: 'Delete',
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () => _delete(e),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
