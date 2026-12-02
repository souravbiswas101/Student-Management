import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:student_management_app/app_v2/core/formatting.dart';
import 'package:student_management_app/app_v2/core/json_cache.dart';
import 'package:student_management_app/app_v2/features/auth/auth_controller.dart';
import 'package:student_management_app/app_v2/features/shared/app_bar_title.dart';
import 'package:student_management_app/app_v2/features/shared/app_bottom_nav.dart';
import 'package:student_management_app/app_v2/features/shared/syllabus_text.dart';
import 'package:student_management_app/app_v2/features/student/department/department_data.dart';
import 'package:student_management_app/app_v2/features/student/overview/student_overview_provider.dart';
import 'package:student_management_app/app_v2/routes.dart';
import 'package:student_management_app/core/widgets/widgets.dart';
import 'package:student_management_app/data/supabase/models/models.dart';

import 'fake_supabase.dart';
import 'harness.dart';

/// Sunday 6 Dec 2026, 09:15 — during the first class.
DateTime _sunday() => DateTime(2026, 12, 6, 9, 15);

Map<String, dynamic> _overviewJson() => {
  'name': 'Arif Hossain',
  'department_id': kCse,
  'department_code': 'CSE',
  'department_name': 'Computer Science and Engineering',
  'semester': 5,
  'session': 'Fall 2026',
  'classes': [
    {
      'day_of_week': 7,
      'start_time': '09:00:00',
      'end_time': '10:30:00',
      'room': 'Room 301',
      'course_code': 'CSE 3101',
      'course_title': 'Operating Systems',
      'course_type': 'theory',
      'teacher': 'Dr. Tanvir Ahmed',
    },
    {
      'day_of_week': 7,
      'start_time': '10:45:00',
      'end_time': '12:15:00',
      'room': 'Room 301',
      'course_code': 'CSE 3103',
      'course_title': 'Computer Networks',
      'course_type': 'theory',
      'teacher': null,
    },
    {
      'day_of_week': 1,
      'start_time': '14:00:00',
      'end_time': '17:00:00',
      'room': 'Systems Lab',
      'course_code': 'CSE 3102',
      'course_title': 'Operating Systems Lab',
      'course_type': 'lab',
      'teacher': 'Tahmina Islam',
    },
  ],
  'exams': [
    for (final (date, code) in [
      ('2026-12-05', 'CSE 3100'), // yesterday: dropped
      ('2026-12-07', 'CSE 3101'),
      ('2026-12-10', 'CSE 3103'),
      ('2026-12-13', 'CSE 3105'),
      ('2026-12-20', 'CSE 3107'), // 4th upcoming: not shown
    ])
      {
        'exam_date': date,
        'start_time': '10:00:00',
        'end_time': '11:30:00',
        'room': 'Room 401',
        'course_code': code,
        'course_title': 'Course $code',
        'exam_type': 'mid_term',
      },
  ],
  'notices': [
    {
      'id': 'n-pin',
      'department_id': null,
      'title': 'Fall 2026 classes begin',
      'body': 'Classes for all departments begin on Sunday.',
      'category': 'academic',
      'is_pinned': true,
      'attachment_path': null,
      'published_at': '2026-11-06T04:00:00Z',
    },
    {
      'id': 'n-new',
      'department_id': kCse,
      'title': '5th semester class routine published',
      'body': 'The routine is now in the app.',
      'category': 'class',
      'is_pinned': false,
      'attachment_path': null,
      'published_at': '2026-11-30T04:00:00Z',
    },
  ],
};

