import 'dart:async';

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/routes/app_routes.dart';
import '../../core/theme/theme.dart';
import '../../core/widgets/widgets.dart';
import '../../providers/auth_provider.dart';
import 'auth_guard.dart';

/// A self-registered account waits here until the main admin accepts it.
/// It checks again every 30 seconds, when the app comes back to the
/// front, and on pull-down.
class PendingApprovalScreen extends StatefulWidget {
  const PendingApprovalScreen({super.key});

  static const checkEvery = Duration(seconds: 30);

  @override
  State<PendingApprovalScreen> createState() => _PendingApprovalScreenState();
}

class _PendingApprovalScreenState extends State<PendingApprovalScreen> {
  Timer? _timer;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(PendingApprovalScreen.checkEvery, (_) => _check());
    _lifecycle = AppLifecycleListener(onResume: _check);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    final auth = context.read<AuthProvider>();
    await auth.reloadUser();
    final user = auth.currentUser;
    if (!mounted || user == null || !user.isApproved) return;
    await Navigator.of(context)
        .pushNamedAndRemoveUntil(AppRoutes.homeFor(user), (_) => false);
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().currentUser;
    if (user == null) {
      // Logged out: back to the start page.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!context.mounted) return;
        Navigator.of(
          context,
        ).pushNamedAndRemoveUntil(AppRoutes.roleSelect, (_) => false);
      });
    }
    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _check,
          child: ListView(
            padding: const EdgeInsets.all(AppSpace.lg),
            children: [
              const SizedBox(height: AppSpace.xxl),
              const Center(child: StateIcon(icon: LucideIcons.hourglass)),
              const SizedBox(height: AppSpace.md),
              const Text(
                'Waiting for approval',
                textAlign: TextAlign.center,
                style: AppType.display,
              ),
              const SizedBox(height: AppSpace.xs),
              Text(
                'Your account${user == null ? '' : ' (${user.email})'} was '
                'created. The university\'s main admin checks new accounts '
                'before they can be used. This page opens the app by itself '
                'once you are accepted.',
                textAlign: TextAlign.center,
                style: AppType.bodySmall,
              ),
              const SizedBox(height: AppSpace.xl),
              AppButton.secondary(
                label: 'Log out',
                icon: LucideIcons.logOut,
                expand: true,
                onPressed: () => confirmLogout(context),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
