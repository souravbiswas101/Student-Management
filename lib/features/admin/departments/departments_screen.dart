import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/routes/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/feedback.dart';
import '../../../data/models/department.dart';
import '../../../data/models/user_role.dart';
import '../../../data/services/edutrack_api.dart';
import '../../../providers/auth_provider.dart';
import '../../auth/auth_form_header.dart';
import '../../auth/auth_guard.dart';
import '../../auth/department_picker.dart';
import '../upload/csv_upload_screen.dart';
import '../../explore/explore_button.dart';

/// Main admin home: every department of the university.
///
/// Add departments one by one or upload a list (any file), give each
/// department its admin, and open a department to manage its syllabus,
/// teachers, routine and exams exactly like that department's admin.
class DepartmentsScreen extends StatefulWidget {
  const DepartmentsScreen({super.key});

  @override
  State<DepartmentsScreen> createState() => _DepartmentsScreenState();
}

class _DepartmentsScreenState extends State<DepartmentsScreen> {
  List<Department>? _items;
  String? _error;
  String _query = '';

  EduTrackApi get _api => context.read<EduTrackApi>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final auth = context.read<AuthProvider>();
    // The list itself always comes from the main admin's own view.
    if (auth.actingDepartment != null) await auth.leaveDepartment();
    try {
      final items = await _api.departments();
      if (!mounted) return;
      setState(() {
        _items = items;
        _error = null;
      });
      auth.refreshStatus();
    } on AppException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _open(Department d) async {
    await context.read<AuthProvider>().enterDepartment(d);
    if (!mounted) return;
    await Navigator.of(context).pushNamed(AppRoutes.adminHome);
    if (mounted) _load();
  }

  Future<void> _edit([Department? d]) async {
    if (await showDepartmentEditor(context, existing: d, others: _items)) {
      _load();
    }
  }

  Future<void> _addAdmin(Department d) async {
    if (await showAddDepartmentAdmin(context, d)) _load();
  }

  Future<void> _delete(Department d) async {
    if (await deleteDepartmentWithConfirm(context, d)) _load();
  }

