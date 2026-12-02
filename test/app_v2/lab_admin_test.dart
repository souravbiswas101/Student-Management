import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:student_management_app/app_v2/core/routine_logic.dart';
import 'package:student_management_app/app_v2/features/shared/app_bottom_nav.dart';
import 'package:student_management_app/app_v2/routes.dart';
import 'package:student_management_app/core/widgets/widgets.dart';
import 'package:student_management_app/data/supabase/models/models.dart';

import 'fake_supabase.dart';
import 'harness.dart';
import 'student_test.dart' show studentDb;

/// Sunday 6 Dec 2026, 09:15 in Dhaka.
DateTime _sunday() => DateTime(2026, 12, 6, 9, 15);

Future<AppHarness> _lab(WidgetTester tester, [FakeSupabase? db]) => startApp(
  tester,
  gateway: FakeAuthGateway(currentUserId: kLab.id),
  db: db ?? studentDb(),
  clock: _sunday,
);

Future<void> _tab(AppHarness h, String label) async {
  await h.tester.tap(
    find.descendant(of: find.byType(AppBottomNav), matching: find.text(label)),
  );
  await h.settle();
}

Finder _field(String label) => find.descendant(
  of: find.byWidgetPredicate((w) => w is AppTextField && w.label == label),
  matching: find.byType(TextFormField),
);

