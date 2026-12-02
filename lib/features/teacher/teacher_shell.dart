import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/widgets/empty_state.dart';
import '../../data/models/app_user.dart';
import '../../data/models/user_role.dart';
import '../../providers/auth_provider.dart';
import '../../providers/reminder_provider.dart';
import '../../providers/teacher_provider.dart';
import '../auth/auth_guard.dart';
import '../shared/reminder_settings_view.dart';
import '../shared/global_search_view.dart';
import '../shared/sync_button.dart';
import '../shared/today_view.dart';
import '../shared/weekly_routine_view.dart';
import '../explore/explore_button.dart';

/// Teacher area (read-only): own classes, global search (any teacher's
/// routine, any course's classes + exams), and alarms.
/// Only the Admin can change the routine.
class TeacherShell extends StatelessWidget {
  const TeacherShell({super.key});

  @override
  Widget build(BuildContext context) {
    return AuthGuard(
      role: UserRole.teacher,
      builder: (context, user) => _TeacherHome(user: user),
    );
  }
}

class _TeacherHome extends StatefulWidget {
  const _TeacherHome({required this.user});

  final AppUser user;

  @override
  State<_TeacherHome> createState() => _TeacherHomeState();
}

class _TeacherHomeState extends State<_TeacherHome> {
  int _tab = 0;

  static const _titles = ['Today', 'My Routine', 'Search', 'Alarms'];

  @override
  void initState() {
    super.initState();
    // Alarms on this phone now follow this teacher's classes.
    final reminders = context.read<ReminderProvider>();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => reminders.setScope(teacherId: widget.user.teacherId),
    );
  }

  Future<void> _logout() async {
    final reminders = context.read<ReminderProvider>();
    final auth = context.read<AuthProvider>();
    await confirmLogout(context);
    // Stop this teacher's alarms once they log out.
    if (!auth.isLoggedIn) reminders.setScope(teacherId: null);
  }

  @override
  Widget build(BuildContext context) {
    final teacherId = widget.user.teacherId;
    final teachers = context.watch<TeacherProvider>();
    final teacher = teacherId == null ? null : teachers.byId(teacherId);
    // Still loading the first time.
    final waiting = teachers.items.isEmpty && teachers.error == null;

    return Scaffold(
      appBar: AppBar(
        title: Text(_titles[_tab]),
        actions: [
          const ExploreButton(),
          IconButton(
            tooltip: 'Log out',
            icon: const Icon(Icons.logout_rounded),
            onPressed: _logout,
          ),
        ],
      ),
      body: SyncRefresh(
        child: teacher == null && waiting
            ? const Center(child: CircularProgressIndicator())
            : teacher == null
            ? const EmptyState(
                icon: Icons.person_off_outlined,
                title: 'Teacher profile not found',
                message: 'Please contact the admin.',
              )
            : IndexedStack(
                index: _tab,
                children: [
                  TodayView(
                    teacherId: teacher.id,
                    greeting: 'Hello, ${teacher.name} 👋',
                  ),
                  WeeklyRoutineView(
                    teacherId: teacher.id,
                    emptyMessage: 'You have no class on this day.',
                  ),
                  const GlobalSearchView(),
                  ReminderSettingsView(teacherId: teacher.id),
                ],
              ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.today_outlined),
            selectedIcon: Icon(Icons.today_rounded),
            label: 'Today',
          ),
          NavigationDestination(
            icon: Icon(Icons.calendar_month_outlined),
            selectedIcon: Icon(Icons.calendar_month_rounded),
            label: 'Routine',
          ),
          NavigationDestination(
            icon: Icon(Icons.search_outlined),
            selectedIcon: Icon(Icons.search_rounded),
            label: 'Search',
          ),
          NavigationDestination(
            icon: Icon(Icons.alarm_outlined),
            selectedIcon: Icon(Icons.alarm_rounded),
            label: 'Alarms',
          ),
        ],
      ),
    );
  }
}