/// CSE with 8 semesters, three 5th-semester courses, two teachers, a
/// published class routine and mid-term routine, and a syllabus.
FakeSupabase studentDb() {
  final db = FakeSupabase(
    departments: [
      FakeDepartment(
        id: kCse,
        name: 'Computer Science and Engineering',
        code: 'CSE',
      ),
      FakeDepartment(
        id: 'd-eee',
        name: 'Electrical and Electronic Engineering',
        code: 'EEE',
      ),
    ],
  )..studentOverview = _overviewJson();

  db.tables['semesters'] = [
    for (final (dept, code) in [(kCse, 'cse'), ('d-eee', 'eee')])
      for (var n = 1; n <= 8; n++)
        {
          'id': 's-$code-$n',
          'department_id': dept,
          'number': n,
          'title': 'Semester $n title',
        },
  ];
  db.tables['courses'] = [
    for (final (id, code, title, type, credit) in [
      ('c-os', 'CSE 3101', 'Operating Systems', 'theory', 3.0),
      ('c-oslab', 'CSE 3102', 'Operating Systems Lab', 'lab', 1.5),
      ('c-net', 'CSE 3103', 'Computer Networks', 'theory', 3.0),
    ])
      {
        'id': id,
        'semester_id': 's-cse-5',
        'code': code,
        'title': title,
        'credit': credit,
        'type': type,
      },
    {
      'id': 'c-eee',
      'semester_id': 's-eee-1',
      'code': 'EEE 1101',
      'title': 'Electrical Circuits I',
      'credit': 3.0,
      'type': 'theory',
    },
  ];
  db.tables['teachers'] = [
    {
      'id': 't-tanvir',
      'department_id': kCse,
      'name': 'Dr. Tanvir Ahmed',
      'designation': 'Associate Professor',
      'email': 'cse.tanvir@example.edu',
      'phone': null,
    },
    {
      'id': 't-tahmina',
      'department_id': kCse,
      'name': 'Tahmina Islam',
      'designation': 'Lecturer',
      'email': null,
      'phone': null,
    },
  ];
  db.tables['academic_sessions'] = [
    {'id': 'sess-fall', 'name': 'Fall 2026', 'is_current': true},
  ];
  db.tables['course_assignments'] = [
    {'course_id': 'c-os', 'teacher_id': 't-tanvir', 'session_id': 'sess-fall'},
    {
      'course_id': 'c-oslab',
      'teacher_id': 't-tahmina',
      'session_id': 'sess-fall',
    },
  ];
  db.tables['routines'] = [
    {
      'id': 'r-class',
      'department_id': kCse,
      'semester_id': 's-cse-5',
      'session_id': 'sess-fall',
      'type': 'class',
      'is_published': true,
    },
    {
      'id': 'r-mid',
      'department_id': kCse,
      'semester_id': 's-cse-5',
      'session_id': 'sess-fall',
      'type': 'mid_term',
      'is_published': true,
    },
  ];
  db.tables['routine_entries'] = [
    for (final (id, course, day, start, end, room) in [
      ('e1', 'c-os', 7, '09:00:00', '10:30:00', 'Room 301'),
      ('e2', 'c-os', 3, '09:00:00', '10:30:00', 'Room 301'),
      ('e3', 'c-net', 6, '11:00:00', '12:30:00', 'Room 302'),
      ('e4', 'c-oslab', 1, '14:00:00', '17:00:00', 'Systems Lab'),
    ])
      {
        'id': id,
        'routine_id': 'r-class',
        'course_id': course,
        'day_of_week': day,
        'exam_date': null,
        'start_time': start,
        'end_time': end,
        'room': room,
      },
    {
      'id': 'x1',
      'routine_id': 'r-mid',
      'course_id': 'c-os',
      'day_of_week': null,
      'exam_date': '2026-12-13',
      'start_time': '10:00:00',
      'end_time': '11:30:00',
      'room': 'Room 401',
    },
  ];
  db.tables['syllabus'] = [
    {
      'id': 'syl-os',
      'course_id': 'c-os',
      'content':
          '# Processes\n- Threads and scheduling\n- Synchronization\n'
          '## Memory\nPaging and virtual memory.',
      'pdf_path': '$kCse/c-os/os-syllabus.pdf',
      'updated_at': '2026-11-01T00:00:00Z',
    },
  ];
  db.tables['notices'] = [
    for (final n in _overviewJson()['notices'] as List)
      Map<String, dynamic>.of(n as Map<String, dynamic>),
  ];
  return db;
}

