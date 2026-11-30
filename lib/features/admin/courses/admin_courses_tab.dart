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

  static Future<void> openForm(BuildContext context, {Course? existing}) =>
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => CourseFormScreen(existing: existing)),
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
    final results = syllabus.results;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: SearchField(
            hint: 'Search course code or title',
            initialValue: syllabus.query,
            onChanged: syllabus.setQuery,
          ),
        ),
        Expanded(
          child: results.isEmpty
              ? EmptyState(
                  icon: Icons.menu_book_rounded,
                  title: syllabus.courses.items.isEmpty
                      ? 'No courses yet'
                      : 'No course found',
                  message: syllabus.courses.items.isEmpty
                      ? 'Add the first course of your syllabus.'
                      : null,
                  action: syllabus.courses.items.isEmpty
                      ? FilledButton.icon(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(180, 48),
                          ),
                          onPressed: () => openForm(context),
                          icon: const Icon(Icons.add),
                          label: const Text('Add course'),
                        )
                      : null,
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
