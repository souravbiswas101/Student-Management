import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/stat_card.dart';
import '../../data/models/app_user.dart';
import '../../providers/admin_actions.dart';
import '../../providers/auth_provider.dart';
import '../../providers/course_provider.dart';
import '../../providers/exam_provider.dart';
import '../../providers/schedule_provider.dart';
import '../../providers/teacher_provider.dart';
import '../../providers/user_provider.dart';
import '../shared/class_tile.dart';
import 'accounts/accounts_screen.dart';
import 'upload/csv_upload_screen.dart';

/// Admin overview: numbers, quick actions, today's classes, data tools.
class AdminHomeTab extends StatelessWidget {
  const AdminHomeTab({super.key, required this.user, required this.goToTab});

  final AppUser user;
  final ValueChanged<int> goToTab;

  Future<void> _deleteRoutine(BuildContext context) async {
    final ok = await confirmDialog(
      context,
      title: 'Delete the whole routine?',
      message: 'Every class will be removed. Courses, teachers and exams stay.',
      confirmLabel: 'Delete',
    );
    if (!ok || !context.mounted) return;
    await runWithFeedback(
      context,
      () => context.read<AdminActions>().deleteWholeRoutine(),
      success: 'Routine deleted',
    );
  }

  Future<void> _eraseAll(BuildContext context) async {
    final ok = await confirmDialog(
      context,
      title: 'Erase all data?',
      message:
          'All teachers (and their logins), the routine and exams will be '
          'deleted. The syllabus and admin/student accounts stay. '
          'This cannot be undone.',
      confirmLabel: 'Erase',
    );
    if (!ok || !context.mounted) return;
    await runWithFeedback(
      context,
      () => context.read<AdminActions>().eraseAllData(),
      success: 'All data erased',
    );
  }

  @override
  Widget build(BuildContext context) {
    final teachers = context.watch<TeacherProvider>();
    final courses = context.watch<CourseProvider>();
    final schedules = context.watch<ScheduleProvider>();
    final users = context.watch<UserProvider>();
    final exams = context.watch<ExamProvider>();
    final today = schedules.today;
    final next = nextClassToday(today);
    final isEmpty = teachers.items.isEmpty || schedules.items.isEmpty;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        Text(
          'Hello, ${user.name.split(' ').first} 👋',
          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
        ),
        Text(
          context.watch<AuthProvider>().activeDepartment?.name ??
              'You control teachers, syllabus and routine.',
          style: TextStyle(color: AppColors.textSecondary),
        ),
        const SizedBox(height: 16),
        if (isEmpty) ...[
          _GettingStarted(goToTab: goToTab),
          const SizedBox(height: 16),
        ],
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 2.1,
          children: [
            StatCard(
              label: 'Teachers',
              value: teachers.count,
              icon: Icons.co_present_rounded,
              color: AppColors.teacher,
              onTap: () => goToTab(4),
            ),
            StatCard(
              label: 'Courses',
              value: courses.count,
              icon: Icons.menu_book_rounded,
              color: AppColors.secondary,
              onTap: () => goToTab(2),
            ),
            StatCard(
              label: 'Classes / week',
              value: schedules.count,
              icon: Icons.calendar_month_rounded,
              color: AppColors.primary,
              onTap: () => goToTab(1),
            ),
            StatCard(
              label: 'Upcoming exams',
              value: exams.upcoming.length,
              icon: Icons.event_note_rounded,
              color: AppColors.accent,
              onTap: () => goToTab(3),
            ),
            StatCard(
              label: 'Accounts with access',
              value: users.activeCount,
              icon: Icons.verified_user_outlined,
              color: AppColors.accent,
              onTap: () => Navigator.of(
                context,
              ).push(MaterialPageRoute(builder: (_) => const AccountsScreen())),
            ),
          ],
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(
              child: Text(
                "Today's classes (${today.length})",
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                ),
              ),
            ),
            TextButton(
              onPressed: () => goToTab(1),
              child: const Text('Full routine'),
            ),
          ],
        ),
        if (today.isEmpty)
          const Card(
            child: ListTile(
              leading: Icon(Icons.free_breakfast_outlined),
              title: Text('No classes today'),
            ),
          )
        else
          for (final s in today.take(4)) ...[
            ClassTile(
              schedule: s,
              course: courses.byCode(s.courseCode),
              teacher: teachers.byId(s.teacherId),
              status: statusOf(s, nextToday: next),
            ),
            const SizedBox(height: 8),
          ],
        const SizedBox(height: 16),
        const Text(
          'Manage',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
        ),
        const SizedBox(height: 8),
        Card(
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.admin_panel_settings_outlined),
                title: const Text('Accounts & access'),
                subtitle: const Text('Grant / remove login access'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const AccountsScreen()),
                ),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.upload_file_rounded),
                title: const Text('Upload routine (CSV)'),
                subtitle: const Text('Add or replace the whole routine'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => CsvUploadScreen.open(context, UploadKind.routine),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.library_books_outlined),
                title: const Text('Upload syllabus (CSV)'),
                subtitle: const Text('Add or update courses'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => CsvUploadScreen.open(context, UploadKind.syllabus),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.event_busy_outlined),
                title: const Text('Delete whole routine'),
                subtitle: const Text('Remove every class'),
                onTap: () => _deleteRoutine(context),
              ),
              const Divider(height: 1),
              ListTile(
                leading: Icon(
                  Icons.delete_forever_outlined,
                  color: Theme.of(context).colorScheme.error,
                ),
                title: const Text('Erase all data'),
                subtitle: const Text('Teachers, routine and exams'),
                onTap: () => _eraseAll(context),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _GettingStarted extends StatelessWidget {
  const _GettingStarted({required this.goToTab});

  final ValueChanged<int> goToTab;

  @override
  Widget build(BuildContext context) {
    Widget step(int n, String text, VoidCallback onTap) => ListTile(
      contentPadding: EdgeInsets.zero,
      leading: CircleAvatar(
        radius: 14,
        backgroundColor: Colors.white,
        child: Text(
          '$n',
          style: const TextStyle(
            color: AppColors.primary,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      title: Text(text, style: const TextStyle(color: Colors.white)),
      trailing: const Icon(Icons.chevron_right, color: Colors.white),
      onTap: onTap,
    );

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 12, 8),
      decoration: BoxDecoration(
        gradient: AppColors.brandGradient,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            "Let's set things up",
            style: TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
          step(1, 'Add teachers', () => goToTab(4)),
          step(2, 'Check the syllabus', () => goToTab(2)),
          step(3, 'Build or upload the routine', () => goToTab(1)),
          step(4, 'Add mid-term & final exams', () => goToTab(3)),
        ],
      ),
    );
  }
}
