import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/errors/app_exception.dart';
import '../../core/routes/app_routes.dart';
import '../../core/utils/validators.dart';
import '../../core/widgets/feedback.dart';
import '../../data/models/user_role.dart';
import '../../data/models/department.dart';
import '../../providers/auth_provider.dart';
import 'auth_form_header.dart';
import 'department_picker.dart';

/// Anyone creates their own (read-only) account; the department is
/// optional. Admin can turn the account off later.
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  Department? _department;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_name, _email, _password, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _busy = true);
    final ok = await runWithFeedback(
      context,
      () => context.read<AuthProvider>().registerStudent(
        name: _name.text,
        email: _email.text,
        password: _password.text,
        departmentId: _department?.id,
      ),
      success: 'Welcome! Your account is ready.',
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      final user = context.read<AuthProvider>().currentUser!;
      Navigator.of(context)
          .pushNamedAndRemoveUntil(AppRoutes.homeFor(user), (_) => false);
    }
  }

  Future<void> _google() async {
    final auth = context.read<AuthProvider>();
    setState(() => _busy = true);
    try {
      final user = await auth.signInWithGoogle(
        role: UserRole.student,
        department: _department,
      );
      if (user == null || !mounted) return; // picker closed
      Navigator.of(context)
          .pushNamedAndRemoveUntil(AppRoutes.homeFor(user), (_) => false);
    } catch (e) {
      if (mounted) {
        showAppSnack(
          context,
          e is AppException ? e.message : '$e',
          error: true,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final departments = auth.departments;
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const AuthFormHeader(
                      title: 'Create an account',
                      subtitle:
                          'Search every department, its classes and exams.',
                    ),
                    if (departments.isNotEmpty) ...[
                      DepartmentPickerField(
                        departments: departments,
                        value: _department,
                        label: 'Department (optional)',
                        required: false,
                        onChanged: (v) => setState(() => _department = v),
                      ),
                      const SizedBox(height: 14),
                    ],
                    TextFormField(
                      controller: _name,
                      textInputAction: TextInputAction.next,
                      textCapitalization: TextCapitalization.words,
                      validator: (v) => Validators.required(v, 'Name'),
                      decoration: const InputDecoration(
                        labelText: 'Full name',
                        prefixIcon: Icon(Icons.person_outline_rounded),
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _email,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      validator: Validators.email,
                      decoration: const InputDecoration(
                        labelText: 'Email',
                        prefixIcon: Icon(Icons.email_outlined),
                      ),
                    ),
                    const SizedBox(height: 14),
                    PasswordField(
                      controller: _password,
                      validator: Validators.password,
                      textInputAction: TextInputAction.next,
                    ),
                    const SizedBox(height: 14),
                    PasswordField(
                      controller: _confirm,
                      label: 'Confirm password',
                      validator: (v) =>
                          v != _password.text ? 'Passwords do not match' : null,
                      onSubmitted: (_) => _submit(),
                    ),
                    const SizedBox(height: 24),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: UserRole.student.color,
                      ),
                      onPressed: _busy ? null : _submit,
                      child: const Text('Create account'),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      key: const Key('google-register'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                      ),
                      onPressed: _busy ? null : _google,
                      child: const Text('Sign up with Google'),
                    ),
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () =>
                                Navigator.of(context)
                                    .pushReplacementNamed(AppRoutes.login),
                      child: const Text('Already have an account? Login'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
