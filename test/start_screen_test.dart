import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:student_management_app/core/widgets/app_logo.dart';
import 'package:student_management_app/core/widgets/widgets.dart';

import 'fake_backend.dart';
import 'widget_test.dart' show startApp;

void main() {
  for (final (name, size) in [
    ('small phone 360dp', const Size(360 * 3.0, 740 * 3.0)),
    ('large phone 412dp', const Size(412 * 3.0, 915 * 3.0)),
  ]) {
    testWidgets('start screen is centred ($name)', (tester) async {
      await startApp(tester, FakeBackend());
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 3.0;
      await tester.pumpAndSettle();

      final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
      final top = tester.getTopLeft(find.byType(AppLogo)).dy;
      final bottom = tester
          .getBottomLeft(
            find.text(
              'Register is for students. Teachers and admins get their login '
              'from the admin.',
            ),
          )
          .dy;
      // The block sits in the middle: equal space above and below (±40).
      final above = top;
      final below = screen.height - bottom;
      expect((above - below).abs(), lessThan(40), reason: '$above vs $below');

      expect(find.byKey(const Key('open-login')), findsOneWidget);
      expect(
        tester.widget<AppButton>(find.byKey(const Key('open-login'))).label,
        'Login',
      );
      expect(tester.takeException(), isNull);
    });
  }
}
