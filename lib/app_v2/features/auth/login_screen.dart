import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../routes.dart';
import 'auth_controller.dart';
import 'auth_gateway.dart';
import 'auth_scaffold.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  AuthFailure? _failure;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    if (!(_form.currentState?.validate() ?? false)) return;
    setState(() {
      _busy = true;
      _failure = null;
    });
    try {
      await ref
          .read(authControllerProvider.notifier)
          .signIn(email: _email.text, password: _password.text);
      TextInput.finishAutofillContext();
      // The router moves on to the right app shell.
    } on AuthFailure catch (e) {
      if (mounted) setState(() => _failure = e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    // A reason from before this screen (inactive account at start-up...).
    final carried = auth is SignedOut ? auth.message : null;
    final message = _failure?.message ?? carried;
    final isNetwork = _failure?.kind == AuthFailureKind.network;

    return AuthScaffold(
      subtitle: 'Sign in with your university email.',
      children: [
        Form(
          key: _form,
          child: AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppTextField(
                  label: 'Email',
                  controller: _email,
                  hint: 'name@university.edu',
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.email],
                  validator: validateEmail,
                  enabled: !_busy,
                ),
                const SizedBox(height: AppSpace.md),
                AppTextField(
                  label: 'Password',
                  controller: _password,
                  obscure: true,
                  textInputAction: TextInputAction.done,
                  autofillHints: const [AutofillHints.password],
                  validator: (v) =>
                      (v == null || v.isEmpty) ? 'Enter your password' : null,
                  onSubmitted: (_) => _submit(),
                  enabled: !_busy,
                ),
              ],
            ),
          ),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: AppButton.tertiary(
            label: 'Forgot password?',
            onPressed: _busy
                ? null
                : () => context.push(
                    Routes.forgotPassword,
                    extra: _email.text.trim(),
                  ),
          ),
        ),
        if (message != null) ...[
          const SizedBox(height: AppSpace.xs),
          InlineAlert(
            message: message,
            tone: isNetwork ? InlineAlertTone.warning : InlineAlertTone.danger,
          ),
        ],
        const SizedBox(height: AppSpace.lg),
        AppButton(
          label: 'Sign in',
          expand: true,
          loading: _busy,
          onPressed: _submit,
        ),
      ],
    );
  }
}
