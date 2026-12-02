import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/routes/app_routes.dart';
import '../../core/widgets/feedback.dart';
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
  final ok = await confirmDialog(
    context,
    title: 'Log out?',
    message: 'You will need your email and password to log in again.',
    confirmLabel: 'Log out',
    destructive: false,
  );
  if (!ok || !context.mounted) return;
  await context.read<AuthProvider>().logout();
}
