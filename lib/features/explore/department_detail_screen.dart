import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/errors/app_exception.dart';
import '../../core/routes/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/search_field.dart';
import '../../data/models/class_schedule.dart';
import '../../data/models/department.dart';
import '../../data/models/exam.dart';
import '../../data/models/explore.dart';
import '../../data/services/edutrack_api.dart';
import '../../providers/auth_provider.dart';
import '../admin/departments/departments_screen.dart';
import '../shared/class_tile.dart';
import '../shared/course_offering_card.dart';
import '../shared/teacher_routine_card.dart';

/// Everything of one department, read-only: the weekly routine (which
/// class is on now / next), every course with its classes and exams, the
/// exam list and each teacher's routine. The main admin can also jump
/// into the department to change it.
class DepartmentDetailScreen extends StatefulWidget {
  const DepartmentDetailScreen({super.key, required this.department});

  final Department department;

  @override
  State<DepartmentDetailScreen> createState() => _DepartmentDetailScreenState();
}

class _DepartmentDetailScreenState extends State<DepartmentDetailScreen> {
  DepartmentDetail? _data;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    try {
      final d = await context.read<EduTrackApi>().exploreDepartment(
        widget.department.id,
      );
      if (!mounted) return;
      setState(() {
        _data = d;
        _error = null;
      });
    } on AppException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _manage() async {
    final auth = context.read<AuthProvider>();
    await auth.enterDepartment(_data?.department ?? widget.department);
    if (!mounted) return;
    await Navigator.of(context).pushNamed(AppRoutes.adminHome);
    if (mounted) _load();
  }

  Future<void> _edit(Department d) async {
    if (await showDepartmentEditor(context, existing: d)) _load();
  }

  Future<void> _delete(Department d) async {
    if (await deleteDepartmentWithConfirm(context, d) && mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isSuper = context.watch<AuthProvider>().isSuper;
    final d = _data;
    final dept = d?.department ?? widget.department;
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: Text(dept.shortName, overflow: TextOverflow.ellipsis),
          actions: [
            if (isSuper)
              PopupMenuButton<String>(
                key: const Key('manage-department'),
                tooltip: 'Manage',
                icon: const Icon(Icons.edit_note_rounded),
                onSelected: (v) => switch (v) {
                  'manage' => _manage(),
                  'edit' => _edit(dept),
                  'admin' => showAddDepartmentAdmin(context, dept),
                  _ => _delete(dept),
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(
                    value: 'manage',
                    child: ListTile(
                      leading: Icon(Icons.admin_panel_settings_outlined),
                      title: Text('Open admin panel'),
                      subtitle: Text('Teachers, syllabus, routine, exams'),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'edit',
                    child: ListTile(
                      leading: Icon(Icons.edit_outlined),
                      title: Text('Edit name / code / faculty'),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'admin',
                    child: ListTile(
                      leading: Icon(Icons.person_add_alt_1_rounded),
                      title: Text('Add department admin'),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'delete',
                    child: ListTile(
                      leading: Icon(Icons.delete_outline, color: Colors.red),
                      title: Text('Delete department'),
                    ),
                  ),
                ],
              ),
            IconButton(
              tooltip: 'Refresh',
              icon: const Icon(Icons.refresh_rounded),
              onPressed: _load,
            ),
          ],
          bottom: const TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(text: 'Routine'),
              Tab(text: 'Courses'),
              Tab(text: 'Exams'),
              Tab(text: 'Teachers'),
            ],
          ),
        ),
        body: _error != null && d == null
            ? EmptyState(
                icon: Icons.cloud_off_rounded,
                title: _error!,
                action: FilledButton(
                  onPressed: _load,
                  child: const Text('Retry'),
                ),
              )
            : d == null
            ? const Center(child: CircularProgressIndicator())
            : TabBarView(
                children: [
                  _RoutineTab(data: d, onRefresh: _load),
                  _CoursesTab(data: d, onRefresh: _load),
                  _ExamsTab(data: d, onRefresh: _load),
                  _TeachersTab(data: d, onRefresh: _load),
                ],
              ),
      ),
    );
  }
}

Widget _empty(IconData icon, String title, Future<void> Function() refresh) =>
    RefreshIndicator(
      onRefresh: refresh,
      child: ListView(
        children: [EmptyState(icon: icon, title: title)],
      ),
    );

class _DayHeader extends StatelessWidget {
  const _DayHeader({required this.day, required this.isToday});

  final WeekDay day;
  final bool isToday;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 16, 4, 6),
    child: Text(
      isToday ? '${day.label} · Today' : day.label,
      style: TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w700,
        color: isToday ? AppColors.primary : AppColors.textPrimary,
      ),
    ),
  );
}

