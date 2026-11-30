import 'package:flutter_test/flutter_test.dart';
import 'package:student_management_app/core/errors/app_exception.dart';
import 'package:student_management_app/data/models/class_schedule.dart';
import 'package:student_management_app/data/models/course.dart';
import 'package:student_management_app/data/models/exam.dart';
import 'package:student_management_app/data/repositories/crud_repository.dart';
import 'package:student_management_app/data/services/syllabus_service.dart';

import '../fixtures.dart';

void main() {
  group('Course', () {
    const c = Course(
      code: 'PSY 102',
      title: 'Introduction to Psychology I',
      credit: 3,
      semester: 4,
    );

    test('code search ignores spaces, dashes and case', () {
      for (final q in ['PSY 102', 'psy102', 'Psy-102', '102', 'psychology']) {
        expect(c.matches(q), isTrue, reason: q);
      }
      expect(c.matches('PSY 112'), isFalse);
    });

    test('semester 1–8 maps to year and semester', () {
      expect(c.year, 2);
      expect(c.semesterOfYear, 2);
      expect(c.semesterLabel, '2nd Year · 2nd Sem');
      expect(c.shortSemesterLabel, 'Y2 S2');
    });
  });

  group('Exam', () {
    test('round-trips through JSON like the server sends it', () {
      final e = Fixtures.exams.first;
      final map = e.toMap();
      expect(map['type'], 'mid');
      expect(map['date'], '2099-12-10');
      final back = Exam.fromMap(map);
      expect(back.type, ExamType.midTerm);
      expect(back.date, DateTime(2099, 12, 10));
      expect(Exam.fromMap({...map, 'type': 'final'}).type, ExamType.finalExam);
    });

    test('is upcoming until it ends', () {
      final e = Fixtures.exams.first; // 10 Dec 2099, 10:00–12:00
      expect(e.isUpcoming(DateTime(2099, 12, 10, 11)), isTrue);
      expect(e.isUpcoming(DateTime(2099, 12, 10, 12, 1)), isFalse);
      expect(Exam.formatDate(e.date), 'Thu, 10 Dec 2099');
    });
  });

  group('InMemoryRepository', () {
    test('add, update, delete and errors', () async {
      final repo = InMemoryRepository<Course>(
        idOf: (c) => c.code,
        entityName: 'Course',
      );
      final c = Fixtures.courses.first;
      await repo.add(c);
      expect(() => repo.add(c), throwsA(isA<DuplicateException>()));
      await repo.update(c.copyWith(title: 'Changed'));
      expect((await repo.getById(c.code))!.title, 'Changed');
      await repo.delete(c.code);
      expect(await repo.getAll(), isEmpty);
      expect(() => repo.delete('nope'), throwsA(isA<NotFoundException>()));
    });
  });

  group('SyllabusService (global search)', () {
    const service = SyllabusService();

    test('course code search returns classes and exams', () {
      final r = service.search(
        query: 'psy112',
        courses: Fixtures.courses,
        schedules: Fixtures.schedules,
        teachers: Fixtures.teachers,
        exams: Fixtures.exams,
      );
      expect(r.single.course.code, 'PSY 112');
      expect(r.single.classes.single.teacherName, 'Kamal Hossain');
      expect(r.single.examsOf(ExamType.midTerm), hasLength(1));
      expect(r.single.examsOf(ExamType.finalExam), isEmpty);
    });

    test('empty query lists the whole syllabus by semester', () {
      final r = service.search(
        query: '  ',
        courses: Fixtures.courses.reversed.toList(),
        schedules: Fixtures.schedules,
        teachers: Fixtures.teachers,
      );
      expect(r.map((o) => o.course.code), ['PSY 102', 'PSY 112', 'PSY 150']);
    });

    test('teacher name search returns their full weekly routine', () {
      final r = service.searchTeachers(
        query: 'rahima',
        teachers: Fixtures.teachers,
        schedules: Fixtures.schedules,
        courses: Fixtures.courses,
      );
      expect(r.single.teacher.id, 'tch-1');
      // Sat → Fri order.
      expect(r.single.classes.map((c) => c.schedule.day), [
        WeekDay.saturday,
        WeekDay.sunday,
        WeekDay.tuesday,
      ]);
      expect(
        r.single.classes.first.course!.title,
        'Introduction to Psychology II',
      );
      expect(
        service.searchTeachers(
          query: '',
          teachers: Fixtures.teachers,
          schedules: Fixtures.schedules,
          courses: Fixtures.courses,
        ),
        isEmpty,
      );
    });
  });
}
