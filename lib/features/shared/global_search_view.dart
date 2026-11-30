import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/widgets/empty_state.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/search_field.dart';
import '../../providers/reminder_provider.dart';
import '../../providers/syllabus_provider.dart';
import 'course_offering_card.dart';
import 'teacher_routine_card.dart';

/// One search box for everything:
/// - a teacher's name → their full weekly routine
/// - a course code / title → who teaches it, when, and whether a
///   mid-term or final exam is scheduled.
/// With an empty box it lists the whole syllabus.
class GlobalSearchView extends StatefulWidget {
  const GlobalSearchView({super.key, this.showReminders = false});

  /// Show the 🔔 button on every course.
  final bool showReminders;

  @override
  State<GlobalSearchView> createState() => _GlobalSearchViewState();
}

class _GlobalSearchViewState extends State<GlobalSearchView> {
  int? _semester;

  @override
  Widget build(BuildContext context) {
    final syllabus = context.watch<SyllabusProvider>();
    final reminders = widget.showReminders
        ? context.watch<ReminderProvider>()
        : null;

    final all = syllabus.results;
    final semesters = {
      for (final c in syllabus.courses.items) c.semester,
    }.toList()..sort();
    final results = _semester == null
        ? all
        : all.where((o) => o.course.semester == _semester).toList();
    final teachers = syllabus.teacherResults;
    final searching = syllabus.query.trim().isNotEmpty;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: SearchField(
            hint: 'Teacher name or course code (e.g. PSY 102)',
            initialValue: syllabus.query,
            onChanged: syllabus.setQuery,
          ),
        ),
        if (semesters.length > 1)
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                _chip(
                  'All',
                  _semester == null,
                  () => setState(() => _semester = null),
                ),
                for (final s in semesters)
                  _chip(
                    'Y${(s + 1) ~/ 2} S${s.isOdd ? 1 : 2}',
                    _semester == s,
                    () => setState(() => _semester = s),
                  ),
              ],
            ),
          ),
        Expanded(
          child: results.isEmpty && teachers.isEmpty
              ? EmptyState(
                  icon: Icons.search_off_rounded,
                  title: syllabus.courses.items.isEmpty
                      ? 'Syllabus is empty'
                      : 'Nothing found',
                  message: syllabus.courses.items.isEmpty
                      ? 'The admin has not added any course yet.'
                      : 'Try a teacher name or a course code like PSY 102.',
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                  children: [
                    if (teachers.isNotEmpty) ...[
                      _header('Teachers (${teachers.length})'),
                      for (final t in teachers) ...[
                        TeacherRoutineCard(routine: t),
                        const SizedBox(height: 12),
                      ],
                    ],
                    if (searching && results.isNotEmpty)
                      _header('Courses (${results.length})'),
                    for (final o in results) ...[
                      CourseOfferingCard(
                        offering: o,
                        reminderOn: reminders?.isEnabled(o.course.code),
                        onToggleReminder: reminders == null
                            ? null
                            : () => _toggleReminder(reminders, o.course.code),
                      ),
                      const SizedBox(height: 12),
                    ],
                  ],
                ),
        ),
      ],
    );
  }

  Future<void> _toggleReminder(ReminderProvider reminders, String code) async {
    final wasOn = reminders.isEnabled(code);
    await reminders.toggle(code);
    if (!mounted) return;
    showAppSnack(
      context,
      wasOn
          ? 'Reminder off for $code'
          : '🔔 You will be reminded ${reminders.minutesBefore} min '
                'before every $code class',
    );
  }

  Widget _header(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
    child: Text(
      text,
      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
    ),
  );

  Widget _chip(String label, bool selected, VoidCallback onTap) => Padding(
    padding: const EdgeInsets.only(right: 8),
    child: ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
    ),
  );
}
