import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:student_management_app/app_v2/features/central_admin/departments/department_form.dart';
import 'package:student_management_app/app_v2/features/shared/app_bottom_nav.dart';
import 'package:student_management_app/app_v2/features/shared/stat_tile.dart';
import 'package:student_management_app/app_v2/routes.dart';
import 'package:student_management_app/core/widgets/widgets.dart';
import 'package:student_management_app/data/supabase/models/models.dart';

import 'fake_supabase.dart';
import 'harness.dart';

Future<AppHarness> _asAdmin(WidgetTester tester, [FakeSupabase? db]) =>
    startApp(
      tester,
      gateway: FakeAuthGateway(currentUserId: kAdmin.id),
      db: db,
    );

Future<void> _openDepartments(AppHarness h) async {
  await h.tester.tap(
    find.descendant(
      of: find.byType(AppBottomNav),
      matching: find.text('Departments'),
    ),
  );
  await h.settle();
}

Finder _stat(String label, String value) => find.descendant(
  of: find.widgetWithText(StatTile, label),
  matching: find.text(value),
);

Finder _sheetField(String label) => find.descendant(
  of: find.byType(BottomSheetForm<Department>),
  matching: find.byWidgetPredicate(
    (w) => w is AppTextField && w.label == label,
  ),
);

Future<void> _fill(WidgetTester tester, String label, String text) =>
    tester.enterText(
      find.descendant(
        of: _sheetField(label),
        matching: find.byType(TextFormField),
      ),
      text,
    );