/// Day by day; today first, with the class on now / next highlighted.
class _RoutineTab extends StatelessWidget {
  const _RoutineTab({required this.data, required this.onRefresh});

  final DepartmentDetail data;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    if (data.schedules.isEmpty) {
      return _empty(
        Icons.calendar_month_outlined,
        'No class routine yet',
        onRefresh,
      );
    }
    final today = WeekDayX.fromDateTime(DateTime.now());
    final days = [
      for (var i = 0; i < WeekDay.values.length; i++)
        WeekDay.values[(today.index + i) % WeekDay.values.length],
    ].where((day) => data.classesOn(day).isNotEmpty);
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          for (final day in days) ...[
            _DayHeader(day: day, isToday: day == today),
            for (final s in data.classesOn(day))
              ClassTile(
                schedule: s,
                course: data.courseOf(s.courseCode),
                teacher: data.teacherOf(s.teacherId),
                status: statusOf(
                  s,
                  nextToday: day == today
                      ? nextClassToday(data.classesOn(day))
                      : null,
                ),
              ),
          ],
        ],
      ),
    );
  }
}

/// Every course (searchable by code / title) with its classes and exams.
class _CoursesTab extends StatefulWidget {
  const _CoursesTab({required this.data, required this.onRefresh});

  final DepartmentDetail data;
  final Future<void> Function() onRefresh;

  @override
  State<_CoursesTab> createState() => _CoursesTabState();
}

class _CoursesTabState extends State<_CoursesTab> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final all = widget.data.offerings;
    if (all.isEmpty) {
      return _empty(
        Icons.menu_book_outlined,
        'No course yet',
        widget.onRefresh,
      );
    }
    final q = _q.trim().toLowerCase();
    final qCode = q.replaceAll(' ', '');
    final list = q.isEmpty
        ? all
        : all.where((o) {
            final c = o.course;
            return c.code.toLowerCase().replaceAll(' ', '').contains(qCode) ||
                c.title.toLowerCase().contains(q);
          }).toList();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
          child: SearchField(
            hint: 'Course code or title',
            onChanged: (v) => setState(() => _q = v),
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: widget.onRefresh,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              children: [
                if (list.isEmpty)
                  const EmptyState(
                    icon: Icons.search_off_rounded,
                    title: 'No course found',
                  ),
                for (var i = 0; i < list.length; i++) ...[
                  if (i == 0 ||
                      list[i].course.semester != list[i - 1].course.semester)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
                      child: Text(
                        list[i].course.semesterLabel,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  CourseOfferingCard(offering: list[i]),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Upcoming exams first (soonest on top), then the ones already held.
class _ExamsTab extends StatelessWidget {
  const _ExamsTab({required this.data, required this.onRefresh});

  final DepartmentDetail data;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    if (data.exams.isEmpty) {
      return _empty(Icons.event_note_outlined, 'No exam scheduled', onRefresh);
    }
    final now = DateTime.now();
    final upcoming = data.exams.where((e) => e.isUpcoming(now)).toList();
    final past = data.exams.where((e) => !e.isUpcoming(now)).toList().reversed;
    Widget tile(Exam e, {bool done = false}) {
      final course = data.courseOf(e.courseCode);
      return Card(
        child: ListTile(
          leading: Icon(
            done ? Icons.event_available_rounded : Icons.event_rounded,
            color: done ? AppColors.textSecondary : AppColors.primary,
          ),
          title: Text(
            '${e.courseCode.toUpperCase()} · ${e.type.label}',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          subtitle: Text(
            [
              if (course != null) course.title,
              '${Exam.formatDate(e.date)} · ${e.timeRange}',
              if (e.room.isNotEmpty) 'Room: ${e.room}',
              if (e.note.isNotEmpty) e.note,
            ].join('\n'),
          ),
          isThreeLine: true,
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          if (upcoming.isNotEmpty) ...[
            _title('Upcoming (${upcoming.length})'),
            for (final e in upcoming) tile(e),
          ],
          if (past.isNotEmpty) ...[
            _title('Already held (${past.length})'),
            for (final e in past) tile(e, done: true),
          ],
        ],
      ),
    );
  }

  Widget _title(String t) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
    child: Text(
      t,
      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
    ),
  );
}

class _TeachersTab extends StatelessWidget {
  const _TeachersTab({required this.data, required this.onRefresh});

  final DepartmentDetail data;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    final routines = data.teacherRoutines;
    if (routines.isEmpty) {
      return _empty(Icons.people_outline_rounded, 'No teacher yet', onRefresh);
    }
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [for (final r in routines) TeacherRoutineCard(routine: r)],
      ),
    );
  }
}
