import 'package:flutter_test/flutter_test.dart';
import 'package:student_management_app/core/errors/app_exception.dart';
import 'package:student_management_app/data/models/class_schedule.dart';
import 'package:student_management_app/data/models/exam.dart';
import 'package:student_management_app/providers/reminder_provider.dart';
import 'package:student_management_app/providers/syllabus_provider.dart';

import '../helpers.dart';

void main() {
  late TestEnv env;
  setUp(() async => env = await TestEnv.create());

  group('ScheduleProvider', () {
    test('same room at an overlapping time is a clash', () {
      const s = ClassSchedule(
        id: 'new',
        courseCode: 'PSY 112',
        teacherId: 'tch-2',
        day: WeekDay.sunday,
        startMinutes: 10 * 60,
        endMinutes: 11 * 60,
        room: 'room 301',
      );
      expect(env.schedules.findConflict(s), contains('Room 301'));
      expect(
        () => env.schedules.add(s),
        throwsA(isA<ScheduleConflictException>()),
      );
    });

    test('same teacher at an overlapping time is a clash', () {
      const s = ClassSchedule(
        id: 'new',
        courseCode: 'PSY 150',
        teacherId: 'tch-1',
        day: WeekDay.sunday,
        startMinutes: 10 * 60,
        endMinutes: 11 * 60,
        room: 'Room 999',
      );
      expect(env.schedules.findConflict(s), contains('This teacher'));
    });

    test('forCourse matches codes written differently', () {
      expect(env.schedules.forCourse('psy-102'), hasLength(2));
    });
  });

  group('ExamProvider', () {
    test('lists exams of a course and rejects bad times', () async {
      expect(env.exams.forCourse('PSY 112'), hasLength(1));
      expect(env.exams.forCourse('PSY 102'), isEmpty);
      expect(
        () => env.exams.add(
          Exam(
            id: 'bad',
            courseCode: 'PSY 102',
            type: ExamType.finalExam,
            date: DateTime(2099, 1, 1),
            startMinutes: 600,
            endMinutes: 600,
          ),
        ),
        throwsA(isA<ValidationException>()),
      );
    });
  });

  group('SyllabusProvider', () {
    test('one query finds teachers and courses', () {
      final p = SyllabusProvider(
        courses: env.courses,
        schedules: env.schedules,
        teachers: env.teachers,
        exams: env.exams,
      )..setQuery('kamal');
      expect(
        p.teacherResults.single.classes.single.schedule.courseCode,
        'PSY 112',
      );
      expect(p.results, isEmpty);

      p.setQuery('PSY 112');
      expect(p.teacherResults, isEmpty);
      expect(p.results.single.exams.single.type, ExamType.midTerm);
    });
  });

  group('ReminderProvider', () {
    late ReminderProvider reminders;
    setUp(() {
      reminders = ReminderProvider(
        store: env.store,
        notifications: env.notifications,
        schedules: env.schedules,
        courses: env.courses,
        teachers: env.teachers,
      );
    });

    test('course reminder rings N minutes before each class', () async {
      await reminders.toggle('PSY 102'); // Sun & Tue 9:00
      final alarms = env.notifications.scheduled;
      expect(alarms, hasLength(2));
      expect(alarms.first.day, WeekDay.sunday);
      expect(alarms.first.minutes, 8 * 60 + 50);
      await reminders.setMinutesBefore(30);
      expect(env.notifications.scheduled.first.minutes, 8 * 60 + 30);
    });

    test('teacher scope only rings for their own classes', () async {
      reminders.setScope(teacherId: 'tch-2');
      await reminders.setAll(['PSY 102', 'PSY 112'], true);
      expect(env.notifications.scheduled.single.title, contains('PSY 112'));
    });

    test('alarms stop when the routine is cleared (logout)', () async {
      await reminders.toggle('PSY 102');
      env.schedules.clear();
      await Future<void>.delayed(Duration.zero);
      expect(env.notifications.scheduled, isEmpty);
    });
  });
}
