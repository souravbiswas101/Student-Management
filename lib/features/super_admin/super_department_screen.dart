import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/errors/app_exception.dart';
import '../../core/theme/theme.dart';
import '../../core/widgets/widgets.dart';
import '../../data/models/app_user.dart';
import '../../data/models/department.dart';
import '../../data/models/user_role.dart';
import '../../data/services/edutrack_api.dart';
import 'super_departments_tab.dart';

/// One department for the main admin: its lab admin (assigned from the
/// accounts list), edit, delete. Nothing inside the department itself.
class SuperDepartmentScreen extends StatefulWidget {
  const SuperDepartmentScreen({
    super.key,
    required this.department,
    this.offerAdmin = false,
  });

  final Department department;

  /// Just added: open "Assign lab admin" right away.
  final bool offerAdmin;

  @override
  State<SuperDepartmentScreen> createState() => _SuperDepartmentScreenState();
}

class _SuperDepartmentScreenState extends State<SuperDepartmentScreen> {
  late Department _d = widget.department;
  List<AppUser>? _admins;
  String? _error;

  EduTrackApi get _api => context.read<EduTrackApi>();

  @override
  void initState() {
    super.initState();
    _load().then((_) {
      if (widget.offerAdmin && mounted) _assign();
    });
  }

  Future<void> _load() async {
    try {
      final (admins, all) = await (
        _api.departmentAdmins(_d.id),
        _api.departments(),
      ).wait;
      if (!mounted) return;
      setState(() {
        _admins = admins;
        _d = all.firstWhere((x) => x.id == _d.id, orElse: () => _d);
        _error = null;
      });
    } on AppException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  void _snack(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  Future<void> _edit() async {
    final saved = await showDepartmentForm(context, existing: _d);
    if (saved == null || !mounted) return;
    _snack('Saved');
    await _load();
  }

  Future<void> _assign() async {
    final current = _admins ?? const <AppUser>[];
    final picked = await showAssignLabAdmin(context, department: _d);
    if (picked == null || !mounted) return;

    // One lab admin per department: replacing asks first.
    if (current.isNotEmpty) {
      final names = current.map((a) => a.name).join(', ');
      final ok = await ConfirmDialog.show(
        context,
        title: 'Replace the lab admin?',
        message:
            '${_d.code} already has a lab admin ($names). '
            '${picked.name} will replace them; they become read-only '
            'students of ${_d.code}.',
        confirmLabel: 'Replace',
      );
      if (!ok || !mounted) return;
    }
    try {
      await _api.addDepartmentAdmin(_d.id, email: picked.email);
      for (final old in current) {
        if (old.id != picked.id) {
          await _api.removeDepartmentAdmin(_d.id, old.id);
        }
      }
      _snack('${picked.name} is now the lab admin of ${_d.code}');
    } on AppException catch (e) {
      _snack(e.message);
    }
    await _load();
  }

  Future<void> _remove(AppUser admin) async {
    final ok = await ConfirmDialog.show(
      context,
      title: 'Remove ${admin.name}?',
      message:
          'They will no longer manage ${_d.code} and become a read-only '
          'student there.',
      confirmLabel: 'Remove',
      destructive: true,
    );
    if (!ok || !mounted) return;
    try {
      await _api.removeDepartmentAdmin(_d.id, admin.id);
      _snack('${admin.name} removed');
    } on AppException catch (e) {
      _snack(e.message);
    }
    await _load();
  }

  Future<void> _delete() async {
    final ok = await ConfirmDialog.show(
      context,
      title: 'Delete ${_d.code}?',
      message:
          '${_d.name} and its syllabus, teachers, routine and exams will '
          'be removed. This can\'t be undone.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!ok || !mounted) return;
    try {
      await _api.deleteDepartment(_d.id);
      if (!mounted) return;
      _snack('${_d.code} deleted');
      Navigator.of(context).pop();
    } on AppException catch (e) {
      _snack(e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final admins = _admins;
    final hasAccounts = _d.students > 0 || (admins?.isNotEmpty ?? false);

    return Scaffold(
      appBar: AppBar(
        title: Text(_d.code),
        actions: [
          IconButton(
            tooltip: 'Edit department',
            icon: const Icon(LucideIcons.pencil),
            onPressed: _edit,
          ),
        ],
      ),
      body: admins == null && _error != null
          ? ErrorState(message: _error!, onRetry: _load)
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpace.screen,
                  AppSpace.lg,
                  AppSpace.screen,
                  AppSpace.xxl,
                ),
                children: [
                  Text(_d.name, style: AppType.display),
                  if (_d.faculty.isNotEmpty) ...[
                    const SizedBox(height: AppSpace.xxs),
                    Text(_d.faculty, style: AppType.bodySmall),
                  ],

                  const SectionHeader(title: 'Lab admin'),
                  if (admins == null)
                    SkeletonLoader.list(count: 1)
                  else if (admins.isEmpty)
                    const InlineAlert(
                      tone: InlineAlertTone.warning,
                      message:
                          'No lab admin yet. The lab admin adds this '
                          'department\'s courses (semesters 1–8), teachers, '
                          'routine and exams.',
                    )
                  else
                    AppTileGroup(
                      children: [
                        for (final a in admins)
                          AppPersonTile(
                            name: a.name,
                            detail: a.email,
                            trailing: IconButton(
                              tooltip: 'Remove ${a.name}',
                              icon: const Icon(
                                LucideIcons.userMinus,
                                size: AppSizes.iconSmall,
                              ),
                              onPressed: () => _remove(a),
                            ),
                          ),
                      ],
                    ),
                  const SizedBox(height: AppSpace.sm),
                  AppButton(
                    label: admins?.isEmpty ?? true
                        ? 'Assign lab admin'
                        : 'Change lab admin',
                    icon: LucideIcons.userPlus,
                    expand: true,
                    onPressed: admins == null ? null : _assign,
                  ),

                  const SectionHeader(title: 'At a glance'),
                  AppTileGroup(
                    children: [
                      AppKeyValueTile(
                        label: 'Students',
                        value: '${_d.students}',
                      ),
                      AppKeyValueTile(
                        label: 'Teachers',
                        value: '${_d.teachers}',
                      ),
                      AppKeyValueTile(label: 'Courses', value: '${_d.courses}'),
                    ],
                  ),

                  const SectionHeader(title: 'Delete'),
                  if (hasAccounts) ...[
                    const InlineAlert(
                      tone: InlineAlertTone.info,
                      message:
                          'A department with accounts (lab admin or '
                          'students) can\'t be deleted. Remove them first.',
                    ),
                    const SizedBox(height: AppSpace.sm),
                  ],
                  AppButton.danger(
                    label: 'Delete department',
                    icon: LucideIcons.trash2,
                    expand: true,
                    onPressed: hasAccounts ? null : _delete,
                  ),
                ],
              ),
            ),
    );
  }
}

/// Picks an accepted account (not a teacher, not the main admin) from a
/// dropdown. Returns the account, or null when closed.
Future<AppUser?> showAssignLabAdmin(
  BuildContext context, {
  required Department department,
}) async {
  final api = context.read<EduTrackApi>();
  final messenger = ScaffoldMessenger.of(context);
  List<AppUser> accounts;
  try {
    accounts = await api.accounts(status: 'approved');
  } on AppException catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(e.message)));
    return null;
  }
  if (!context.mounted) return null;
  final choices = [
    for (final a in accounts)
      if (a.role != UserRole.teacher &&
          !(a.role == UserRole.admin && a.departmentId == department.id))
        a,
  ]..sort((a, b) => a.name.compareTo(b.name));

  String? pickedId;
  return BottomSheetForm.show<AppUser>(
    context,
    title: 'Lab admin for ${department.code}',
    description: choices.isEmpty
        ? 'No accepted accounts yet. Ask the person to register in the app, '
              'accept them under Accounts, then come back here.'
        : 'Choose an accepted account. They manage ${department.code} after '
              'logging in again.',
    submitLabel: 'Make lab admin',
    fields: [
      AppDropdown<String>(
        label: 'Account',
        hint: choices.isEmpty ? 'No accounts' : 'Choose an account',
        items: [
          for (final a in choices) AppDropdownItem(a.id, _accountLabel(a)),
        ],
        onChanged: choices.isEmpty ? null : (v) => pickedId = v,
        validator: (v) => v == null ? 'Choose an account' : null,
      ),
    ],
    onSubmit: () async => choices.firstWhere((a) => a.id == pickedId),
  );
}

String _accountLabel(AppUser a) {
  final where = a.department?.code;
  final role = switch (a.role) {
    UserRole.admin => 'lab admin${where == null ? '' : ' of $where'}',
    _ => where ?? 'no department',
  };
  return '${a.name} · ${a.email} · $role';
}
