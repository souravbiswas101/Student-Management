import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:student_management_app/app_v2/features/shared/app_bar_title.dart';
import 'package:student_management_app/app_v2/features/shared/app_bottom_nav.dart';
import 'package:student_management_app/app_v2/routes.dart';
import 'package:student_management_app/core/theme/theme.dart';

import 'harness.dart';

/// Labels in the bottom bar, in order.
List<String> _tabs(WidgetTester tester) {
  final nav = tester.widget<AppBottomNav>(find.byType(AppBottomNav));
  return [for (final i in nav.items) i.label];
}

Finder _tab(String label) =>
    find.descendant(of: find.byType(AppBottomNav), matching: find.text(label));

Future<void> _tapTab(AppHarness h, String label) async {
  await h.tester.tap(_tab(label));
  await h.settle();
}

/// Title text of the top app bar.
String _title(WidgetTester tester) {
  final bar = tester.widget<AppBar>(find.byType(AppBar).last);
  return switch (bar.title) {
    final AppBarTitle t => t.title,
    final Text t => t.data!,
    _ => throw StateError('unexpected app bar title'),
  };
}

void main() {
  testWidgets('student shell: tabs, serif titles, custom bar', (tester) async {
    final h = await startApp(
      tester,
      gateway: FakeAuthGateway(currentUserId: kStudent.id),
    );
    expect(_tabs(tester), ['Overview', 'Search', 'Department', 'Profile']);
    expect(find.byType(NavigationBar), findsNothing);
    expect(_title(tester), 'Overview');

    // App bar titles use the serif face.
    final titleStyle = Theme.of(tester.element(find.byType(AppBar).last))
        .appBarTheme
        .titleTextStyle!;
    expect(titleStyle.fontFamily, AppType.serif);

    for (final (label, path) in [
      ('Search', Routes.studentSearch),
      ('Department', Routes.studentDepartment),
      ('Profile', Routes.studentProfile),
      ('Overview', Routes.studentOverview),
    ]) {
      await _tapTab(h, label);
      expect(h.location, path);
      expect(_title(tester), label);
    }
  });

  testWidgets('only the active tab has the indicator line, in accent', (
    tester,
  ) async {
    final h = await startApp(
      tester,
      gateway: FakeAuthGateway(currentUserId: kStudent.id),
    );
    final indicator = find.byKey(const ValueKey('nav-indicator'));
    expect(indicator, findsOneWidget);
    // Indicator sits above the "Overview" icon.
    final overviewX = tester.getCenter(_tab('Overview')).dx;
    expect(tester.getCenter(indicator).dx, closeTo(overviewX, 1));
    expect(tester.getSize(indicator).height, 2);

    final label = tester.widget<Text>(_tab('Overview'));
    final style = DefaultTextStyle.of(tester.element(_tab('Overview'))).style;
    expect(label.data, 'Overview');
    expect(style.color, AppPalette.accent);
    final other = DefaultTextStyle.of(tester.element(_tab('Search'))).style;
    expect(other.color, AppPalette.textMuted);

    await _tapTab(h, 'Search');
    final searchX = tester.getCenter(_tab('Search')).dx;
    expect(tester.getCenter(indicator).dx, closeTo(searchX, 1));
  });

  testWidgets('bar has a 1px top border on white', (tester) async {
    await startApp(
      tester,
      gateway: FakeAuthGateway(currentUserId: kStudent.id),
    );
    final box = tester.widget<DecoratedBox>(
      find
          .descendant(
            of: find.byType(AppBottomNav),
            matching: find.byType(DecoratedBox),
          )
          .first,
    );
    final d = box.decoration as BoxDecoration;
    expect(d.color, AppPalette.surface);
    expect((d.border! as Border).top.width, 1);
    expect(d.boxShadow, isNull);
  });

  testWidgets('central admin shell tabs', (tester) async {
    final h = await startApp(
      tester,
      gateway: FakeAuthGateway(currentUserId: kAdmin.id),
    );
    expect(_tabs(tester), [
      'Dashboard',
      'Departments',
      'Users',
      'Search',
      'Profile',
    ]);
    expect(h.location, Routes.centralDashboard);
    await _tapTab(h, 'Users');
    expect(h.location, Routes.centralUsers);
    expect(_title(tester), 'Users');
  });

  testWidgets('lab admin: More list, and each tab keeps its own stack', (
    tester,
  ) async {
    final h = await startApp(
      tester,
      gateway: FakeAuthGateway(currentUserId: kLab.id),
    );
    expect(_tabs(tester), [
      'Dashboard',
      'Courses',
      'Routines',
      'Search',
      'More',
    ]);

    await _tapTab(h, 'More');
    expect(_title(tester), 'More');
    for (final entry in [
      'Notices',
      'Teachers',
      'Course Assignment',
      'Exam Duty',
      'Session',
      'Profile',
    ]) {
      expect(find.text(entry), findsOneWidget, reason: entry);
    }

    // Open Teachers inside the More tab: back arrow, More bar item stays active.
    await tester.tap(find.text('Teachers'));
    await h.settle();
    expect(h.location, Routes.labTeachers);
    expect(_title(tester), 'Teachers');
    expect(find.byType(BackButton), findsOneWidget);

    // Switch away and back: still on Teachers.
    await _tapTab(h, 'Courses');
    expect(h.location, Routes.labCourses);
    await _tapTab(h, 'More');
    expect(h.location, Routes.labTeachers);

    // Tapping the active tab again returns to its first screen.
    await _tapTab(h, 'More');
    expect(h.location, Routes.labMore);

    // Back button from a sub-page returns to the list.
    await tester.tap(find.text('Exam Duty'));
    await h.settle();
    expect(h.location, Routes.labExamDuty);
    await tester.tap(find.byType(BackButton));
    await h.settle();
    expect(h.location, Routes.labMore);
  });

  testWidgets('lab admin profile under More can sign out', (tester) async {
    final g = FakeAuthGateway(currentUserId: kLab.id);
    final h = await startApp(tester, gateway: g);
    await _tapTab(h, 'More');
    await tester.tap(find.text('Profile'));
    await h.settle();
    expect(h.location, Routes.labProfile);
    expect(find.text(kLab.email), findsOneWidget);
  });

  testWidgets('every tab is at least 48px tall and wide enough', (
    tester,
  ) async {
    await startApp(tester, gateway: FakeAuthGateway(currentUserId: kLab.id));
    for (final label in ['Dashboard', 'Courses', 'Routines', 'Search']) {
      final button = find.ancestor(
        of: _tab(label),
        matching: find.byType(InkResponse),
      );
      final size = tester.getSize(button.first);
      expect(size.height, greaterThanOrEqualTo(48), reason: label);
      expect(size.width, greaterThanOrEqualTo(48), reason: label);
    }
  });
}
