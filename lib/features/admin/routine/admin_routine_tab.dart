import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/widgets/feedback.dart';
import '../../../data/models/class_schedule.dart';
import '../../../providers/schedule_provider.dart';
import '../../shared/weekly_routine_view.dart';
import 'schedule_form_screen.dart';

/// Admin: weekly routine with edit/delete on every class.
class AdminRoutineTab extends StatelessWidget {
  const AdminRoutineTab({super.key, this.teacherId});

  /// Only this teacher's classes (used from the teacher list).
  final String? teacherId;

  static Future<void> openForm(
    BuildContext context, {
    ClassSchedule? existing,
    String? courseCode,
    String? teacherId,
  }) {
    return Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ScheduleFormScreen(
          existing: existing,
          initialCourseCode: courseCode,
          initialTeacherId: teacherId,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return WeeklyRoutineView(
      teacherId: teacherId,
      emptyMessage: 'Tap “Add class” to schedule one.',
      onEdit: (s) => openForm(context, existing: s),
      onDelete: (s) async {
        final ok = await confirmDialog(
          context,
          title: 'Delete class?',
          message:
              '${s.courseCode} on ${s.day.label}, ${s.timeRange} '
              'will be removed from the routine.',
        );
        if (!ok || !context.mounted) return;
        await runWithFeedback(
          context,
          () => context.read<ScheduleProvider>().delete(s.id),
          success: 'Class deleted',
        );
      },
    );
  }
}
