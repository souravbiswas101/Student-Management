import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/feedback.dart';
import '../../../data/models/app_user.dart';
import '../../../data/models/department.dart';
import '../../../data/services/edutrack_api.dart';
import '../../auth/auth_form_header.dart';
import '../../auth/department_picker.dart';

/// Main admin: who runs [department]. Its admins have full control of
/// that department (teachers, syllabus, routine, exams, accounts).
/// Someone who registered on the login page can be made admin by email;
/// or a brand-new admin login can be created. Pops `true` if changed.
class DepartmentAdminsScreen extends StatefulWidget {
  const DepartmentAdminsScreen({super.key, required this.department});

  final Department department;

  @override
  State<DepartmentAdminsScreen> createState() => _DepartmentAdminsScreenState();
}

class _DepartmentAdminsScreenState extends State<DepartmentAdminsScreen> {
  List<AppUser>? _admins;
  String? _error;
  bool _changed = false;

  EduTrackApi get _api => context.read<EduTrackApi>();
  Department get _d => widget.department;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    try {
      final list = await _api.departmentAdmins(_d.id);
      if (!mounted) return;
      setState(() {
        _admins = list;
        _error = null;
      });
    } on AppException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _add() async {
    final added = await showDialog<bool>(
      context: context,
      builder: (_) => _AddAdminDialog(api: _api, department: _d),
    );
    if (added == true) {
      _changed = true;
      _load();
    }
  }

  Future<void> _remove(AppUser u) async {
    final ok = await confirmDialog(
      context,
      title: 'Remove ${u.name} as admin?',
      message:
          '${u.email} stays as a student of ${_d.code} (view only) and '
          'must log in again.',
      confirmLabel: 'Remove',
    );
    if (!ok || !mounted) return;
    final done = await runWithFeedback(
      context,
      () => _api.removeDepartmentAdmin(_d.id, u.id),
      success: '${u.name} is no longer admin',
    );
    if (done) {
      _changed = true;
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final admins = _admins;
    return PopScope<bool>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_changed);
      },
      child: Scaffold(
        appBar: AppBar(title: Text('${_d.code} admins')),
        floatingActionButton: FloatingActionButton.extended(
          key: const Key('add-department-admin'),
          onPressed: _add,
          icon: const Icon(Icons.person_add_alt_1_rounded),
          label: const Text('Add admin'),
        ),
        body: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
            children: [
              Card(
                color: AppColors.primary.withValues(alpha: 0.06),
                child: ListTile(
                  leading: DepartmentBadge(code: _d.code, size: 42),
                  title: Text(
                    _d.name,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: const Text(
                    'An admin runs everything of this department: '
                    'teachers, syllabus, routine, exams and accounts.',
                  ),
                ),
              ),
              const SizedBox(height: 8),
              if (_error != null)
                EmptyState(
                  icon: Icons.cloud_off_rounded,
                  title: _error!,
                  action: FilledButton(
                    onPressed: _load,
                    child: const Text('Retry'),
                  ),
                )
              else if (admins == null)
                const Padding(
                  padding: EdgeInsets.all(40),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (admins.isEmpty)
                const EmptyState(
                  icon: Icons.admin_panel_settings_outlined,
                  title: 'No admin yet',
                  message:
                      'Tap "Add admin". Someone who already registered can '
                      'be made admin with just their email.',
                )
              else
                for (final u in admins)
                  Card(
                    child: ListTile(
                      leading: const CircleAvatar(
                        child: Icon(Icons.admin_panel_settings_rounded),
                      ),
                      title: Text(
                        u.name,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        u.isActive ? u.email : '${u.email} · access off',
                      ),
                      trailing: IconButton(
                        tooltip: 'Remove as admin',
                        icon: const Icon(
                          Icons.person_remove_alt_1_outlined,
                          color: Colors.red,
                        ),
                        onPressed: () => _remove(u),
                      ),
                    ),
                  ),
            ],
          ),
        ),
      ),
    );
  }
}

enum _Mode { registered, newLogin }

class _AddAdminDialog extends StatefulWidget {
  const _AddAdminDialog({required this.api, required this.department});

  final EduTrackApi api;
  final Department department;

  @override
  State<_AddAdminDialog> createState() => _AddAdminDialogState();
}

class _AddAdminDialogState extends State<_AddAdminDialog> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  _Mode _mode = _Mode.registered;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    final isNew = _mode == _Mode.newLogin;
    final ok = await runWithFeedback(
      context,
      () => widget.api.addDepartmentAdmin(
        widget.department.id,
        email: _email.text,
        name: isNew ? _name.text : null,
        password: isNew ? _password.text : null,
      ),
      success:
          'Admin added to ${widget.department.code}. '
          'They log in again to get the admin pages.',
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final isNew = _mode == _Mode.newLogin;
    return AlertDialog(
      title: Text('Admin for ${widget.department.code}'),
      content: Form(
        key: _form,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SegmentedButton<_Mode>(
                segments: const [
                  ButtonSegment(
                    value: _Mode.registered,
                    label: Text('Registered'),
                    icon: Icon(Icons.how_to_reg_outlined),
                  ),
                  ButtonSegment(
                    value: _Mode.newLogin,
                    label: Text('New login'),
                    icon: Icon(Icons.person_add_alt_1_outlined),
                  ),
                ],
                selected: {_mode},
                onSelectionChanged: _busy
                    ? null
                    : (v) => setState(() => _mode = v.first),
              ),
              const SizedBox(height: 12),
              Text(
                isNew
                    ? 'Creates a new admin login for '
                          '${widget.department.name}.'
                    : 'The email of someone who already registered or logged '
                          'in. Their account becomes the admin of '
                          '${widget.department.name}.',
                style: const TextStyle(color: AppColors.textSecondary),
              ),
              const SizedBox(height: 12),
              if (isNew) ...[
                TextFormField(
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  validator: (v) => Validators.required(v, 'Name'),
                  decoration: const InputDecoration(labelText: 'Full name'),
                ),
                const SizedBox(height: 12),
              ],
              TextFormField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                validator: Validators.email,
                decoration: const InputDecoration(labelText: 'Email'),
                onFieldSubmitted: isNew ? null : (_) => _save(),
              ),
              if (isNew) ...[
                const SizedBox(height: 12),
                PasswordField(
                  controller: _password,
                  validator: Validators.password,
                  onSubmitted: (_) => _save(),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _busy ? null : _save,
          child: const Text('Make admin'),
        ),
      ],
    );
  }
}
