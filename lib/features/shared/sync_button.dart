import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/widgets/feedback.dart';
import '../../providers/data_sync.dart';

/// Pull down anywhere on a tab to fetch the latest routine, syllabus and
/// exams (replaces the old refresh button). Data also reloads by itself
/// after login and when the app comes back to the front.
class SyncRefresh extends StatelessWidget {
  const SyncRefresh({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      // Any vertical list inside the tabs starts it, however deep.
      notificationPredicate: (n) => n.metrics.axis == Axis.vertical,
      onRefresh: () async {
        final sync = context.read<DataSync>();
        await sync.reloadAll();
        if (!context.mounted || sync.error == null) return;
        showAppSnack(
          context,
          'Offline — showing saved data. ${sync.error}',
          error: true,
        );
      },
      child: child,
    );
  }
}