void main() {
  group('rules', () {
    test('code must be 2–12 capitals/digits/dashes and unique', () {
      final taken = {'CSE': 'Computer Science and Engineering'};
      expect(DepartmentRules.code('', taken), contains('Enter'));
      expect(DepartmentRules.code('C', taken), contains('2–12'));
      expect(DepartmentRules.code('cse', taken), contains('capital'));
      expect(
        DepartmentRules.code('CSE', taken),
        'CSE is already used by Computer Science and Engineering',
      );
      expect(DepartmentRules.code('PHY-2', taken), isNull);
    });

    test('delete reason lists what is left', () {
      const empty = DepartmentSummary(
        department: Department(id: 'x', name: 'X', code: 'XX'),
      );
      expect(empty.deleteBlockedReason, isNull);
      const full = DepartmentSummary(
        department: Department(id: 'x', name: 'X', code: 'XX'),
        studentCount: 1,
        teacherCount: 10,
        labAdmins: [LabAdminRef(id: 'a', name: 'A', email: 'a@x.edu')],
      );
      expect(
        full.deleteBlockedReason,
        startsWith('It still has 1 lab admin, 1 student and 10 teachers.'),
      );
    });
  });

  testWidgets('dashboard: three stats and departments missing a lab admin', (
    tester,
  ) async {
    final db = FakeSupabase()..studentsWithoutDepartment = 3;
    final h = await _asAdmin(tester, db);
    expect(h.location, Routes.centralDashboard);

    expect(_stat('Departments', '3'), findsOneWidget);
    expect(_stat('Students', '535'), findsOneWidget);
    expect(_stat('Lab admins', '1'), findsOneWidget);

    expect(find.text('Business Administration'), findsOneWidget);
    expect(find.text('Electrical and Electronic Engineering'), findsOneWidget);
    expect(find.text('Computer Science and Engineering'), findsNothing);

    await tester.tap(find.text('Electrical and Electronic Engineering'));
    await h.settle();
    expect(h.location, Routes.centralDepartmentDetail('d-eee'));
  });

  testWidgets('departments list: code, students, lab admin or amber badge', (
    tester,
  ) async {
    final h = await _asAdmin(tester);
    await _openDepartments(h);

    expect(find.text('412 students · Nusrat Jahan'), findsOneWidget);
    expect(find.text('120 students'), findsOneWidget);
    final badges = tester.widgetList<StatusBadge>(find.byType(StatusBadge));
    expect(badges.map((b) => b.label), ['No lab admin', 'No lab admin']);
    expect(badges.every((b) => b.tone == StatusTone.warning), isTrue);
  });

  testWidgets('add department: validation, upper-casing, duplicate, save', (
    tester,
  ) async {
    final db = FakeSupabase();
    final h = await _asAdmin(tester, db);
    await _openDepartments(h);

    await tester.tap(find.widgetWithText(FloatingActionButton, 'Add'));
    await h.settle();
    expect(find.text('Add department'), findsWidgets);

    // Empty submit.
    await tester.tap(find.widgetWithText(FilledButton, 'Add department'));
    await h.settle();
    expect(find.text('Enter the department name'), findsOneWidget);
    expect(find.text('Enter a short code, e.g. CSE'), findsOneWidget);

    // Lower case is upper-cased as typed; existing code is refused.
    await _fill(tester, 'Name', 'Computer Science Again');
    await _fill(tester, 'Code', 'cse');
    await tester.tap(find.widgetWithText(FilledButton, 'Add department'));
    await h.settle();
    expect(
      find.text('CSE is already used by Computer Science and Engineering'),
      findsOneWidget,
    );

    await _fill(tester, 'Name', 'Physics');
    await _fill(tester, 'Code', 'phy');
    await _fill(tester, 'Description', 'Matter and energy.');
    await tester.tap(find.widgetWithText(FilledButton, 'Add department'));
    await h.settle();

    expect(db.departments.last.code, 'PHY');
    expect(db.departments.last.description, 'Matter and energy.');
    expect(find.text('PHY added with semesters 1–8'), findsOneWidget);
    expect(find.text('Physics'), findsOneWidget);
  });

  testWidgets('server duplicate error shows inside the sheet', (tester) async {
    final db = FakeSupabase();
    final h = await _asAdmin(tester, db);
    await _openDepartments(h);
    // Someone else adds MATH after the list was loaded.
    db.departments.add(FakeDepartment(id: 'd-m', name: 'Maths', code: 'MATH'));

    await tester.tap(find.widgetWithText(FloatingActionButton, 'Add'));
    await h.settle();
    await _fill(tester, 'Name', 'Mathematics');
    await _fill(tester, 'Code', 'MATH');
    await tester.tap(find.widgetWithText(FilledButton, 'Add department'));
    await h.settle();
    expect(find.text('Code MATH is already in use.'), findsOneWidget);
  });

  testWidgets('detail: lab admin, numbers, delete blocked with reason', (
    tester,
  ) async {
    final h = await _asAdmin(tester);
    await _openDepartments(h);
    await tester.tap(find.text('Computer Science and Engineering'));
    await h.settle();

    expect(h.location, Routes.centralDepartmentDetail('d-cse'));
    expect(find.text('Nusrat Jahan'), findsOneWidget);
    expect(find.text('labadmin.cse@example.edu'), findsOneWidget);
    expect(find.text('412'), findsOneWidget);
    expect(
      find.textContaining('It still has 1 lab admin, 412 students'),
      findsOneWidget,
    );

    await tester.scrollUntilVisible(
      find.widgetWithText(AppButton, 'Delete department'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    final delete = tester.widget<AppButton>(
      find.widgetWithText(AppButton, 'Delete department'),
    );
    expect(delete.onPressed, isNull);
  });

  testWidgets('detail: edit, then delete an empty department', (tester) async {
    final db = FakeSupabase();
    final h = await _asAdmin(tester, db);
    h.router.go(Routes.centralDepartmentDetail('d-eee'));
    await h.settle();

    expect(find.textContaining('No lab admin yet'), findsOneWidget);

    await tester.tap(find.byTooltip('Edit department'));
    await h.settle();
    await _fill(tester, 'Name', 'Electrical Engineering');
    await tester.tap(find.widgetWithText(FilledButton, 'Save changes'));
    await h.settle();
    expect(
      db.departments.firstWhere((d) => d.id == 'd-eee').name,
      'Electrical Engineering',
    );
    expect(find.text('Electrical Engineering'), findsOneWidget);

    await tester.ensureVisible(
      find.widgetWithText(AppButton, 'Delete department'),
    );
    await tester.tap(find.widgetWithText(AppButton, 'Delete department'));
    await h.settle();
    expect(find.text('Delete EEE?'), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.widgetWithText(FilledButton, 'Delete'),
      ),
    );
    await h.settle();

    expect(db.departments.any((d) => d.id == 'd-eee'), isFalse);
    expect(h.location, Routes.centralDepartments);
    expect(find.text('EEE deleted'), findsOneWidget);
  });

  testWidgets('database refusal is shown with its reason', (tester) async {
    final db = FakeSupabase();
    final h = await _asAdmin(tester, db);
    h.router.go(Routes.centralDepartmentDetail('d-eee'));
    await h.settle();
    // Data appears after the screen loaded (e.g. a teacher was just added).
    db.departments.firstWhere((d) => d.id == 'd-eee').teachers = 1;

    await tester.ensureVisible(
      find.widgetWithText(AppButton, 'Delete department'),
    );
    await tester.tap(find.widgetWithText(AppButton, 'Delete department'));
    await h.settle();
    await tester.tap(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.widgetWithText(FilledButton, 'Delete'),
      ),
    );
    await h.settle();
    expect(find.text('Can\'t delete EEE'), findsOneWidget);
    expect(find.textContaining('it still has data'), findsOneWidget);
  });

  testWidgets('a lab admin cannot open central admin department pages', (
    tester,
  ) async {
    final h = await startApp(
      tester,
      gateway: FakeAuthGateway(currentUserId: kLab.id),
    );
    h.router.go(Routes.centralDepartmentDetail('d-cse'));
    await h.settle();
    expect(h.location, Routes.labDashboard);
  });
}
