import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/widgets/feedback.dart';
import '../../providers/data_sync.dart';

/// App-bar button: fetch the latest routine, syllabus and exams.
class SyncButton extends StatelessWidget {
  const SyncButton({super.key});

  @override
  Widget build(BuildContext context) {
    final sync = context.watch<DataSync>();
    if (sync.isBusy) {
      return const Padding(
        padding: EdgeInsets.all(14),
        child: SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(strokeWidth: 2.2),
        ),
      );
    }
    return IconButton(
      tooltip: 'Refresh',
      icon: Icon(
        sync.error == null ? Icons.sync_rounded : Icons.cloud_off_rounded,
      ),
      onPressed: () async {
        await sync.reloadAll();
        if (!context.mounted) return;
        final error = sync.error;
        showAppSnack(
          context,
          error == null ? 'Up to date' : 'Offline — showing saved data. $error',
          error: error != null,
        );
      },
    );
  }
}
