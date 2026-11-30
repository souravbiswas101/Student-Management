import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:student_management_app/core/services/notification_service.dart';
import 'package:student_management_app/data/models/course.dart';
import 'package:student_management_app/data/models/class_schedule.dart';
import 'package:student_management_app/data/repositories/crud_repository.dart';
import 'package:student_management_app/features/admin/upload/csv_upload_screen.dart';
import 'package:student_management_app/providers/course_provider.dart';
import 'package:student_management_app/providers/reminder_provider.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'helpers.dart';

/// A repository whose getAll() answers only when the test says so.
class _SlowRepository extends InMemoryRepository<Course> {
  _SlowRepository() : super(idOf: (c) => c.code, entityName: 'Course');

  final pending = <Completer<List<Course>>>[];

  @override
  Future<List<Course>> getAll() {
    final c = Completer<List<Course>>();
    pending.add(c);
    return c.future;
  }
}

class _BrokenNotifications extends FakeNotificationService {
  @override
  Future<void> replaceAll(List<WeeklyReminder> reminders) async =>
      throw StateError('exact alarms not permitted');
}

const _psy = Course(code: 'PSY 102', title: 'A', credit: 3, semester: 1);
const _cse = Course(code: 'CSE 101', title: 'B', credit: 3, semester: 1);

void main() {
  group('class alarms use Bangladesh time', () {
    late tz.Location dhaka;
    setUpAll(() {
      tzdata.initializeTimeZones();
      dhaka = tz.getLocation(routineTimeZone);
    });

    test('a Sunday 9:00 class rings at 9:00 Dhaka = 03:00 UTC', () {
      // Sunday 29 Nov 2026, 08:00 in Dhaka.
      final now = tz.TZDateTime(dhaka, 2026, 11, 29, 8);
      final at = nextWeeklyInstance(WeekDay.sunday, 9 * 60, now);
      expect(at, tz.TZDateTime(dhaka, 2026, 11, 29, 9));
      expect(at.toUtc(), DateTime.utc(2026, 11, 29, 3));
    });

    test('works from a phone set to UTC (same instant, Dhaka wall time)', () {
      // 22:00 UTC Saturday is already 04:00 Sunday in Dhaka.
      final utcNow = DateTime.utc(2026, 11, 28, 22);
      final now = tz.TZDateTime.from(utcNow, dhaka);
      final at = nextWeeklyInstance(WeekDay.sunday, 9 * 60, now);
      expect(at.toUtc(), DateTime.utc(2026, 11, 29, 3));
    });

    test('a time already passed today moves to next week', () {
      final now = tz.TZDateTime(dhaka, 2026, 11, 29, 9, 30);
      final at = nextWeeklyInstance(WeekDay.sunday, 9 * 60, now);
      expect(at, tz.TZDateTime(dhaka, 2026, 12, 6, 9));
    });
  });

  test('a failing alarm update does not throw from toggle()', () async {
    final env = await TestEnv.create();
    final reminders = ReminderProvider(
      store: env.store,
      notifications: _BrokenNotifications(),
      schedules: env.schedules,
      courses: env.courses,
      teachers: env.teachers,
    );
    addTearDown(reminders.dispose);
    await reminders.toggle('PSY 102'); // used to throw / go unhandled
    expect(reminders.isEnabled('PSY 102'), isTrue);
    expect(reminders.syncError, contains('exact alarms not permitted'));
    // Listener-triggered syncs (routine changed) are safe too.
    env.schedules.clear();
    await Future<void>.delayed(Duration.zero);
  });

  group('CrudProvider ignores answers that arrive too late', () {
    test(
      'a load from before clear() (logout / other department) is dropped',
      () async {
        final repo = _SlowRepository();
        final courses = CourseProvider(repo);
        final oldLoad = courses.load(); // department A
        courses.clear(); // main admin opens department B
        final newLoad = courses.load();
        repo.pending[1].complete([_cse]); // B answers first
        repo.pending[0].complete([_psy]); // A answers late
        await Future.wait([oldLoad, newLoad]);
        expect(courses.items.map((c) => c.code), ['CSE 101']);
        expect(courses.isLoading, isFalse);
      },
    );

    test('the newest of two loads wins', () async {
      final repo = _SlowRepository();
      final courses = CourseProvider(repo);
      final first = courses.load();
      final second = courses.load();
      repo.pending[1].complete([_cse]);
      repo.pending[0].complete([_psy]);
      await Future.wait([first, second]);
      expect(courses.items.single.code, 'CSE 101');
    });
  });

  test('upload size: files over 3 MB are refused before sending', () {
    expect(uploadSizeError('a.pdf', 3 * 1024 * 1024), isNull);
    final msg = uploadSizeError('big.pdf', 5 * 1024 * 1024);
    expect(msg, contains('big.pdf is 5.0 MB'));
    expect(msg, contains('3 MB'));
    // base64 of the largest allowed file still fits Vercel's 4.5 MB.
    expect(maxUploadBytes * 4 / 3, lessThan(4.5 * 1024 * 1024));
  });
}
