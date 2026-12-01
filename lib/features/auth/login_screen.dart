import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/errors/app_exception.dart';
import '../../core/routes/app_routes.dart';
import '../../core/utils/validators.dart';
import '../../core/widgets/feedback.dart';
import '../../data/models/user_role.dart';
import '../../providers/auth_provider.dart';
import 'auth_form_header.dart';
import 'department_picker.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, this.role});

  /// Null = any account; the server decides the role and its home pages.
  final UserRole? role;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final user = await context.read<AuthProvider>().signIn(
        email: _email.text,
        password: _password.text,
        role: widget.role,
      );
      if (!mounted) return;
      Navigator.of(context)
          .pushNamedAndRemoveUntil(AppRoutes.homeFor(user), (_) => false);
    } on AppException catch (e) {
      setState(() => _error = e.message);
    } catch (e) {
      if (mounted) showAppSnack(context, '$e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _google() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final user = await context.read<AuthProvider>().signInWithGoogle(
        role: widget.role,
      );
      if (user == null || !mounted) return; // picker closed
      Navigator.of(context)
          .pushNamedAndRemoveUntil(AppRoutes.homeFor(user), (_) => false);
    } on AppException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) showAppSnack(context, '$e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _changeDepartment() async {
    final auth = context.read<AuthProvider>();
    final d = await pickDepartment(
      context,
      auth.departments,
      selected: auth.selectedDepartment,
    );
    if (d != null) {
      await auth.selectDepartment(d);
      if (mounted) setState(() => _error = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final role = widget.role;
    final auth = context.watch<AuthProvider>();
    final dept = auth.selectedDepartment;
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
                    AuthFormHeader(
                      title: role == null ? 'Login' : '${role.label} Login',
                      subtitle:
                          role?.description ??
                          'Admin, teacher or student — your pages open '
                              'after login.',
                    ),
                    if (dept != null) ...[
                      Card(
                        margin: EdgeInsets.zero,
                        child: ListTile(
                          leading: DepartmentBadge(code: dept.code, size: 40),
                          title: Text(
                            dept.name,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: role == UserRole.student
                              ? null
                              : const Text(
                                  'Main admin can log in from any department',
                                ),
                          trailing: auth.departments.length > 1
                              ? TextButton(
                                  onPressed: _busy ? null : _changeDepartment,
                                  child: const Text('Change'),
                                )
                              : null,
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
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
                      onSubmitted: (_) => _submit(),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.errorContainer,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.error_outline,
                              color: Theme.of(context).colorScheme.error,
                            ),
                            const SizedBox(width: 8),
                            Expanded(child: Text(_error!)),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 22),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: role?.color,
                      ),
                      onPressed: _busy ? null : _submit,
                      child: _busy
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.4,
                                color: Colors.white,
                              ),
                            )
                          : const Text('Login'),
                    ),
                    const SizedBox(height: 14),
                    const Row(
                      children: [
                        Expanded(child: Divider()),
                        Padding(
                          padding: EdgeInsets.symmetric(horizontal: 10),
                          child: Text('or'),
                        ),
                        Expanded(child: Divider()),
                      ],
                    ),
                    const SizedBox(height: 14),
                    OutlinedButton.icon(
                      key: const Key('google-login'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                      ),
                      onPressed: _busy ? null : _google,
                      icon: const _GoogleMark(),
                      label: const Text('Continue with Google'),
                    ),
                    if (role == UserRole.student) ...[
                      const SizedBox(height: 6),
                      const Text(
                        'New student? Google makes your account in the '
                        'department above.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12.5),
                      ),
                    ],
                    if (role == null || role == UserRole.student) ...[
                      const SizedBox(height: 10),
                      TextButton(
                        onPressed: () =>
                            Navigator.of(context).pushNamed(AppRoutes.register),
                        child: const Text('New student? Create an account'),
                      ),
                    ],
                    if (role == null || role == UserRole.teacher) ...[
                      const SizedBox(height: 14),
                      const Text(
                        'Teachers: your login is created by the admin. '
                        'Contact the admin if you can\'t log in.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12.5),
                      ),
                    ],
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

/// A simple "G" so the button reads as Google without an image asset.
class _GoogleMark extends StatelessWidget {
  const _GoogleMark();

  @override
  Widget build(BuildContext context) => const Text(
    'G',
    style: TextStyle(
      fontSize: 20,
      fontWeight: FontWeight.w800,
      color: Color(0xFF4285F4),
    ),
  );
}
