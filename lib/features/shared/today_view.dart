import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/time_utils.dart';
import '../../core/widgets/empty_state.dart';
import '../../data/models/class_schedule.dart';
import '../../providers/course_provider.dart';
import '../../providers/schedule_provider.dart';
import '../../providers/teacher_provider.dart';
import 'class_tile.dart';

const _months = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// Today's classes with a highlighted "now / next" card.
class TodayView extends StatelessWidget {
  const TodayView({super.key, this.teacherId, this.greeting});

  /// Only this teacher's classes when set.
  final String? teacherId;
  final String? greeting;

  @override
  Widget build(BuildContext context) {
    final schedules = context.watch<ScheduleProvider>();
    final courses = context.watch<CourseProvider>();
    final teachers = context.watch<TeacherProvider>();

    final now = DateTime.now();
    final today = WeekDayX.fromDateTime(now);
    final list = schedules
        .forDay(today)
        .where((s) => teacherId == null || s.teacherId == teacherId)
        .toList();
    final next = nextClassToday(list);
    ClassSchedule? current;
    for (final s in list) {
      if (statusOf(s) == ClassStatus.now) current = s;
    }
    final focus = current ?? next;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        _HeaderCard(
          greeting: greeting,
          date: '${today.label}, ${now.day} ${_months[now.month - 1]}',
          classCount: list.length,
          focusText: focus == null
              ? (list.isEmpty ? 'Enjoy your free day!' : 'All classes done 🎉')
              : current != null
              ? '${focus.courseCode} is running now in ${focus.room}'
              : 'Next: ${focus.courseCode} at '
                    '${TimeUtils.format(focus.startMinutes)} (${focus.room})',
        ),
        const SizedBox(height: 18),
        Text(
          "Today's classes",
          style: Theme.of(context).textTheme.titleMedium
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 10),
        if (list.isEmpty)
          const EmptyState(
            icon: Icons.free_breakfast_outlined,
            title: 'No classes today',
          )
        else
          for (final s in list) ...[
            ClassTile(
              schedule: s,
              course: courses.byCode(s.courseCode),
              teacher: teachers.byId(s.teacherId),
              showTeacher: teacherId == null,
              status: statusOf(s, nextToday: next),
            ),
            const SizedBox(height: 10),
          ],
      ],
    );
  }
}

class _HeaderCard extends StatelessWidget {
  const _HeaderCard({
    required this.date,
    required this.classCount,
    required this.focusText,
    this.greeting,
  });

  final String? greeting;
  final String date;
  final int classCount;
  final String focusText;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: AppColors.brandGradient,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (greeting != null)
            Text(
              greeting!,
              style: const TextStyle(color: Colors.white70, fontSize: 14),
            ),
          Text(
            date,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 22,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              const Icon(Icons.class_outlined, color: Colors.white, size: 18),
              const SizedBox(width: 6),
              Text(
                '$classCount class${classCount == 1 ? '' : 'es'} today',
                style: const TextStyle(color: Colors.white),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              const Icon(Icons.schedule_rounded, color: Colors.white, size: 18),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  focusText,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
