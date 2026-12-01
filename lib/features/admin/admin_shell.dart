import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/routes/app_routes.dart';
import '../../core/widgets/feedback.dart';
import '../../data/models/user_role.dart';
import '../../providers/auth_provider.dart';
import '../../providers/course_provider.dart';
import '../../providers/teacher_provider.dart';
import '../auth/auth_guard.dart';
import '../shared/sync_button.dart';
import 'admin_home_tab.dart';
import 'courses/admin_courses_tab.dart';
import 'exams/admin_exams_tab.dart';
import 'routine/admin_routine_tab.dart';
import 'teachers/admin_teachers_tab.dart';
import 'upload/csv_upload_screen.dart';
import '../explore/explore_button.dart';

/// Admin area: Home · Routine · Syllabus · Exams · Teachers.
class AdminShell extends StatefulWidget {
  const AdminShell({super.key});

  @override
  State<AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends State<AdminShell> {
  int _tab = 0;

  static const _titles = [
    'Admin',
    'Class Routine',
    'Syllabus',
    'Exams',
    'Teachers',
  ];

  void _addClass() {
    final noCourses = context.read<CourseProvider>().items.isEmpty;
    final noTeachers = context.read<TeacherProvider>().items.isEmpty;
    if (noCourses || noTeachers) {
      showAppSnack(
        context,
        'Add at least one ${noTeachers ? 'teacher' : 'course'} first.',
        error: true,
      );
      setState(() => _tab = noTeachers ? 4 : 2);
      return;
    }
    AdminRoutineTab.openForm(context);
  }

  Widget? _fab() => switch (_tab) {
    1 => FloatingActionButton.extended(
      onPressed: _addClass,
      icon: const Icon(Icons.add_alarm_rounded),
      label: const Text('Add class'),
    ),
    2 => FloatingActionButton.extended(
      onPressed: () => AdminCoursesTab.openForm(context),
      icon: const Icon(Icons.add),
      label: const Text('Add course'),
    ),
    3 => FloatingActionButton.extended(
      onPressed: () => AdminExamsTab.openForm(context),
      icon: const Icon(Icons.event_available_rounded),
      label: const Text('Add exam'),
    ),
    4 => FloatingActionButton.extended(
      onPressed: () => AdminTeachersTab.openForm(context),
      icon: const Icon(Icons.person_add_alt_1),
      label: const Text('Add teacher'),
    ),
    _ => null,
  };

  @override
  Widget build(BuildContext context) {
    return AuthGuard(
      role: UserRole.admin,
      builder: (context, user) => Scaffold(
        appBar: AppBar(
          // Main admin: back to the list of all departments.
          leading: user.isSuper
              ? IconButton(
                  tooltip: 'All departments',
                  icon: const Icon(Icons.apartment_rounded),
                  onPressed: () async {
                    final nav = Navigator.of(context);
                    await context.read<AuthProvider>().leaveDepartment();
                    if (nav.canPop()) {
                      nav.pop();
                    } else {
                      nav.pushReplacementNamed(AppRoutes.departments);
                    }
                  },
                )
              : null,
          title: Text(
            [
              ?context.watch<AuthProvider>().activeDepartment?.code,
              _titles[_tab],
            ].join(' · '),
          ),
          actions: [
            const ExploreButton(),
            if (_tab >= 1 && _tab <= 3)
              IconButton(
                tooltip: const [
                  '',
                  'Upload routine',
                  'Upload syllabus',
                  'Upload exam routine',
                ][_tab],
                icon: const Icon(Icons.upload_file_rounded),
                onPressed: () => CsvUploadScreen.open(
                  context,
                  const [
                    UploadKind.routine,
                    UploadKind.routine,
                    UploadKind.syllabus,
                    UploadKind.exams,
                  ][_tab],
                ),
              ),
            const SyncButton(),
            IconButton(
              tooltip: 'Log out',
              icon: const Icon(Icons.logout_rounded),
              onPressed: () => confirmLogout(context),
            ),
          ],
        ),
        body: IndexedStack(
          index: _tab,
          children: [
            AdminHomeTab(user: user, goToTab: (i) => setState(() => _tab = i)),
            const AdminRoutineTab(),
            const AdminCoursesTab(),
            const AdminExamsTab(),
            const AdminTeachersTab(),
          ],
        ),
        floatingActionButton: _fab(),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: (i) => setState(() => _tab = i),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.dashboard_outlined),
              selectedIcon: Icon(Icons.dashboard_rounded),
              label: 'Home',
            ),
            NavigationDestination(
              icon: Icon(Icons.calendar_month_outlined),
              selectedIcon: Icon(Icons.calendar_month_rounded),
              label: 'Routine',
            ),
            NavigationDestination(
              icon: Icon(Icons.menu_book_outlined),
              selectedIcon: Icon(Icons.menu_book_rounded),
              label: 'Syllabus',
            ),
            NavigationDestination(
              icon: Icon(Icons.event_note_outlined),
              selectedIcon: Icon(Icons.event_note_rounded),
              label: 'Exams',
            ),
            NavigationDestination(
              icon: Icon(Icons.co_present_outlined),
              selectedIcon: Icon(Icons.co_present_rounded),
              label: 'Teachers',
            ),
          ],
        ),
      ),
    );
  }
}
