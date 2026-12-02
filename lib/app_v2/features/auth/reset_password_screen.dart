import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import 'auth_controller.dart';
import 'auth_gateway.dart';
import 'auth_scaffold.dart';

/// Opened by the password-reset email link.
class ResetPasswordScreen extends ConsumerStatefulWidget {
  const ResetPasswordScreen({super.key});

  @override
  ConsumerState<ResetPasswordScreen> createState() =>
      _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends ConsumerState<ResetPasswordScreen> {
  static const minLength = 8;

  final _form = GlobalKey<FormState>();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    if (!(_form.currentState?.validate() ?? false)) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(authControllerProvider.notifier)
          .completePasswordReset(_password.text);
    } on AuthFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      title: 'Set a new password',
      subtitle: 'Use at least $minLength characters.',
      children: [
        Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppTextField(
                label: 'New password',
                controller: _password,
                obscure: true,
                autofillHints: const [AutofillHints.newPassword],
                textInputAction: TextInputAction.next,
                validator: (v) => (v ?? '').length < minLength
                    ? 'Use at least $minLength characters'
                    : null,
                enabled: !_busy,
              ),
              const SizedBox(height: AppSpace.md),
              AppTextField(
                label: 'Confirm new password',
                controller: _confirm,
                obscure: true,
                textInputAction: TextInputAction.done,
                validator: (v) =>
                    v != _password.text ? 'Passwords do not match' : null,
                onSubmitted: (_) => _save(),
                enabled: !_busy,
              ),
            ],
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: AppSpace.md),
          InlineAlert(message: _error!),
        ],
        const SizedBox(height: AppSpace.lg),
        AppButton(
          label: 'Save password',
          expand: true,
          loading: _busy,
          onPressed: _save,
        ),
        const SizedBox(height: AppSpace.xs),
        AppButton.tertiary(
          label: 'Cancel',
          expand: true,
          onPressed: _busy
              ? null
              : () => ref.read(authControllerProvider.notifier).signOut(),
        ),
      ],
    );
  }
}
