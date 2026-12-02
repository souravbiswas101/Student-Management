import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/search_field.dart';
import '../../../data/models/course.dart';
import '../../../providers/admin_actions.dart';
import '../../../providers/schedule_provider.dart';
import '../../../providers/syllabus_provider.dart';
import '../../shared/course_offering_card.dart';
import '../routine/admin_routine_tab.dart';
import 'course_form_screen.dart';

/// Admin: the syllabus — add / edit / delete courses.
class AdminCoursesTab extends StatelessWidget {
  const AdminCoursesTab({super.key});

  static Future<void> openForm(
    BuildContext context, {
    Course? existing,
    int? semester,
  }) => Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) =>
          CourseFormScreen(existing: existing, initialSemester: semester),
    ),
  );

  Future<void> _delete(BuildContext context, Course c) async {
    final classes = context.read<ScheduleProvider>().forCourse(c.code).length;
    final ok = await confirmDialog(
      context,
      title: 'Delete ${c.code}?',
      message: classes == 0
          ? '"${c.title}" will be removed from the syllabus.'
          : '"${c.title}" and its $classes class(es) in the routine '
                'will be removed.',
    );
    if (!ok || !context.mounted) return;
    await runWithFeedback(
      context,
      () => context.read<AdminActions>().deleteCourse(c.code),
      success: 'Course deleted',
    );
  }

  @override
  Widget build(BuildContext context) {
    final syllabus = context.watch<SyllabusProvider>();
    final searching = syllabus.query.trim().isNotEmpty;
    final semester = syllabus.semester;
    final all = syllabus.courses.items;
    // Searching looks in every semester; otherwise one semester at a time.
    final results = searching
        ? syllabus.results
        : syllabus.results.where((o) => o.course.semester == semester).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: SearchField(
            hint: 'Search course code or title (all semesters)',
            initialValue: syllabus.query,
            onChanged: syllabus.setQuery,
          ),
        ),
        if (!searching)
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                for (var n = 1; n <= 8; n++)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(
                        '${semesterLabel(n).split(' ').first} · '
                        '${all.where((c) => c.semester == n).length}',
                      ),
                      tooltip: semesterLabel(n),
                      selected: n == semester,
                      onSelected: (_) => syllabus.setSemester(n),
                    ),
                  ),
              ],
            ),
          ),
        Expanded(
          child: results.isEmpty
              ? EmptyState(
                  icon: Icons.menu_book_rounded,
                  title: searching
                      ? 'No course found'
                      : 'No courses in the ${semesterLabel(semester)}',
                  message: searching
                      ? null
                      : 'Add the courses of this semester one by one.',
                  action: searching
                      ? null
                      : FilledButton.icon(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(180, 48),
                          ),
                          onPressed: () =>
                              openForm(context, semester: semester),
                          icon: const Icon(Icons.add),
                          label: Text('Add ${semesterLabel(semester)} course'),
                        ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                  itemCount: results.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (context, i) {
                    final o = results[i];
                    return CourseOfferingCard(
                      offering: o,
                      onTap: () => openForm(context, existing: o.course),
                      trailing: PopupMenuButton<String>(
                        tooltip: 'Options',
                        onSelected: (v) => switch (v) {
                          'edit' => openForm(context, existing: o.course),
                          'class' => AdminRoutineTab.openForm(
                            context,
                            courseCode: o.course.code,
                          ),
                          _ => _delete(context, o.course),
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(
                            value: 'edit',
                            child: ListTile(
                              leading: Icon(Icons.edit_outlined),
                              title: Text('Edit course'),
                            ),
                          ),
                          PopupMenuItem(
                            value: 'class',
                            child: ListTile(
                              leading: Icon(Icons.add_alarm_rounded),
                              title: Text('Add class'),
                            ),
                          ),
                          PopupMenuItem(
                            value: 'delete',
                            child: ListTile(
                              leading: Icon(
                                Icons.delete_outline,
                                color: Colors.red,
                              ),
                              title: Text('Delete'),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
