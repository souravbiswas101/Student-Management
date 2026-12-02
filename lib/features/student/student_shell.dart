import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/models/app_user.dart';
import '../../data/models/user_role.dart';
import '../../providers/reminder_provider.dart';
import '../auth/auth_guard.dart';
import '../shared/global_search_view.dart';
import '../shared/reminder_settings_view.dart';
import '../shared/sync_button.dart';
import '../shared/today_view.dart';
import '../shared/weekly_routine_view.dart';
import '../explore/explore_button.dart';

/// Student area (view only): today's classes, full routine, global search
/// (teacher → routine, course code → classes + exams), and class alarms.
class StudentShell extends StatelessWidget {
  const StudentShell({super.key});

  @override
  Widget build(BuildContext context) {
    return AuthGuard(
      role: UserRole.student,
      builder: (context, user) => _StudentHome(user: user),
    );
  }
}

class _StudentHome extends StatefulWidget {
  const _StudentHome({required this.user});

  final AppUser user;

  @override
  State<_StudentHome> createState() => _StudentHomeState();
}

class _StudentHomeState extends State<_StudentHome> {
  int _tab = 0;

  static const _titles = ['Today', 'Class Routine', 'Search', 'Alarms'];

  @override
  void initState() {
    super.initState();
    final reminders = context.read<ReminderProvider>();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => reminders.setScope(teacherId: null),
    );
  }

  @override
  Widget build(BuildContext context) {
    final firstName = widget.user.name.split(' ').first;
    return Scaffold(
      appBar: AppBar(
        title: Text(_titles[_tab]),
        actions: [
          const ExploreButton(),
          IconButton(
            tooltip: 'Log out',
            icon: const Icon(Icons.logout_rounded),
            onPressed: () => confirmLogout(context),
          ),
        ],
      ),
      body: SyncRefresh(
        child: IndexedStack(
          index: _tab,
          children: [
            TodayView(greeting: 'Hello, $firstName 👋'),
            const WeeklyRoutineView(),
            const GlobalSearchView(showReminders: true),
            const ReminderSettingsView(),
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
