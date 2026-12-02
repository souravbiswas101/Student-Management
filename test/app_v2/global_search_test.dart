import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:student_management_app/app_v2/features/shared/app_bottom_nav.dart';
import 'package:student_management_app/app_v2/features/shared/highlighted_text.dart';
import 'package:student_management_app/app_v2/routes.dart';
import 'package:student_management_app/core/widgets/widgets.dart';
import 'package:student_management_app/data/supabase/models/models.dart';

import 'fake_supabase.dart';
import 'harness.dart';
import 'student_test.dart' show studentDb;

DateTime Function() _at(int day, int hour, [int minute = 0]) =>
    () => DateTime(2026, 12, day, hour, minute);

Future<AppHarness> _as(
  WidgetTester tester,
  Profile who, {
  FakeSupabase? db,
  DateTime Function()? clock,
}) => startApp(
  tester,
  gateway: FakeAuthGateway(currentUserId: who.id),
  db: db ?? studentDb(),
  clock: clock ?? _at(6, 9, 15), // Sunday 09:15 Dhaka
);

Future<void> _tab(AppHarness h, String label) async {
  await h.tester.tap(
    find.descendant(of: find.byType(AppBottomNav), matching: find.text(label)),
  );
  await h.settle();
}

Future<void> _type(AppHarness h, String text) async {
  await h.tester.enterText(find.byType(TextField).first, text);
  await h.tester.pump(const Duration(milliseconds: 350));
  await h.settle();
}

Future<void> _scrollTo(WidgetTester tester, Finder f) =>
    tester.scrollUntilVisible(f, 200, scrollable: find.byType(Scrollable).last);

