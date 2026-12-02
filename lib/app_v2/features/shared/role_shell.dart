import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../auth/auth_controller.dart';
import 'app_bottom_nav.dart';

export 'app_bottom_nav.dart' show BottomNavItem;

/// Frame shared by the three role shells: the tab content plus the custom
/// bottom bar. Each tab keeps its own navigation stack (StatefulShellRoute);
/// tapping the active tab again returns it to its first screen.
class RoleShell extends ConsumerWidget {
  const RoleShell({super.key, required this.shell, required this.items});

  final StatefulNavigationShell shell;
  final List<BottomNavItem> items;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    final offline = auth is SignedIn && auth.offline;
    return Scaffold(
      body: Column(
        children: [
          if (offline)
            const SafeArea(
              bottom: false,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  AppSpace.md,
                  AppSpace.xs,
                  AppSpace.md,
                  0,
                ),
                child: InlineAlert(
                  tone: InlineAlertTone.warning,
                  message: 'You are offline. Showing saved information.',
                ),
              ),
            ),
          Expanded(child: shell),
        ],
      ),
      bottomNavigationBar: AppBottomNav(
        items: items,
        currentIndex: shell.currentIndex,
        onSelect: (i) =>
            shell.goBranch(i, initialLocation: i == shell.currentIndex),
      ),
    );
  }
}

/// Stand-in for a screen that comes in a later step. Title in serif (from
/// the app bar theme).
class PlaceholderScreen extends StatelessWidget {
  const PlaceholderScreen({
    super.key,
    required this.title,
    required this.icon,
    required this.message,
  });

  final String title;
  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: EmptyState(icon: icon, title: 'Coming soon', message: message),
    );
  }
}
