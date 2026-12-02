import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:student_management_app/features/shared/course_offering_card.dart';

import 'fake_backend.dart';
import 'widget_test.dart' show login, startApp;

void main() {
  testWidgets('department admin: courses by semester 1–8; add uses it', (
    tester,
  ) async {
    await startApp(tester, FakeBackend());
    await login(tester, 'admin@psy.edu', 'secret1');
    await tester.tap(find.text('Syllabus'));
    await tester.pumpAndSettle();

    // Eight semesters, with course counts.
    for (final label in ['1st · 2', '2nd · 1', '3rd · 0', '8th · 0']) {
      await tester.scrollUntilVisible(
        find.widgetWithText(ChoiceChip, label),
        100,
        scrollable: find
            .descendant(
              of: find.byType(ListView).first,
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(find.widgetWithText(ChoiceChip, label), findsOneWidget);
    }
    await tester.scrollUntilVisible(
      find.widgetWithText(ChoiceChip, '1st · 2'),
      -100,
      scrollable: find
          .descendant(
            of: find.byType(ListView).first,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.text('PSY 102'), findsOneWidget);
    expect(find.text('PSY 150'), findsNothing);

    await tester.tap(find.widgetWithText(ChoiceChip, '2nd · 1'));
    await tester.pumpAndSettle();
    expect(find.text('PSY 150'), findsOneWidget);
    expect(find.text('PSY 102'), findsNothing);

    // Searching looks in every semester: a 1st-semester course is found
    // while the 2nd semester is selected.
    await tester.enterText(find.byType(TextField).first, 'PSY 102');
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(CourseOfferingCard),
        matching: find.text('PSY 102'),
      ),
      findsOneWidget,
    );
    await tester.enterText(find.byType(TextField).first, '');
    await tester.pumpAndSettle();

    // The Add button opens the form on the semester being viewed.
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    expect(find.text('2nd semester'), findsOneWidget);
  });
}
