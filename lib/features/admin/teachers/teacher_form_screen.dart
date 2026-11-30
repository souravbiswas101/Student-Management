import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/utils/validators.dart';
import '../../../core/widgets/feedback.dart';
import '../../../data/models/teacher.dart';
import '../../../providers/admin_actions.dart';
import '../../../providers/user_provider.dart';
import '../../auth/auth_form_header.dart';

/// Admin: add or edit a teacher, including their login & access.
class TeacherFormScreen extends StatefulWidget {
  const TeacherFormScreen({super.key, this.existing});

  final Teacher? existing;

  @override
  State<TeacherFormScreen> createState() => _TeacherFormScreenState();
}

class _TeacherFormScreenState extends State<TeacherFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.existing?.name);
  late final _email = TextEditingController(text: widget.existing?.email);
  late final _designation = TextEditingController(
    text: widget.existing?.designation ?? 'Lecturer',
  );
  late final _phone = TextEditingController(text: widget.existing?.phone);
  final _password = TextEditingController();
  late bool _hasAccess;
  bool _busy = false;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final account = widget.existing == null
        ? null
        : context.read<UserProvider>().byTeacherId(widget.existing!.id);
    _hasAccess = account?.isActive ?? true;
  }

  @override
  void dispose() {
    for (final c in [_name, _email, _designation, _phone, _password]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _busy = true);
    final ok = await runWithFeedback(
      context,
      () => context.read<AdminActions>().saveTeacher(
        existing: widget.existing,
        name: _name.text,
        email: _email.text,
        designation: _designation.text,
        phone: _phone.text,
        password: _password.text,
        hasAccess: _hasAccess,
      ),
      success: _isEdit ? 'Teacher updated' : 'Teacher added',
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final hasAccount =
        _isEdit &&
        context.watch<UserProvider>().byTeacherId(widget.existing!.id) != null;

    return Scaffold(
      appBar: AppBar(title: Text(_isEdit ? 'Edit teacher' : 'Add teacher')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _section('Profile'),
            TextFormField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              validator: (v) => Validators.required(v, 'Name'),
              decoration: const InputDecoration(
                labelText: 'Full name',
                prefixIcon: Icon(Icons.person_outline_rounded),
              ),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _designation,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Designation',
                prefixIcon: Icon(Icons.badge_outlined),
              ),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Phone (optional)',
                prefixIcon: Icon(Icons.phone_outlined),
              ),
            ),
            const SizedBox(height: 22),
            _section('Login & access'),
            TextFormField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              validator: Validators.email,
              decoration: const InputDecoration(
                labelText: 'Login email',
                prefixIcon: Icon(Icons.email_outlined),
              ),
            ),
            const SizedBox(height: 14),
            PasswordField(
              controller: _password,
              label: hasAccount ? 'New password (optional)' : 'Login password',
              validator: (v) => Validators.password(v, optional: hasAccount),
            ),
            if (hasAccount)
              const Padding(
                padding: EdgeInsets.only(top: 6, left: 4),
                child: Text(
                  'Leave empty to keep the current password.',
                  style: TextStyle(fontSize: 12.5),
                ),
              ),
            const SizedBox(height: 10),
            Card(
              child: SwitchListTile(
                value: _hasAccess,
                onChanged: (v) => setState(() => _hasAccess = v),
                secondary: Icon(
                  _hasAccess ? Icons.lock_open_rounded : Icons.lock_rounded,
                ),
                title: const Text('Allow login (access)'),
                subtitle: Text(
                  _hasAccess
                      ? 'Teacher can log in and see their classes'
                      : 'Teacher cannot log in',
                ),
              ),
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: _busy ? null : _save,
              icon: const Icon(Icons.save_outlined),
              label: Text(_isEdit ? 'Save changes' : 'Add teacher'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _section(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 10, left: 4),
    child: Text(
      text,
      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
    ),
  );
}