void main() {
  for (final (who, search) in [
    (kStudent, Routes.studentSearch),
    (kLab, Routes.labSearch),
    (kAdmin, Routes.centralSearch),
  ]) {
    testWidgets('${who.role.label}: Search tab opens results in own area', (
      tester,
    ) async {
      final h = await _as(tester, who);
      final nav = tester.widget<AppBottomNav>(find.byType(AppBottomNav));
      expect(nav.items.map((i) => i.label), contains('Search'));

      await _tab(h, 'Search');
      expect(h.location, search);
      await _type(h, 'cse-3101');
      expect(find.text('COURSES  1'), findsOneWidget);
      expect(find.text('CSE · 5th semester'), findsOneWidget);
      await tester.tap(find.byType(HighlightedText).first);
      await h.settle();
      expect(h.location, Routes.courseIn(search, 'c-os'));
      expect(find.text('Operating Systems'), findsOneWidget);
    });
  }

  testWidgets('debounce and minimum length', (tester) async {
    final db = studentDb();
    final h = await _as(tester, kStudent, db: db);
    await _tab(h, 'Search');

    await _type(h, 'c'); // 1 character: never sent
    expect(db.callsTo('rpc/search_catalog'), 0);
    expect(find.text('Search the university'), findsOneWidget);

    for (final t in ['cs', 'cse', 'cse ', 'cse 3']) {
      await tester.enterText(find.byType(TextField).first, t);
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pump(const Duration(milliseconds: 300));
    await h.settle();
    expect(db.callsTo('rpc/search_catalog'), 1);
  });

  group('course page', () {
    testWidgets('now running', (tester) async {
      final h = await _as(tester, kStudent);
      h.router.go(Routes.courseIn(Routes.studentSearch, 'c-os'));
      await h.settle();
      expect(
        find.text('Now running: until 10:30 AM, Room 301'),
        findsOneWidget,
      );
      expect(find.text('Dr. Tanvir Ahmed'), findsOneWidget);
      expect(find.text('CSE 3101 | CSE · 5th semester'), findsNothing);
    });

    testWidgets('next class in a few days, exam countdown', (tester) async {
      // Sunday 18:00: next is Wednesday 09:00 (3 days).
      final h = await _as(tester, kStudent, clock: _at(6, 18));
      h.router.go(Routes.courseIn(Routes.studentSearch, 'c-os'));
      await h.settle();
      expect(
        find.text('Next class: Wednesday 09:00–10:30, Room 301 (in 3 days)'),
        findsOneWidget,
      );
      await _scrollTo(tester, find.text('Mid-term exam · Sun, 13 Dec'));
      expect(find.widgetWithText(StatusBadge, 'in 7 days'), findsOneWidget);
    });

    testWidgets('past exams say Finished', (tester) async {
      final h = await _as(tester, kStudent, clock: _at(14, 9));
      h.router.go(Routes.courseIn(Routes.studentSearch, 'c-os'));
      await h.settle();
      await _scrollTo(tester, find.text('Mid-term exam · Sun, 13 Dec'));
      expect(find.widgetWithText(StatusBadge, 'Finished'), findsOneWidget);
    });

    testWidgets('empty states', (tester) async {
      final h = await _as(tester, kStudent);
      h.router.go(Routes.courseIn(Routes.studentSearch, 'c-net'));
      await h.settle();
      expect(find.text('No teacher assigned this session.'), findsOneWidget);
      await _scrollTo(
        tester,
        find.text('The syllabus has not been added yet.'),
      );
      expect(find.text('No exam scheduled yet.'), findsOneWidget);
    });

    testWidgets('teacher link → weekly classes', (tester) async {
      final h = await _as(tester, kStudent);
      h.router.go(Routes.courseIn(Routes.studentSearch, 'c-os'));
      await h.settle();
      await tester.tap(find.text('Dr. Tanvir Ahmed'));
      await h.settle();
      expect(h.location, Routes.teacherIn(Routes.studentSearch, 't-tanvir'));
      await _scrollTo(tester, find.text('Sunday · CSE 3101'));
      expect(find.text('Wednesday · CSE 3101'), findsOneWidget);
    });
  });

  group('Edit only for managers of the department', () {
    testWidgets('student: read-only', (tester) async {
      final h = await _as(tester, kStudent);
      h.router.go(Routes.courseIn(Routes.studentSearch, 'c-os'));
      await h.settle();
      expect(find.byTooltip('Edit course'), findsNothing);
    });

    testWidgets('lab admin of another department: read-only', (tester) async {
      final h = await _as(tester, kLab); // managedDepartments is empty
      h.router.go(Routes.courseIn(Routes.labSearch, 'c-os'));
      await h.settle();
      expect(find.byTooltip('Edit course'), findsNothing);
    });

    testWidgets('lab admin of CSE: Edit opens the editor', (tester) async {
      final db = studentDb()..managedDepartments.add(kCse);
      final h = await _as(tester, kLab, db: db);
      h.router.go(Routes.courseIn(Routes.labSearch, 'c-os'));
      await h.settle();
      await tester.tap(find.byTooltip('Edit course'));
      await h.settle();
      expect(h.location, '${Routes.courseIn(Routes.labSearch, 'c-os')}/edit');
      expect(find.text('Save syllabus text'), findsOneWidget);
      expect(find.byTooltip('Delete course'), findsOneWidget);
    });
  });

  testWidgets('drafts: hidden from students, marked for managers', (
    tester,
  ) async {
    final db = studentDb();
    db.tables['routines']!.firstWhere(
      (r) => r['id'] == 'r-mid',
    )['is_published'] = false;
    final h = await _as(tester, kStudent, db: db);
    h.router.go(Routes.courseIn(Routes.studentSearch, 'c-os'));
    await h.settle();
    await _scrollTo(tester, find.text('No exam scheduled yet.'));

    db.managedDepartments.add(kCse);
    final lab = await _as(tester, kLab, db: db);
    lab.router.go(Routes.courseIn(Routes.labSearch, 'c-os'));
    await lab.settle();
    await _scrollTo(tester, find.text('Mid-term exam · Sun, 13 Dec'));
    expect(find.widgetWithText(StatusBadge, 'Draft'), findsOneWidget);
  });
}
