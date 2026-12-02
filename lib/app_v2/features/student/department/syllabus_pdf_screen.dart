import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../../../core/theme/theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../shared/app_bar_title.dart';
import 'department_data.dart';

/// The course's syllabus PDF, shown inside the app.
class SyllabusPdfScreen extends ConsumerWidget {
  const SyllabusPdfScreen({super.key, required this.courseId});

  final String courseId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final url = ref.watch(syllabusPdfUrlProvider(courseId));
    final course = ref.watch(coursePageProvider(courseId)).value?.course;

    return Scaffold(
      appBar: AppBar(title: AppBarTitle('Syllabus', subtitle: course?.code)),
      body: switch (url) {
        AsyncData(:final value) => ColoredBox(
          color: AppPalette.surfaceSunken,
          child: PdfViewer.uri(Uri.parse(value)),
        ),
        AsyncError(:final error) => ErrorState(
          title: 'Couldn\'t open the PDF',
          message: '$error',
          onRetry: () => ref.invalidate(syllabusPdfUrlProvider(courseId)),
        ),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }
}
