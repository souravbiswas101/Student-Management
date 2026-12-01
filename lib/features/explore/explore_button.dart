import 'package:material_ui/material_ui.dart';

import '../../core/routes/app_routes.dart';

/// App bar button: search every department (courses, classes, exams).
class ExploreButton extends StatelessWidget {
  const ExploreButton({super.key});

  @override
  Widget build(BuildContext context) => IconButton(
    key: const Key('open-explore'),
    tooltip: 'Search all departments',
    icon: const Icon(Icons.travel_explore_rounded),
    onPressed: () => Navigator.of(context).pushNamed(AppRoutes.explore),
  );
}
