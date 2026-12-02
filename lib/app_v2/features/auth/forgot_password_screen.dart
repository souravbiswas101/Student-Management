import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../routes.dart';
import 'auth_controller.dart';
import 'auth_gateway.dart';
import 'auth_scaffold.dart';

class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key, this.initialEmail});

  final String? initialEmail;

  @override
  ConsumerState<ForgotPasswordScreen> createState() =>
      _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _form = GlobalKey<FormState>();
  late final _email = TextEditingController(text: widget.initialEmail);
  bool _busy = false;
  String? _sentTo;
  AuthFailure? _failure;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    if (!(_form.currentState?.validate() ?? false)) return;
    setState(() {
      _busy = true;
      _failure = null;
      _sentTo = null;
    });
    final email = _email.text.trim();
    try {
      await ref.read(authControllerProvider.notifier).sendPasswordReset(email);
      if (mounted) setState(() => _sentTo = email);
    } on AuthFailure catch (e) {
      if (mounted) setState(() => _failure = e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _back() => context.canPop() ? context.pop() : context.go(Routes.login);

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      title: 'Reset password',
      subtitle:
          'Enter your account email. We will send a link to set a new '
          'password. Open the link on this phone.',
      children: [
        Form(
          key: _form,
          child: AppTextField(
            label: 'Email',
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.send,
            autofillHints: const [AutofillHints.email],
            validator: validateEmail,
            onSubmitted: (_) => _send(),
            enabled: !_busy,
          ),
        ),
        if (_sentTo != null) ...[
          const SizedBox(height: AppSpace.md),
          InlineAlert(
            tone: InlineAlertTone.success,
            message:
                'If an account exists for $_sentTo, a reset link is on its '
                'way. It can take a minute; check spam too.',
          ),
        ],
        if (_failure != null) ...[
          const SizedBox(height: AppSpace.md),
          InlineAlert(
            message: _failure!.message,
            tone: _failure!.kind == AuthFailureKind.network
                ? InlineAlertTone.warning
                : InlineAlertTone.danger,
          ),
        ],
        const SizedBox(height: AppSpace.lg),
        AppButton(
          label: _sentTo == null ? 'Send reset link' : 'Send again',
          expand: true,
          loading: _busy,
          onPressed: _send,
        ),
        const SizedBox(height: AppSpace.xs),
        AppButton.tertiary(
          label: 'Back to sign in',
          expand: true,
          onPressed: _busy ? null : _back,
        ),
      ],
    );
  }
}
