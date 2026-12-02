import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:student_management_app/app_v2/core/json_cache.dart';
import 'package:student_management_app/app_v2/features/shared/app_bar_title.dart';
import 'package:student_management_app/app_v2/features/shared/app_bottom_nav.dart';
import 'package:student_management_app/app_v2/features/shared/highlighted_text.dart';
import 'package:student_management_app/app_v2/routes.dart';

import 'fake_supabase.dart';
import 'harness.dart';
import 'student_test.dart' show studentDb;

DateTime _sunday() => DateTime(2026, 12, 6, 9, 15);

FakeSupabase _db() => studentDb()
  ..duties['t-tanvir'] = [
    {
      'exam_date': '2026-12-13',
      'start_time': '10:00:00',
      'end_time': '11:30:00',
      'room': 'Room 402',
      'note': 'Chief invigilator',
      'course_code': 'CSE 3105',
      'course_title': 'Theory of Computation',
      'exam_type': 'mid_term',
    },
    {
      // Already past: not listed.
      'exam_date': '2026-11-20',
      'start_time': '10:00:00',
      'end_time': '11:30:00',
      'room': 'Room 401',
      'note': null,
      'course_code': 'CSE 3101',
      'course_title': 'Operating Systems',
      'exam_type': 'mid_term',
    },
  ];

Future<AppHarness> _openSearch(
  WidgetTester tester, {
  FakeSupabase? db,
  MemoryJsonCache? cache,
}) async {
  final h = await startApp(
    tester,
    gateway: FakeAuthGateway(currentUserId: kStudent.id),
    db: db ?? _db(),
    jsonCache: cache,
    clock: _sunday,
  );
  await tester.tap(
    find.descendant(
      of: find.byType(AppBottomNav),
      matching: find.text('Search'),
    ),
  );
  await h.settle();
  return h;
}

Finder get _field => find.byType(TextField).first;

Future<void> _type(AppHarness h, String text) async {
  await h.tester.enterText(_field, text);
  await h.tester.pump(const Duration(milliseconds: 350));
  await h.settle();
}

String _title(WidgetTester tester) {
  final bar = tester.widget<AppBar>(find.byType(AppBar).last);
  return switch (bar.title) {
    final AppBarTitle t => '${t.title} | ${t.subtitle}',
    final Text t => t.data!,
    _ => '',
  };
}