Future<void> _pickDropdown(
  WidgetTester tester,
  String label,
  String item,
) async {
  await tester.tap(
    find.descendant(
      of: find.byWidgetPredicate((w) => w is AppDropdown && w.label == label),
      matching: find.byType(DropdownButtonFormField<String>),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text(item).last);
  await tester.pumpAndSettle();
}

RoutineEntry _class(
  String course,
  int day,
  String start,
  String end, {
  String? id,
  String? room,
}) => RoutineEntry(
  id: id,
  routineId: 'r',
  courseId: course,
  dayOfWeek: day,
  startTime: ClockTime.parse(start),
  endTime: ClockTime.parse(end),
  room: room,
);

void main() {
  group('routine logic (Asia/Dhaka)', () {
    final week = [
      _class('a', 7, '09:00', '10:30'), // Sunday
      _class('b', 7, '11:00', '12:00'),
      _class('c', 1, '14:00', '17:00'), // Monday
      _class('d', 4, '08:00', '09:00'), // Thursday
    ];

    test('now and next later today', () {
      final r = nowAndNext(week, DateTime(2026, 12, 6, 9, 15)); // Sun
      expect(r.now?.courseId, 'a');
      expect(r.next?.courseId, 'b');
      expect(r.nextInDays, 0);
    });

    test('between classes: nothing now, next today', () {
      final r = nowAndNext(week, DateTime(2026, 12, 6, 10, 30)); // end = free
      expect(r.now, isNull);
      expect(r.next?.courseId, 'b');
    });

    test('after the last class: first class of the next class day', () {
      final r = nowAndNext(week, DateTime(2026, 12, 6, 18)); // Sun evening
      expect(r.now, isNull);
      expect(r.next?.courseId, 'c');
      expect(r.nextInDays, 1);
      // Thursday evening → Sunday (3 days, past Friday and Saturday).
      final thu = nowAndNext(week, DateTime(2026, 12, 10, 20));
      expect(thu.next?.courseId, 'a');
      expect(thu.nextInDays, 3);
    });

    test('Dhaka time comes from the instant, not the phone zone', () {
      // 21:30 UTC on Saturday = 03:30 Sunday in Dhaka.
      final d = toDhaka(DateTime.utc(2026, 12, 5, 21, 30));
      expect([d.weekday, d.hour, d.minute], [DateTime.sunday, 3, 30]);
      expect(dhakaToUtc(d), DateTime.utc(2026, 12, 5, 21, 30));
    });

    test('form check: overlap in the same routine, end after start', () {
      final codes = {'a': 'CSE 3101', 'b': 'CSE 3103'};
      expect(
        localClash(_class('b', 7, '10:00', '11:00'), week, codes),
        'This semester already has CSE 3101 on Sunday 09:00–10:30.',
      );
      expect(localClash(_class('b', 7, '10:30', '10:45'), week, codes), isNull);
      expect(
        localClash(_class('b', 7, '10:00', '10:00'), week, codes),
        'The end time must be after the start time.',
      );
      // Editing an entry doesn't clash with itself.
      final saved = [_class('a', 7, '09:00', '10:30', id: 'e1')];
      expect(
        localClash(_class('a', 7, '09:30', '10:30', id: 'e1'), saved, codes),
        isNull,
      );
    });
  });

  testWidgets('dashboard: counts, warnings, today and exams', (tester) async {
    final h = await _lab(tester);
    expect(h.location, Routes.labDashboard);
    expect(find.text('3'), findsWidgets); // courses
    expect(find.text('1 course without a teacher'), findsOneWidget);
    expect(find.text('CSE 3101 · Operating Systems'), findsWidgets);
    await tester.scrollUntilVisible(
      find.text('in 7 days'),
      200,
      scrollable: find.byType(Scrollable).last,
    );

    await tester.scrollUntilVisible(
      find.text('1 course without a teacher'),
      -200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.text('1 course without a teacher'));
    await h.settle();
    expect(h.location, Routes.labCourseAssignment);
    expect(find.text('1 course unassigned.'), findsOneWidget);
  });

  testWidgets('courses: pick a semester, add with validation', (tester) async {
    final db = studentDb();
    final h = await _lab(tester, db);
    await _tab(h, 'Courses');
    await tester.tap(find.widgetWithText(ChoiceChip, '5th · 3'));
    await h.settle();
    expect(find.text('CSE 3101 · Operating Systems'), findsOneWidget);

    await tester.tap(find.widgetWithText(FloatingActionButton, 'Add course'));
    await h.settle();
    await tester.tap(find.widgetWithText(FilledButton, 'Add course'));
    await h.settle();
    expect(find.text('Enter the course code'), findsOneWidget);
    expect(find.text('Enter the course title'), findsOneWidget);

    await tester.enterText(_field('Code'), 'cse 3109');
    await tester.enterText(_field('Title'), 'Cyber Security');
    await tester.enterText(_field('Credit'), '3');
    await tester.tap(find.widgetWithText(FilledButton, 'Add course'));
    await h.settle();

    final added = db.tables['courses']!.last;
    expect(added['code'], 'CSE 3109');
    expect(added['semester_id'], 's-cse-5');
    expect(find.text('CSE 3109 · Cyber Security'), findsOneWidget);
  });

  testWidgets('course page: teacher, syllabus text, delete', (tester) async {
    final db = studentDb();
    final h = await _lab(tester, db);
    h.router.go(Routes.labCourse('c-net'));
    await h.settle();

    // Unassigned → pick a teacher.
    expect(find.widgetWithText(StatusBadge, 'Unassigned'), findsOneWidget);
    await tester.tap(find.text('Not assigned'));
    await h.settle();
    await _pickDropdown(tester, 'Teacher', 'Tahmina Islam · Lecturer');
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await h.settle();
    expect(
      db.tables['course_assignments']!.any(
        (a) => a['course_id'] == 'c-net' && a['teacher_id'] == 't-tahmina',
      ),
      isTrue,
    );
    expect(find.text('Tahmina Islam'), findsOneWidget);

    // Syllabus text with preview.
    await tester.enterText(_field('Text'), '# Layers\n- TCP/IP');
    await tester.tap(find.widgetWithText(TextButton, 'Preview'));
    await h.settle();
    expect(find.text('Layers'), findsOneWidget);
    await tester.tap(find.widgetWithText(AppButton, 'Save syllabus text'));
    await h.settle();
    final syl = db.tables['syllabus']!.firstWhere(
      (x) => x['course_id'] == 'c-net',
    );
    expect(syl['content'], '# Layers\n- TCP/IP');

    // Delete asks first.
    await tester.tap(find.byTooltip('Delete course'));
    await h.settle();
    expect(find.text('Delete CSE 3103?'), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.widgetWithText(FilledButton, 'Delete'),
      ),
    );
    await h.settle();
    expect(db.tables['courses']!.any((c) => c['id'] == 'c-net'), isFalse);
    expect(h.location, Routes.labCourses);
  });

  testWidgets('routines: publish flow and a new draft', (tester) async {
    final db = studentDb();
    final h = await _lab(tester, db);
    await _tab(h, 'Routines');
    await tester.tap(find.widgetWithText(ChoiceChip, '5th'));
    await h.settle();

    // Published class routine, Sunday has CSE 3101 with its teacher.
    expect(find.widgetWithText(StatusBadge, 'Published'), findsOneWidget);
    expect(
      find.text('9:00 – 10:30 AM · Room 301 · Dr. Tanvir Ahmed'),
      findsOneWidget,
    );

    await tester.tap(find.widgetWithText(AppButton, 'Unpublish'));
    await h.settle();
    expect(find.text('Unpublish?'), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.widgetWithText(FilledButton, 'Unpublish'),
      ),
    );
    await h.settle();
    expect(
      db.tables['routines']!.firstWhere(
        (r) => r['id'] == 'r-class',
      )['is_published'],
      isFalse,
    );
    expect(find.widgetWithText(StatusBadge, 'Draft'), findsOneWidget);

    // Final exam routine doesn't exist yet → create a draft.
    await tester.tap(find.text('Final'));
    await h.settle();
    expect(find.text('No final exam for the 5th semester'), findsOneWidget);
    await tester.tap(find.widgetWithText(AppButton, 'Create final exam'));
    await h.settle();
    final made = db.tables['routines']!.last;
    expect(
      [made['type'], made['is_published'], made['semester_id']],
      ['final', false, 's-cse-5'],
    );
    expect(find.text('No exams yet.'), findsOneWidget);
  });

  testWidgets('routines: a clash from the database shows in the form', (
    tester,
  ) async {
    final db = studentDb()
      ..rejectNext['routine_entries'] = (
        '23P01',
        'Room 302 is already used by CSE 3105 on Sunday 09:00–10:00.',
      );
    final h = await _lab(tester, db);
    await _tab(h, 'Routines');
    await tester.tap(find.widgetWithText(ChoiceChip, '5th'));
    await h.settle();

    // Edit Sunday's class: change the room → the database refuses.
    await tester.tap(find.text('CSE 3101 · Operating Systems'));
    await h.settle();
    expect(find.text('Edit class'), findsOneWidget);
    await tester.enterText(_field('Room'), 'Room 302');
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await h.settle();
    expect(
      find.text('Room 302 is already used by CSE 3105 on Sunday 09:00–10:00.'),
      findsOneWidget,
    );
    // Still open; nothing changed.
    expect(find.text('Edit class'), findsOneWidget);
    expect(
      db.tables['routine_entries']!.firstWhere((e) => e['id'] == 'e1')['room'],
      'Room 301',
    );
  });

  testWidgets('teachers: search and their courses this session', (
    tester,
  ) async {
    final h = await _lab(tester);
    await _tab(h, 'More');
    await tester.tap(find.text('Teachers'));
    await h.settle();
    expect(
      find.textContaining('Associate Professor · CSE 3101'),
      findsOneWidget,
    );
    await tester.enterText(find.byType(TextField).first, 'lab');
    await h.settle();
    // "lab" matches nobody's name; no teacher teaches a course coded "lab".
    expect(find.text('No teacher matches.'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, '3102');
    await h.settle();
    expect(find.text('Tahmina Islam'), findsOneWidget);
    expect(find.text('Dr. Tanvir Ahmed'), findsNothing);
  });

  testWidgets('a student cannot open lab admin pages', (tester) async {
    final h = await startApp(
      tester,
      gateway: FakeAuthGateway(currentUserId: kStudent.id),
      db: studentDb(),
      clock: _sunday,
    );
    for (final path in [
      Routes.labCourses,
      Routes.labCourse('c-os'),
      Routes.labRoutines,
      Routes.labTeachers,
    ]) {
      h.router.go(path);
      await h.settle();
      expect(h.location, Routes.studentOverview, reason: path);
    }
  });
}
