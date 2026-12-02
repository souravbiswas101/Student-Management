import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/constants/app_constants.dart';
import '../../core/routes/app_routes.dart';
import '../../core/theme/theme.dart';
import '../../core/widgets/widgets.dart';
import '../../core/widgets/app_logo.dart';
import '../../providers/auth_provider.dart';

/// Entry screen: only Login or Register (no department here — the
/// account's department comes from the server; the main admin manages
/// all departments after login). The account's role (admin / teacher /
/// student) comes from the server after login and opens its own pages.
class RoleSelectScreen extends StatelessWidget {
  const RoleSelectScreen({super.key});

  void _open(BuildContext context, String route) =>
      Navigator.of(context).pushNamed(route);

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          // Centred on the screen; scrolls only when it doesn't fit
          // (small phones, large text).
          builder: (context, box) => SingleChildScrollView(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpace.lg,
              vertical: AppSpace.xl,
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: box.maxHeight - AppSpace.xl * 2,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 400),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Center(child: AppLogo(size: 96)),
                      const SizedBox(height: AppSpace.lg),
                      const Text(
                        'Welcome to ${AppConstants.appName}',
                        textAlign: TextAlign.center,
                        style: AppType.display,
                      ),
                      const SizedBox(height: AppSpace.xs),
                      const Text(
                        'Class routine, syllabus and exams of your '
                        'department, in one place.',
                        textAlign: TextAlign.center,
                        style: AppType.bodySmall,
                      ),
                      const SizedBox(height: AppSpace.xl),
                      if (auth.serverError != null) ...[
                        InlineAlert(message: auth.serverError!),
                        const SizedBox(height: AppSpace.xs),
                        AppButton.tertiary(
                          label: 'Try again',
                          icon: LucideIcons.refreshCw,
                          onPressed: auth.refreshStatus,
                        ),
                        const SizedBox(height: AppSpace.md),
                      ],
                      AppButton(
                        key: const Key('open-login'),
                        label: 'Login',
                        icon: LucideIcons.logIn,
                        expand: true,
                        onPressed: () => _open(context, AppRoutes.login),
                      ),
                      const SizedBox(height: AppSpace.sm),
                      AppButton.secondary(
                        key: const Key('open-register'),
                        label: 'Register',
                        icon: LucideIcons.userPlus,
                        expand: true,
                        onPressed: () => _open(context, AppRoutes.register),
                      ),
                      const SizedBox(height: AppSpace.md),
                      const Text(
                        'Register is for students. Teachers and admins get '
                        'their login from the admin.',
                        textAlign: TextAlign.center,
                        style: AppType.caption,
                      ),
                      if (auth.needsSetup) ...[
                        const SizedBox(height: AppSpace.md),
                        AppButton.tertiary(
                          label: 'First time? Set up the main admin',
                          onPressed: () =>
                              Navigator.of(context).pushNamed(AppRoutes.setup),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