void main() {
  test('highlight finds matches, ignoring case and spaces', () {
    expect(HighlightedText.matches('CSE 3101 · Operating Systems', 'cse3101'), [
      (0, 8),
    ]);
    expect(HighlightedText.matches('Operating Systems', 'sys'), [(10, 13)]);
    expect(HighlightedText.matches('Data Data', 'data'), [(0, 4), (5, 9)]);
    expect(HighlightedText.matches('Networks', 'xyz'), isEmpty);
  });

  testWidgets('empty: field focused, friendly hint', (tester) async {
    await _openSearch(tester);
    final field = tester.widget<TextField>(_field);
    expect(field.autofocus, isTrue);
    expect(find.text('Search the university'), findsOneWidget);
  });

  testWidgets('typing is debounced: one server call for the final text', (
    tester,
  ) async {
    final db = _db();
    final h = await _openSearch(tester, db: db);
    for (final t in ['c', 'cs', 'cse', 'cse ', 'cse 31']) {
      await tester.enterText(_field, t);
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(db.callsTo('rpc/search_catalog'), 0);
    await tester.pump(const Duration(milliseconds: 300));
    await h.settle();
    expect(db.callsTo('rpc/search_catalog'), 1);

    expect(find.text('COURSES  3'), findsOneWidget);
    expect(find.byType(HighlightedText), findsNWidgets(3));
    expect(find.text('TEACHERS'), findsNothing);
  });

  testWidgets('grouped results: courses, teachers, departments', (
    tester,
  ) async {
    final h = await _openSearch(tester);
    await _type(h, 'electrical');
    expect(find.text('DEPARTMENTS  1'), findsOneWidget);
    expect(find.text('COURSES  1'), findsOneWidget); // Electrical Circuits I

    await _type(h, 'tanvir');
    expect(find.text('TEACHERS  1'), findsOneWidget);
    expect(find.text('Associate Professor · CSE'), findsOneWidget);
  });

  testWidgets('course code without a space still matches', (tester) async {
    final h = await _openSearch(tester);
    await _type(h, 'cse3103');
    expect(find.text('COURSES  1'), findsOneWidget);
    expect(find.text('5th semester'), findsOneWidget);
  });

  testWidgets('no results: helpful empty state', (tester) async {
    final h = await _openSearch(tester);
    await _type(h, 'zzzz');
    expect(find.text('No results for “zzzz”'), findsOneWidget);
    expect(find.textContaining('CSE 3101'), findsOneWidget); // the hint
  });

  testWidgets('course result opens the course; back keeps the results', (
    tester,
  ) async {
    final h = await _openSearch(tester);
    await _type(h, 'operating');
    await tester.tap(find.byType(HighlightedText).first);
    await h.settle();
    expect(
      h.location,
      Routes.courseIn(
        Routes.studentSearch,
        courseId: 'c-os',
        departmentId: kCse,
        semester: 5,
      ),
    );
    expect(_title(tester), 'CSE 3101 | CSE · 5th semester');
    expect(find.text('Threads and scheduling'), findsOneWidget);

    await tester.tap(find.byType(BackButton));
    await h.settle();
    // go_router keeps the child's query string on pop; the page is right.
    expect(Uri.parse(h.location).path, Routes.studentSearch);
    expect(find.text('COURSES  2'), findsOneWidget);
  });

  testWidgets('recent searches: saved on open, tap to rerun, clear', (
    tester,
  ) async {
    final cache = MemoryJsonCache();
    final h = await _openSearch(tester, cache: cache);
    await _type(h, 'tanvir');
    await tester.tap(find.byType(HighlightedText).first);
    await h.settle();
    await tester.tap(find.byType(BackButton));
    await h.settle();

    await tester.tap(find.byTooltip('Clear'));
    await h.settle();
    expect(find.text('RECENT SEARCHES'), findsOneWidget);
    expect(find.text('tanvir'), findsOneWidget);

    await tester.tap(find.text('tanvir'));
    await h.settle();
    expect(find.text('TEACHERS  1'), findsOneWidget);

    await tester.tap(find.byTooltip('Clear'));
    await h.settle();
    await tester.tap(find.widgetWithText(TextButton, 'Clear'));
    await h.settle();
    expect(find.text('Search the university'), findsOneWidget);
  });

  testWidgets('teacher page: contact, courses this session, upcoming duties', (
    tester,
  ) async {
    final h = await _openSearch(tester);
    await _type(h, 'tanvir');
    await tester.tap(find.byType(HighlightedText).first);
    await h.settle();

    expect(h.location, Routes.studentSearchTeacher('t-tanvir'));
    expect(
      _title(tester),
      'Dr. Tanvir Ahmed | Computer Science and Engineering',
    );
    expect(find.text('Associate Professor · CSE'), findsOneWidget);
    expect(find.text('cse.tanvir@example.edu'), findsOneWidget);
    expect(find.text('COURSES · FALL 2026  1'), findsOneWidget);
    expect(find.text('CSE 3101 · Operating Systems'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Mid-term exam · Sun, 13 Dec'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(
      find.text('10:00 – 11:30 AM · Room 402 · CSE 3105 · Chief invigilator'),
      findsOneWidget,
    );
    expect(find.text('in 7 days'), findsOneWidget);
    expect(find.textContaining('Nov'), findsNothing);

    // Course from the teacher page, then back to the teacher.
    await tester.scrollUntilVisible(
      find.text('CSE 3101 · Operating Systems'),
      -200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.text('CSE 3101 · Operating Systems'));
    await h.settle();
    expect(
      h.location,
      startsWith('${Routes.studentSearchTeacher('t-tanvir')}/course/c-os'),
    );
    await tester.tap(find.byType(BackButton));
    await h.settle();
    expect(Uri.parse(h.location).path, Routes.studentSearchTeacher('t-tanvir'));
  });

  testWidgets('department result → department → teacher, all inside Search', (
    tester,
  ) async {
    final h = await _openSearch(tester);
    await _type(h, 'computer science');
    await tester.tap(find.byType(HighlightedText).first);
    await h.settle();
    expect(h.location, Routes.studentSearchDepartment(kCse));
    expect(_title(tester), 'CSE | Computer Science and Engineering');

    await tester.tap(find.widgetWithText(Tab, 'Teachers'));
    await h.settle();
    await tester.tap(find.text('Tahmina Islam'));
    await h.settle();
    expect(
      h.location,
      '${Routes.studentSearchDepartment(kCse)}/teacher/t-tahmina',
    );
    expect(find.text('CSE 3102 · Operating Systems Lab'), findsOneWidget);
    expect(find.text('No exam duties in published routines.'), findsOneWidget);

    // The Search tab bar item is still the active one.
    final nav = tester.widget<AppBottomNav>(find.byType(AppBottomNav));
    expect(nav.items[nav.currentIndex].label, 'Search');
  });
}
