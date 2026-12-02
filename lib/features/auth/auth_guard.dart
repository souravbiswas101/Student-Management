import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/routes/app_routes.dart';
import '../../core/theme/theme.dart';
import '../../core/widgets/widgets.dart';
import '../../data/models/app_user.dart';
import '../../data/models/user_role.dart';
import '../../providers/auth_provider.dart';

/// Only shows [builder] if the logged-in user has [role].
/// If Admin removes their access, they are sent back to the start screen.
class AuthGuard extends StatelessWidget {
  const AuthGuard({
    super.key,
    required this.role,
    required this.builder,
    this.superOnly = false,
  });

  final UserRole role;

  /// The main admin's own pages. The main admin sees nothing else, and
  /// nobody else sees these.
  final bool superOnly;
  final Widget Function(BuildContext context, AppUser user) builder;

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final user = auth.currentUser;
    // Signed in, but this page is not theirs (main admin in a department
    // page, waiting account, ...): their own home instead.
    if (user != null &&
        (!user.isApproved || user.isSuper != superOnly) &&
        user.role == role) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!context.mounted) return;
        Navigator.of(context)
            .pushNamedAndRemoveUntil(AppRoutes.homeFor(user), (_) => false);
      });
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (user == null || user.role != role) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!context.mounted) return;
        final msg = auth.takeKickedOutMessage();
        final messenger = ScaffoldMessenger.of(context);
        Navigator.of(context)
            .pushNamedAndRemoveUntil(AppRoutes.roleSelect, (_) => false);
        if (msg != null) {
          messenger.showSnackBar(SnackBar(content: Text(msg)));
        }
      });
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return builder(context, user);
  }
}

/// Logout with confirmation.
Future<void> confirmLogout(BuildContext context) async {
  final ok = await ConfirmDialog.show(
    context,
    title: 'Log out?',
    message: 'You will need your email and password to log in again.',
    confirmLabel: 'Log out',
  );
  if (!ok || !context.mounted) return;
  await context.read<AuthProvider>().logout();
}

/// The app bar's logout: a small outlined button (icon + "Log out"),
/// the same on every screen.
class LogoutButton extends StatelessWidget {
  const LogoutButton({super.key, this.onPressed});

  /// Default: ask, then log out.
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: AppSpace.xxs, right: AppSpace.sm),
      child: Center(
        child: Tooltip(
          message: 'Log out',
          child: OutlinedButton.icon(
            onPressed: onPressed ?? () => confirmLogout(context),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppPalette.text,
              backgroundColor: AppPalette.surface,
              side: const BorderSide(color: AppPalette.borderStrong),
              shape: const RoundedRectangleBorder(borderRadius: AppRadius.card),
              // Looks compact (36px) but keeps a 48px touch area.
              minimumSize: const Size(0, 36),
              tapTargetSize: MaterialTapTargetSize.padded,
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm),
              textStyle: AppType.label.copyWith(fontWeight: FontWeight.w600),
            ),
            icon: const Icon(
              LucideIcons.logOut,
              size: AppSizes.iconSmall,
              color: AppPalette.danger,
            ),
            label: const Text('Log out'),
          ),
        ),
      ),
    );
  }
}