  Future<void> _uploadList() async {
    await CsvUploadScreen.open(context, UploadKind.departments);
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    return AuthGuard(
      role: UserRole.admin,
      builder: (context, user) {
        final items = (_items ?? const <Department>[])
            .where((d) => d.matches(_query))
            .toList();
        final noAdmin = (_items ?? const []).where((d) => !d.hasAdmin).length;
        return Scaffold(
          appBar: AppBar(
            title: const Text('Departments'),
            actions: [
              const ExploreButton(),
              IconButton(
                tooltip: 'Upload department list',
                icon: const Icon(Icons.upload_file_rounded),
                onPressed: _uploadList,
              ),
              IconButton(
                tooltip: 'Refresh',
                icon: const Icon(Icons.refresh_rounded),
                onPressed: _load,
              ),
              IconButton(
                tooltip: 'Log out',
                icon: const Icon(Icons.logout_rounded),
                onPressed: () => confirmLogout(context),
              ),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => _edit(),
            icon: const Icon(Icons.add_business_rounded),
            label: const Text('Add department'),
          ),
          body: RefreshIndicator(
            onRefresh: _load,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
              children: [
                Text(
                  'Hello, ${user.name.split(' ').first} 👋',
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  _items == null
                      ? 'Main admin'
                      : 'Main admin · ${_items!.length} department(s)'
                            '${noAdmin > 0 ? ' · $noAdmin without admin' : ''}',
                  style: const TextStyle(color: AppColors.textSecondary),
                ),
                const SizedBox(height: 14),
                TextField(
                  onChanged: (v) => setState(() => _query = v),
                  decoration: const InputDecoration(
                    hintText: 'Search department, code or faculty',
                    prefixIcon: Icon(Icons.search_rounded),
                  ),
                ),
                const SizedBox(height: 8),
                if (_error != null)
                  Card(
                    color: Theme.of(context).colorScheme.errorContainer,
                    child: ListTile(
                      leading: const Icon(Icons.cloud_off_rounded),
                      title: Text(_error!),
                      trailing: TextButton(
                        onPressed: _load,
                        child: const Text('Retry'),
                      ),
                    ),
                  )
                else if (_items == null)
                  const Padding(
                    padding: EdgeInsets.all(40),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (items.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: Text('No department found')),
                  ),
                for (final d in items)
                  _DepartmentTile(
                    department: d,
                    isHome: d.id == user.departmentId,
                    onOpen: () => _open(d),
                    onEdit: () => _edit(d),
                    onAddAdmin: () => _addAdmin(d),
                    onDelete: () => _delete(d),
                  ),
                if (_items != null && _items!.length < 3) ...[
                  const SizedBox(height: 12),
                  const _HowToCard(),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

// ---------- Used here and on the search / department pages ----------

/// Add (no [existing]) or edit a department. True when saved. [others]
/// only suggests faculty names already in use.
Future<bool> showDepartmentEditor(
  BuildContext context, {
  Department? existing,
  List<Department>? others,
}) async {
  final saved = await showDialog<bool>(
    context: context,
    builder: (_) => _DepartmentDialog(
      api: context.read<EduTrackApi>(),
      existing: existing,
      faculties: {
        for (final x in others ?? const <Department>[])
          if (x.faculty.isNotEmpty) x.faculty,
      }.toList()..sort(),
    ),
  );
  if (saved == true && context.mounted) {
    context.read<AuthProvider>().refreshStatus();
  }
  return saved == true;
}

/// Gives [department] its admin login. True when added.
Future<bool> showAddDepartmentAdmin(
  BuildContext context,
  Department department,
) async {
  final saved = await showDialog<bool>(
    context: context,
    builder: (_) =>
        _AdminDialog(api: context.read<EduTrackApi>(), department: department),
  );
  return saved == true;
}

/// Asks first, then deletes. True when deleted.
Future<bool> deleteDepartmentWithConfirm(
  BuildContext context,
  Department d,
) async {
  final ok = await confirmDialog(
    context,
    title: 'Delete ${d.code}?',
    message:
        '${d.name} and its syllabus, teachers, routine and exams will be '
        'deleted. A department that still has accounts can\'t be deleted.',
  );
  if (!ok || !context.mounted) return false;
  final api = context.read<EduTrackApi>();
  final auth = context.read<AuthProvider>();
  final done = await runWithFeedback(
    context,
    () => api.deleteDepartment(d.id),
    success: '${d.code} deleted',
  );
  if (done) auth.refreshStatus();
  return done;
}

class _DepartmentTile extends StatelessWidget {
  const _DepartmentTile({
    required this.department,
    required this.isHome,
    required this.onOpen,
    required this.onEdit,
    required this.onAddAdmin,
    required this.onDelete,
  });

  final Department department;
  final bool isHome;
  final VoidCallback onOpen;
  final VoidCallback onEdit;
  final VoidCallback onAddAdmin;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final d = department;
    Widget chip(IconData icon, String text, {Color? color}) => Padding(
      padding: const EdgeInsets.only(right: 10, top: 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: color ?? AppColors.textSecondary),
          const SizedBox(width: 3),
          Text(
            text,
            style: TextStyle(
              fontSize: 12.5,
              color: color ?? AppColors.textSecondary,
              fontWeight: color != null ? FontWeight.w700 : null,
            ),
          ),
        ],
      ),
    );

    return Card(
      clipBehavior: Clip.antiAlias,
      margin: const EdgeInsets.only(top: 10),
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DepartmentBadge(code: d.code, size: 48),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      d.name,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15.5,
                      ),
                    ),
                    if (d.faculty.isNotEmpty || isHome)
                      Text(
                        [
                          if (d.faculty.isNotEmpty) d.faculty,
                          if (isHome) 'your department',
                        ].join(' · '),
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 12.5,
                        ),
                      ),
                    Wrap(
                      children: [
                        if (!d.hasAdmin)
                          chip(
                            Icons.warning_amber_rounded,
                            'No admin',
                            color: AppColors.accent,
                          ),
                        chip(Icons.menu_book_outlined, '${d.courses} courses'),
                        chip(
                          Icons.co_present_outlined,
                          '${d.teachers} teachers',
                        ),
                        chip(
                          Icons.calendar_month_outlined,
                          '${d.classes} classes',
                        ),
                        chip(Icons.school_outlined, '${d.students} students'),
                      ],
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                onSelected: (v) => switch (v) {
                  'open' => onOpen(),
                  'admin' => onAddAdmin(),
                  'edit' => onEdit(),
                  _ => onDelete(),
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(
                    value: 'open',
                    child: ListTile(
                      leading: Icon(Icons.login_rounded),
                      title: Text('Open & manage'),
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'admin',
                    child: ListTile(
                      leading: Icon(Icons.person_add_alt_1_rounded),
                      title: Text('Add department admin'),
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'edit',
                    child: ListTile(
                      leading: Icon(Icons.edit_outlined),
                      title: Text('Edit name / code'),
                    ),
                  ),
                  if (!isHome)
                    const PopupMenuItem(
                      value: 'delete',
                      child: ListTile(
                        leading: Icon(Icons.delete_outline_rounded),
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
  }
}

class _HowToCard extends StatelessWidget {
  const _HowToCard();

  @override
  Widget build(BuildContext context) {
    return const Card(
      child: Padding(
        padding: EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Adding the other departments',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
            SizedBox(height: 6),
            Text(
              '1. Tap "Add department", or upload a list of all departments '
              '(Excel, Word, PDF, CSV or text) with the ⬆ button.\n'
              '2. Open the department → Syllabus → ⬆ to upload its syllabus '
              'file.\n'
              '3. "Add department admin" so that department can manage its '
              'own teachers, routine and exams.\n'
              'Teachers and students choose their department when they log in.',
              style: TextStyle(color: AppColors.textSecondary, height: 1.4),
            ),
          ],
        ),
      ),
    );
  }
}

class _DepartmentDialog extends StatefulWidget {
  const _DepartmentDialog({
    required this.api,
    required this.existing,
    required this.faculties,
  });

  final EduTrackApi api;
  final Department? existing;
  final List<String> faculties;

  @override
  State<_DepartmentDialog> createState() => _DepartmentDialogState();
}

class _DepartmentDialogState extends State<_DepartmentDialog> {
  final _form = GlobalKey<FormState>();
  late final _code = TextEditingController(text: widget.existing?.code);
  late final _name = TextEditingController(text: widget.existing?.name);
  late final _faculty = TextEditingController(text: widget.existing?.faculty);
  bool _busy = false;

  @override
  void dispose() {
    _code.dispose();
    _name.dispose();
    _faculty.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    final ok = await runWithFeedback(
      context,
      () => widget.api.saveDepartment(
        id: widget.existing?.id,
        code: _code.text,
        name: _name.text,
        faculty: _faculty.text,
      ),
      success: widget.existing == null ? 'Department added' : 'Saved',
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        widget.existing == null ? 'Add department' : 'Edit department',
      ),
      content: Form(
        key: _form,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _name,
                autofocus: widget.existing == null,
                textCapitalization: TextCapitalization.words,
                validator: (v) => Validators.required(v, 'Name'),
                decoration: const InputDecoration(
                  labelText: 'Name',
                  hintText: 'Department of Physics',
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _code,
                textCapitalization: TextCapitalization.characters,
                validator: (v) => Validators.required(v, 'Code'),
                decoration: const InputDecoration(
                  labelText: 'Short code',
                  hintText: 'PHY',
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _faculty,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(
                  labelText: 'Faculty (optional)',
                  hintText: 'Faculty of Science',
                  suffixIcon: widget.faculties.isEmpty
                      ? null
                      : PopupMenuButton<String>(
                          tooltip: 'Choose a faculty',
                          icon: const Icon(Icons.arrow_drop_down_rounded),
                          onSelected: (f) => _faculty.text = f,
                          itemBuilder: (_) => [
                            for (final f in widget.faculties)
                              PopupMenuItem(value: f, child: Text(f)),
                          ],
                        ),
                ),
              ),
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
          child: const Text('Save'),
        ),
      ],
    );
  }
}

class _AdminDialog extends StatefulWidget {
  const _AdminDialog({required this.api, required this.department});

  final EduTrackApi api;
  final Department department;

  @override
  State<_AdminDialog> createState() => _AdminDialogState();
}

class _AdminDialogState extends State<_AdminDialog> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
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
    final ok = await runWithFeedback(
      context,
      () => widget.api.addDepartmentAdmin(
        widget.department.id,
        name: _name.text,
        email: _email.text,
        password: _password.text,
      ),
      success: 'Admin added to ${widget.department.code}',
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Admin for ${widget.department.code}'),
      content: Form(
        key: _form,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'This person will log in as Admin from '
                '${widget.department.name} and manage only that department.',
                style: const TextStyle(color: AppColors.textSecondary),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _name,
                textCapitalization: TextCapitalization.words,
                validator: (v) => Validators.required(v, 'Name'),
                decoration: const InputDecoration(labelText: 'Full name'),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                validator: Validators.email,
                decoration: const InputDecoration(labelText: 'Email'),
              ),
              const SizedBox(height: 12),
              PasswordField(
                controller: _password,
                validator: Validators.password,
                onSubmitted: (_) => _save(),
              ),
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
          child: const Text('Add admin'),
        ),
      ],
    );
  }
}
