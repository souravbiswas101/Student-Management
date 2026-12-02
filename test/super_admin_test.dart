import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:student_management_app/app_v2/features/shared/app_bottom_nav.dart';
import 'package:student_management_app/core/widgets/widgets.dart';
import 'package:student_management_app/data/models/department.dart';

import 'fake_backend.dart';
import 'widget_test.dart' show login, startApp;

Future<FakeBackend> _asMainAdmin(WidgetTester tester) async {
  final server = FakeBackend();
  await startApp(tester, server);
  await login(tester, 'owner@uni.edu', 'owner12');
  return server;
}

Future<void> _tab(WidgetTester tester, String label) async {
  await tester.tap(
    find.descendant(of: find.byType(AppBottomNav), matching: find.text(label)),
  );
  await tester.pumpAndSettle();
}

Finder _sheetField(String label) => find.descendant(
  of: find.byWidgetPredicate((w) => w is AppTextField && w.label == label),
  matching: find.byType(TextFormField),
);

void main() {
  testWidgets('main admin home: only Departments and Accounts', (tester) async {
    await _asMainAdmin(tester);
    final nav = tester.widget<AppBottomNav>(find.byType(AppBottomNav));
    expect(nav.items.map((i) => i.label), ['Departments', 'Accounts']);

    // No department work, no refresh buttons, no second add button.
    expect(find.text('Open & manage'), findsNothing);
    expect(find.byTooltip('Refresh'), findsNothing);
    expect(find.text('Add department'), findsOneWidget);
    expect(find.byTooltip('Search all departments'), findsNothing);

    // PSY already has a lab admin (the fake's admin@psy.edu).
    expect(find.textContaining('Lab admin: Main Admin'), findsOneWidget);
  });

  testWidgets('add a department → assign its lab admin from the list', (
    tester,
  ) async {
    final server = await _asMainAdmin(tester);
    await tester.tap(
      find.widgetWithText(FloatingActionButton, 'Add department'),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      _sheetField('Name'),
      'Computer Science and Engineering',
    );
    await tester.enterText(_sheetField('Code'), 'cse');
    await tester.tap(find.widgetWithText(FilledButton, 'Add department'));
    await tester.pumpAndSettle();

    // The new department opens with "Lab admin for CSE" right away.
    expect(find.text('Lab admin for CSE'), findsOneWidget);
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Sadia Islam').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Make lab admin'));
    await tester.pumpAndSettle();

    expect(server.accountRole('sadia@psy.edu'), 'admin');
    expect(find.text('Sadia Islam'), findsOneWidget);
    expect(find.text('Change lab admin'), findsOneWidget);

    // Back in the list: the new department shows its lab admin.
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.textContaining('Lab admin: Sadia Islam'), findsOneWidget);
    expect(server.departments.last['code'], 'CSE');
  });

  testWidgets('one lab admin per department: replacing asks first', (
    tester,
  ) async {
    final server = await _asMainAdmin(tester);
    await tester.tap(find.text(server.departments.first['name'] as String));
    await tester.pumpAndSettle();
    expect(find.text('Main Admin'), findsOneWidget); // admin@psy.edu

    await tester.tap(find.widgetWithText(AppButton, 'Change lab admin'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Sadia Islam').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Make lab admin'));
    await tester.pumpAndSettle();

    expect(find.text('Replace the lab admin?'), findsOneWidget);
    expect(
      find.textContaining('PSY already has a lab admin (Main Admin)'),
      findsOneWidget,
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Replace'));
    await tester.pumpAndSettle();

    expect(server.accountRole('sadia@psy.edu'), 'admin');
    expect(server.accountRole('admin@psy.edu'), 'student');
    expect(find.text('Sadia Islam'), findsOneWidget);
    expect(find.text('Main Admin'), findsNothing);
  });

  testWidgets('accounts: accept a new registration', (tester) async {
    final server = FakeBackend();
    await startApp(tester, server);
    // Someone registers…
    await tester.tap(find.byKey(const Key('open-register')));
    await tester.pumpAndSettle();
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Nabila Rahman');
    await tester.enterText(fields.at(1), 'nabila@gmail.com');
    await tester.enterText(fields.at(2), 'secret12');
    await tester.enterText(fields.at(3), 'secret12');
    await tester.tap(find.widgetWithText(FilledButton, 'Create account'));
    await tester.pumpAndSettle();
    expect(find.text('Waiting for approval'), findsOneWidget);
    await tester.tap(find.widgetWithText(AppButton, 'Log out'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Log out'));
    await tester.pumpAndSettle();

    // …the main admin accepts it.
    await login(tester, 'owner@uni.edu', 'owner12');
    await _tab(tester, 'Accounts');
    expect(find.text('Waiting · 1'), findsOneWidget);
    expect(find.text('Nabila Rahman'), findsOneWidget);
    await tester.tap(find.widgetWithText(AppButton, 'Accept'));
    await tester.pumpAndSettle();

    expect(server.isApproved('nabila@gmail.com'), isTrue);
    expect(find.text('Nabila Rahman accepted'), findsOneWidget);
    expect(find.text('Waiting · 0'), findsOneWidget);
  });

  test('department list carries the lab admin names', () {
    final d = Department.fromMap({
      'id': 2,
      'code': 'CSE',
      'name': 'CSE',
      'hasAdmin': true,
      'adminNames': ['Rafi'],
    });
    expect(d.adminNames, ['Rafi']);
  });
}
