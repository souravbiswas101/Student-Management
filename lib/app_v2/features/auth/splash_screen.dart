import 'package:material_ui/material_ui.dart';

import '../../../core/theme/theme.dart';
import '../../config.dart';

/// University name only. The router leaves this screen as soon as the
/// saved session has been checked (at least ~1 second).
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.xl),
          child: Text(
            AppConfig.universityName,
            textAlign: TextAlign.center,
            style: AppType.display,
          ),
        ),
      ),
    );
  }
}
