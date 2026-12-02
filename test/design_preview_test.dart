import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:student_management_app/core/theme/theme.dart';
import 'package:student_management_app/features/design_preview/design_preview_screen.dart';

void main() {
  testWidgets('design preview renders every section and opens overlays', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.light, home: const DesignPreviewScreen()),
    );
    expect(find.text('Design preview'), findsOneWidget);

    final list = find.byType(Scrollable).first;
    for (final section in [
      'BUTTONS',
      'INPUTS',
      'CARDS',
      'STATUS BADGES',
      'EMPTY STATE',
      'ERROR STATE',
      'DIALOG AND SHEET',
    ]) {
      await tester.scrollUntilVisible(
        find.textContaining(section),
        200,
        scrollable: list,
      );
      expect(find.textContaining(section), findsOneWidget);
    }

    await tester.scrollUntilVisible(
      find.text('Open confirm dialog'),
      200,
      scrollable: list,
    );
    await tester.tap(find.text('Open confirm dialog'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Delete course?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pump(const Duration(milliseconds: 400));

    await tester.ensureVisible(find.text('Open bottom sheet form'));
    await tester.pump();
    await tester.tap(find.text('Open bottom sheet form'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Add lab'), findsWidgets);
    // Empty submit shows the validation message and keeps the sheet open.
    await tester.tap(find.widgetWithText(FilledButton, 'Add lab'));
    await tester.pump();
    expect(find.text('Enter a lab name'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