Future<AppHarness> _student(
  WidgetTester tester, {
  FakeSupabase? db,
  MemoryJsonCache? cache,
  DateTime Function()? clock,
}) => startApp(
  tester,
  gateway: FakeAuthGateway(currentUserId: kStudent.id),
  db: db ?? studentDb(),
  jsonCache: cache,
  clock: clock ?? _sunday,
);

Future<void> _tab(AppHarness h, String label) async {
  await h.tester.tap(
    find.descendant(of: find.byType(AppBottomNav), matching: find.text(label)),
  );
  await h.settle();
}

String _appBarTitle(WidgetTester tester) {
  final bar = tester.widget<AppBar>(find.byType(AppBar).last);
  return switch (bar.title) {
    final AppBarTitle t => '${t.title} | ${t.subtitle}',
    final Text t => t.data!,
    _ => '',
  };
}

void main() {
  group('formatting', () {
    test('times, dates and labels', () {
      expect(time12(const ClockTime(9, 0)), '9:00 AM');
      expect(time12(const ClockTime(0, 5)), '12:05 AM');
      expect(time12(const ClockTime(13, 30)), '1:30 PM');
      expect(
        timeRange(const ClockTime(9, 0), const ClockTime(10, 30)),
        '9:00 – 10:30 AM',
      );
      expect(
        timeRange(const ClockTime(11, 0), const ClockTime(12, 30)),
        '11:00 AM – 12:30 PM',
      );
      final now = DateTime(2026, 12, 6, 23, 59);
      expect(daysUntil(DateTime(2026, 12, 6), now), 'Today');
      expect(daysUntil(DateTime(2026, 12, 7), now), 'Tomorrow');
      expect(daysUntil(DateTime(2026, 12, 10), now), 'in 4 days');
      expect(
        [1, 2, 3, 4, 11, 12, 13, 21, 22].map(ordinal).join(' '),
        '1st 2nd 3rd 4th 11th 12th 13th 21st 22nd',
      );
      expect(firstName('Md. Rafiqul Islam'), 'Rafiqul');
      expect(firstName('Arif Hossain'), 'Arif');
      expect(greeting(DateTime(2026, 1, 1, 8)), 'Good morning');
      expect(greeting(DateTime(2026, 1, 1, 14)), 'Good afternoon');
      expect(greeting(DateTime(2026, 1, 1, 19)), 'Good evening');
      expect(shortDate(DateTime(2026, 12, 13)), 'Sun, 13 Dec');
      // Saturday first, Friday last.
      expect([6, 7, 1, 2, 3, 4, 5].map(weekOrder).toList(), [
        0,
        1,
        2,
        3,
        4,
        5,
        6,
      ]);
    });
  });

  group('overview', () {
    testWidgets('header line, today\'s classes with Now, exams, notices', (
      tester,
    ) async {
      final h = await _student(tester);
      expect(h.location, Routes.studentOverview);
      expect(
        find.text('Good morning, Arif · CSE · 5th semester · Fall 2026'),
        findsOneWidget,
      );

      // Sunday: two classes, the first is happening now.
      expect(find.text('CSE 3101 · Operating Systems'), findsOneWidget);
      expect(find.text('Room 301 · Dr. Tanvir Ahmed'), findsOneWidget);
      expect(find.text('CSE 3103 · Computer Networks'), findsOneWidget);
      expect(find.text('CSE 3102 · Operating Systems Lab'), findsNothing);
      expect(find.widgetWithText(StatusBadge, 'Now'), findsOneWidget);

      // Next three exams from today, with relative labels.
      await tester.scrollUntilVisible(
        find.text('in 7 days'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.text('Tomorrow'), findsOneWidget);
      expect(find.text('in 4 days'), findsOneWidget);
      expect(find.text('in 7 days'), findsOneWidget);
      expect(find.textContaining('CSE 3100'), findsNothing);
      expect(find.textContaining('CSE 3107'), findsNothing);

      // Pinned notice first.
      await tester.scrollUntilVisible(
        find.text('5th semester class routine published'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      final pinned = tester.getTopLeft(find.text('Fall 2026 classes begin'));
      final latest = tester.getTopLeft(
        find.text('5th semester class routine published'),
      );
      expect(pinned.dy, lessThan(latest.dy));
    });

    testWidgets('Friday: quiet empty state', (tester) async {
      await _student(tester, clock: () => DateTime(2026, 12, 11, 10));
      expect(find.text('No classes today'), findsOneWidget);
      expect(find.text('Nothing on the routine for Friday.'), findsOneWidget);
    });

    testWidgets('no department/semester: explains instead of empty lists', (
      tester,
    ) async {
      final db = studentDb()
        ..studentOverview = {'name': 'Arif Hossain', 'session': 'Fall 2026'};
      await _student(tester, db: db);
      expect(find.text('Good morning, Arif · Fall 2026'), findsOneWidget);
      expect(
        find.textContaining('department or semester is not set'),
        findsOneWidget,
      );
    });

    testWidgets('tap a notice → detail; back returns', (tester) async {
      final h = await _student(tester);
      await tester.scrollUntilVisible(
        find.text('Fall 2026 classes begin'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text('Fall 2026 classes begin'));
      await h.settle();
      expect(h.location, Routes.studentOverviewNotice('n-pin'));
      expect(
        find.text('Classes for all departments begin on Sunday.'),
        findsOneWidget,
      );
      expect(find.widgetWithText(StatusBadge, 'Pinned'), findsOneWidget);
      expect(
        find.widgetWithText(StatusBadge, 'University-wide'),
        findsOneWidget,
      );

      await tester.tap(find.byType(BackButton));
      await h.settle();
      expect(h.location, Routes.studentOverview);
    });

    testWidgets('offline refresh keeps the saved copy and says so', (
      tester,
    ) async {
      final db = studentDb();
      final cache = MemoryJsonCache(clock: _sunday);
      final h = await _student(tester, db: db, cache: cache);
      expect(find.text('Offline'), findsNothing);
      expect(cache.entries.keys, ['student_overview.${kStudent.id}']);

      db.offline = true;
      h.container.invalidate(studentOverviewProvider);
      await h.settle();
      expect(find.text('Offline'), findsOneWidget);
      expect(find.text('Showing what was saved just now'), findsOneWidget);
      expect(find.text('CSE 3101 · Operating Systems'), findsOneWidget);
    });

    testWidgets('cold start offline: saved copy for a later day', (
      tester,
    ) async {
      // Saved on Sunday, opened offline on Monday afternoon.
      final cache = MemoryJsonCache(clock: _sunday);
      await cache.write('student_overview.${kStudent.id}', _overviewJson());
      final db = studentDb()..offline = true;
      await _student(
        tester,
        db: db,
        cache: cache,
        clock: () => DateTime(2026, 12, 7, 15),
      );
      expect(find.text('Offline'), findsOneWidget);
      expect(find.text('Showing what was saved 1 day ago'), findsOneWidget);
      // Monday's class, not Sunday's.
      expect(find.text('CSE 3102 · Operating Systems Lab'), findsOneWidget);
      expect(find.text('CSE 3101 · Operating Systems'), findsNothing);
      expect(find.text('Today'), findsOneWidget); // exam on the 7th
    });

    testWidgets('cold start offline without a copy: error with retry', (
      tester,
    ) async {
      final db = studentDb()..offline = true;
      await _student(tester, db: db);
      expect(find.textContaining('No internet'), findsNothing);
      expect(find.text('Couldn\'t load your overview'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
    });

    testWidgets('signing out deletes the saved copy', (tester) async {
      final cache = MemoryJsonCache(clock: _sunday);
      final h = await _student(tester, cache: cache);
      expect(cache.entries, isNotEmpty);
      await h.container.read(authControllerProvider.notifier).signOut();
      await h.settle();
      expect(cache.entries, isEmpty);
    });

    testWidgets('My Courses shortcut opens the 5th semester page', (
      tester,
    ) async {
      final h = await _student(tester);
      final list = find.byType(Scrollable).last;
      await tester.drag(list, const Offset(0, -2000));
      await h.settle();
      await tester.tap(find.text('My Courses'));
      await h.settle();
      expect(h.location, Routes.studentSemester(5));
      expect(
        _appBarTitle(tester),
        '5th semester | Computer Science and Engineering',
      );
    });
  });

  group('department drill-down', () {
    testWidgets('own department → semester → course, back at every level', (
      tester,
    ) async {
      final h = await _student(tester);
      await _tab(h, 'Department');
      expect(h.location, Routes.studentDepartment);
      expect(_appBarTitle(tester), 'CSE | Computer Science and Engineering');
      for (final t in ['Semesters', 'Routines', 'Notices', 'Teachers']) {
        expect(find.widgetWithText(Tab, t), findsOneWidget);
      }
      expect(find.widgetWithText(StatusBadge, 'Yours'), findsOneWidget);
      expect(find.text('Semester 5 title · 3 courses'), findsOneWidget);

      await tester.tap(find.text('5th semester'));
      await h.settle();
      expect(h.location, Routes.studentSemester(5));
      expect(find.text('CSE 3101 · Operating Systems'), findsOneWidget);
      expect(find.text('3 credits · Dr. Tanvir Ahmed'), findsOneWidget);
      expect(find.text('3 credits · Teacher not assigned'), findsOneWidget);
      expect(find.widgetWithText(StatusBadge, 'Lab'), findsOneWidget);
      expect(find.textContaining('7.5 credits'), findsOneWidget);

      await tester.tap(find.text('CSE 3101 · Operating Systems'));
      await h.settle();
      expect(h.location, '${Routes.studentSemester(5)}/course/c-os');
      expect(_appBarTitle(tester), 'CSE 3101 | CSE · 5th semester');
      expect(find.text('Operating Systems'), findsOneWidget);
      expect(find.text('Dr. Tanvir Ahmed'), findsOneWidget);
      expect(find.text('Associate Professor'), findsOneWidget);

      final list = find.byType(Scrollable).last;
      await tester.scrollUntilVisible(
        find.text('Mid-term exam · Sun, 13 Dec'),
        200,
        scrollable: list,
      );
      // Class times in Bangladesh week order: Sunday before Wednesday.
      final sun = tester.getTopLeft(find.text('Sunday')).dy;
      final wed = tester.getTopLeft(find.text('Wednesday')).dy;
      expect(sun, lessThan(wed));
      expect(find.text('Mid-term exam · Sun, 13 Dec'), findsOneWidget);

      // Syllabus headings and bullets, and the PDF button.
      await tester.scrollUntilVisible(
        find.widgetWithText(AppButton, 'View syllabus PDF'),
        200,
        scrollable: list,
      );
      expect(find.text('Processes'), findsOneWidget);
      expect(find.text('Threads and scheduling'), findsOneWidget);
      expect(find.text('Memory'), findsOneWidget);

      // Back: course → semester → department.
      await tester.tap(find.byType(BackButton));
      await h.settle();
      expect(h.location, Routes.studentSemester(5));
      await tester.tap(find.byType(BackButton));
      await h.settle();
      expect(h.location, Routes.studentDepartment);
    });

    testWidgets('routines tab: own semester, now/next, week, exams', (
      tester,
    ) async {
      // Sunday 09:15 Dhaka: CSE 3101 (09:00–10:30) is running.
      final h = await _student(tester);
      await _tab(h, 'Department');
      await tester.tap(find.widgetWithText(Tab, 'Routines'));
      await h.settle();

      // Defaults to the student's own semester.
      final own = tester.widget<ChoiceChip>(
        find.widgetWithText(ChoiceChip, '5th (yours)'),
      );
      expect(own.selected, isTrue);

      // Now / Next: nothing later on Sunday → Monday's lab is next.
      expect(find.text('CSE 3101 · Operating Systems'), findsWidgets);
      expect(
        find.textContaining('Tomorrow · 2:00 – 5:00 PM · Systems Lab'),
        findsOneWidget,
      );

      // Week: Saturday first, today marked; no edit buttons anywhere.
      final days = ['Saturday', 'Sunday', 'Monday', 'Wednesday'];
      final ys = [for (final d in days) tester.getTopLeft(find.text(d)).dy];
      expect([...ys]..sort(), ys);
      expect(find.widgetWithText(StatusBadge, 'Today'), findsOneWidget);
      expect(find.byType(FloatingActionButton), findsNothing);
      expect(find.byIcon(LucideIcons.pencil), findsNothing);
      expect(find.byIcon(LucideIcons.trash2), findsNothing);

      // Upcoming exams with a countdown.
      await tester.scrollUntilVisible(
        find.text('in 7 days'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      expect(
        find.textContaining('Mid-term exam · Sun, 13 Dec'),
        findsOneWidget,
      );

      // Another semester: nothing published.
      await tester.scrollUntilVisible(
        find.widgetWithText(ChoiceChip, '1st'),
        -200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.widgetWithText(ChoiceChip, '1st'));
      await h.settle();
      expect(find.textContaining('not published yet'), findsOneWidget);
    });

    testWidgets('teachers and notices tabs', (tester) async {
      final h = await _student(tester);
      await _tab(h, 'Department');
      await tester.tap(find.widgetWithText(Tab, 'Teachers'));
      await h.settle();
      expect(find.text('Dr. Tanvir Ahmed'), findsOneWidget);
      expect(
        find.text('Associate Professor · cse.tanvir@example.edu'),
        findsOneWidget,
      );

      await tester.tap(find.widgetWithText(Tab, 'Notices'));
      await h.settle();
      await tester.tap(find.text('5th semester class routine published'));
      await h.settle();
      expect(h.location, '${Routes.studentDepartment}/notice/n-new');
      expect(find.text('The routine is now in the app.'), findsOneWidget);
    });

    testWidgets('All departments → another department\'s semester', (
      tester,
    ) async {
      final h = await _student(tester);
      await _tab(h, 'Department');
      await tester.tap(find.widgetWithText(AppButton, 'All departments'));
      await h.settle();
      expect(h.location, Routes.studentAllDepartments);

      await tester.tap(find.text('Electrical and Electronic Engineering'));
      await h.settle();
      expect(h.location, Routes.studentOtherDepartment('d-eee'));
      expect(find.widgetWithText(AppButton, 'All departments'), findsNothing);
      expect(find.widgetWithText(StatusBadge, 'Yours'), findsNothing);

      await tester.tap(find.text('1st semester'));
      await h.settle();
      expect(
        h.location,
        '${Routes.studentOtherDepartment('d-eee')}/semester/1',
      );
      expect(
        _appBarTitle(tester),
        '1st semester | Electrical and Electronic Engineering',
      );
      expect(find.text('EEE 1101 · Electrical Circuits I'), findsOneWidget);

      await tester.tap(find.byType(BackButton));
      await h.settle();
      await tester.tap(find.byType(BackButton));
      await h.settle();
      expect(h.location, Routes.studentAllDepartments);
    });

    testWidgets('student without a department starts on All departments', (
      tester,
    ) async {
      final g = FakeAuthGateway(currentUserId: kStudent.id);
      g.profiles[kStudent.id] = const Profile(
        id: 'u-student',
        name: 'Arif Hossain',
        email: 'student.cse@example.edu',
        role: ProfileRole.student,
      );
      final h = await startApp(
        tester,
        gateway: g,
        db: studentDb(),
        clock: _sunday,
      );
      await _tab(h, 'Department');
      expect(_appBarTitle(tester), 'All departments');
      expect(find.byType(BackButton), findsNothing);
    });
  });

  testWidgets('syllabus text renders headings, bullets, paragraphs', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SyllabusText('# Unit 1\n- One\n* Two\n\nPlain line'),
        ),
      ),
    );
    for (final t in ['Unit 1', 'One', 'Two', 'Plain line']) {
      expect(find.text(t), findsOneWidget);
    }
    expect(find.text('# Unit 1'), findsNothing);
  });

  test('semester page key equality (family cache)', () {
    const a = (deptId: 'x', number: 5);
    const b = (deptId: 'x', number: 5);
    expect(a, b);
    expect(semesterPageProvider(a), semesterPageProvider(b));
  });
}
