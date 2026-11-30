import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/time_utils.dart';
import '../../core/widgets/feedback.dart';
import '../../providers/course_provider.dart';
import '../../providers/reminder_provider.dart';
import '../../providers/schedule_provider.dart';

/// Alarm settings for Teacher / Student.
class ReminderSettingsView extends StatelessWidget {
  const ReminderSettingsView({super.key, this.teacherId});

  /// Set for teachers: shows "remind me before all my classes".
  final String? teacherId;

  @override
  Widget build(BuildContext context) {
    final reminders = context.watch<ReminderProvider>();
    final courses = context.watch<CourseProvider>();
    final schedules = context.watch<ScheduleProvider>();
    final alarms = reminders.buildReminders();

    final myCourseCodes = teacherId == null
        ? <String>{}
        : schedules.forTeacher(teacherId!).map((s) => s.courseCode).toSet();
    final allMineOn =
        myCourseCodes.isNotEmpty && myCourseCodes.every(reminders.isEnabled);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.alarm_rounded, color: AppColors.accent),
                    SizedBox(width: 8),
                    Text(
                      'Ring before class',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final m in ReminderProvider.minuteOptions)
                      ChoiceChip(
                        label: Text(m == 60 ? '1 hour' : '$m min'),
                        selected: reminders.minutesBefore == m,
                        onSelected: (_) => reminders.setMinutesBefore(m),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  onPressed: () async {
                    await reminders.testSound();
                    if (context.mounted) {
                      showAppSnack(context, 'Test alarm sent 🔔');
                    }
                  },
                  icon: const Icon(Icons.volume_up_rounded),
                  label: const Text('Test alarm sound'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (teacherId != null)
          Card(
            child: SwitchListTile(
              value: allMineOn,
              onChanged: myCourseCodes.isEmpty
                  ? null
                  : (v) => reminders.setAll(myCourseCodes, v),
              secondary: const Icon(Icons.co_present_rounded),
              title: const Text('Remind me before all my classes'),
              subtitle: Text(
                myCourseCodes.isEmpty
                    ? 'You have no classes assigned yet'
                    : '${myCourseCodes.length} course(s)',
              ),
            ),
          ),
        if (teacherId != null) const SizedBox(height: 12),
        Text(
          'Courses with reminders',
          style: Theme.of(context).textTheme.titleMedium
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        if (reminders.enabledCourses.isEmpty)
          const Card(
            child: ListTile(
              leading: Icon(Icons.notifications_none_rounded),
              title: Text('No reminders yet'),
              subtitle: Text('Tap 🔔 on a course in the Syllabus tab.'),
            ),
          )
        else
          Card(
            child: Column(
              children: [
                for (final code in reminders.enabledCourses)
                  ListTile(
                    leading: const Icon(
                      Icons.notifications_active_rounded,
                      color: AppColors.accent,
                    ),
                    title: Text(code),
                    subtitle: Text(courses.byCode(code)?.title ?? 'Removed'),
                    trailing: IconButton(
                      tooltip: 'Remove',
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => reminders.toggle(code),
                    ),
                  ),
              ],
            ),
          ),
        const SizedBox(height: 18),
        Text(
          'Weekly alarms (${alarms.length})',
          style: Theme.of(context).textTheme.titleMedium
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        if (alarms.isEmpty)
          const Text(
            'No alarms scheduled.',
            style: TextStyle(color: AppColors.textSecondary),
          )
        else
          Card(
            child: Column(
              children: [
                for (final a in alarms)
                  ListTile(
                    dense: true,
                    leading: CircleAvatar(
                      radius: 18,
                      backgroundColor: AppColors.primary.withValues(alpha: 0.1),
                      child: Text(
                        a.day.short,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                    title: Text(a.title),
                    subtitle: Text(a.body),
                    trailing: Text(
                      TimeUtils.format(a.minutes),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
