import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/search_field.dart';
import '../../../data/models/teacher.dart';
import '../../../providers/admin_actions.dart';
import '../../../providers/schedule_provider.dart';
import '../../../providers/teacher_provider.dart';
import '../../../providers/user_provider.dart';
import '../routine/admin_routine_tab.dart';
import 'teacher_form_screen.dart';

/// Admin: teacher list — add / edit / delete, access on/off,
/// and each teacher's routine.
class AdminTeachersTab extends StatefulWidget {
  const AdminTeachersTab({super.key});

  static Future<void> openForm(BuildContext context, {Teacher? existing}) =>
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => TeacherFormScreen(existing: existing),
        ),
      );

  @override
  State<AdminTeachersTab> createState() => _AdminTeachersTabState();
}

class _AdminTeachersTabState extends State<AdminTeachersTab> {
  String _query = '';

  Future<void> _delete(Teacher t) async {
    final classes = context.read<ScheduleProvider>().forTeacher(t.id).length;
    final ok = await confirmDialog(
      context,
      title: 'Delete ${t.name}?',
      message:
          'Their login will be removed'
          '${classes > 0 ? ' and $classes class(es) will be removed from the routine' : ''}.',
    );
    if (!ok || !mounted) return;
    await runWithFeedback(
      context,
      () => context.read<AdminActions>().deleteTeacher(t),
      success: 'Teacher deleted',
    );
  }

  void _openRoutine(Teacher t) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(title: Text("${t.name}'s routine")),
          body: AdminRoutineTab(teacherId: t.id),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => AdminRoutineTab.openForm(context, teacherId: t.id),
            icon: const Icon(Icons.add),
            label: const Text('Add class'),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final teachers = context.watch<TeacherProvider>();
    final users = context.watch<UserProvider>();
    final schedules = context.watch<ScheduleProvider>();
    final list = teachers.search(_query);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: SearchField(
            hint: 'Search name or email',
            onChanged: (v) => setState(() => _query = v),
          ),
        ),
        Expanded(
          child: list.isEmpty
              ? EmptyState(
                  icon: Icons.co_present_rounded,
                  title: teachers.items.isEmpty
                      ? 'No teachers yet'
                      : 'No teacher found',
                  message: teachers.items.isEmpty
                      ? 'Add teachers so you can assign classes.'
                      : null,
                  action: teachers.items.isEmpty
                      ? FilledButton.icon(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(180, 48),
                          ),
                          onPressed: () => AdminTeachersTab.openForm(context),
                          icon: const Icon(Icons.person_add_alt_1),
                          label: const Text('Add teacher'),
                        )
                      : null,
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                  itemCount: list.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, i) {
                    final t = list[i];
                    final account = users.byTeacherId(t.id);
                    final active = account?.isActive ?? false;
                    final classCount = schedules.forTeacher(t.id).length;
                    return Card(
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () =>
                            AdminTeachersTab.openForm(context, existing: t),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
                          child: Row(
                            children: [
                              CircleAvatar(
                                radius: 24,
                                backgroundColor: AppColors.teacher.withValues(
                                  alpha: 0.15,
                                ),
                                child: Text(
                                  _initials(t.name),
                                  style: const TextStyle(
                                    color: AppColors.teacher,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      t.name,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 15.5,
                                      ),
                                    ),
                                    Text(
                                      '${t.designation} • ${t.email}',
                                      style: const TextStyle(
                                        color: AppColors.textSecondary,
                                        fontSize: 13,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      '$classCount class(es)/week',
                                      style: const TextStyle(
                                        color: AppColors.primary,
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Tooltip(
                                message: active
                                    ? 'Access ON — tap to block'
                                    : 'Access OFF — tap to allow',
                                child: Switch(
                                  value: active,
                                  onChanged: account == null
                                      ? null
                                      : (v) => runWithFeedback(
                                          context,
                                          () => context
                                              .read<AdminActions>()
                                              .setAccess(account, v),
                                          success: v
                                              ? 'Access granted to ${t.name}'
                                              : 'Access removed from ${t.name}',
                                        ),
                                ),
                              ),
                              PopupMenuButton<String>(
                                tooltip: 'Options',
                                onSelected: (v) => switch (v) {
                                  'edit' => AdminTeachersTab.openForm(
                                    context,
                                    existing: t,
                                  ),
                                  'routine' => _openRoutine(t),
                                  _ => _delete(t),
                                },
                                itemBuilder: (_) => const [
                                  PopupMenuItem(
                                    value: 'edit',
                                    child: ListTile(
                                      leading: Icon(Icons.edit_outlined),
                                      title: Text('Edit'),
                                    ),
                                  ),
                                  PopupMenuItem(
                                    value: 'routine',
                                    child: ListTile(
                                      leading: Icon(
                                        Icons.calendar_month_outlined,
                                      ),
                                      title: Text('Routine'),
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
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  static String _initials(String name) {
    final parts = name
        .replaceAll(RegExp(r'^(Dr\.|Prof\.)\s*'), '')
        .split(' ')
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    return (parts.first[0] + (parts.length > 1 ? parts.last[0] : ''))
        .toUpperCase();
  }
}
