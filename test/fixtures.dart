import 'package:student_management_app/data/models/class_schedule.dart';
import 'package:student_management_app/data/models/course.dart';
import 'package:student_management_app/data/models/exam.dart';
import 'package:student_management_app/data/models/teacher.dart';

/// Small Psychology-department data set used by the tests.
class Fixtures {
  Fixtures._();

  static const dept = 'Department of Psychology';

  static const teachers = [
    Teacher(
      id: 'tch-1',
      name: 'Dr. Rahima Khatun',
      email: 'rahima@psy.edu',
      department: dept,
      designation: 'Professor',
    ),
    Teacher(
      id: 'tch-2',
      name: 'Kamal Hossain',
      email: 'kamal@psy.edu',
      department: dept,
    ),
  ];

  static const courses = [
    Course(
      code: 'PSY 102',
      title: 'Introduction to Psychology I',
      credit: 3,
      semester: 1,
    ),
    Course(
      code: 'PSY 112',
      title: 'Developmental Psychology I',
      credit: 3,
      semester: 1,
    ),
    Course(
      code: 'PSY 150',
      title: 'Introduction to Psychology II',
      credit: 3,
      semester: 2,
    ),
  ];

  static const schedules = [
    ClassSchedule(
      id: 'sch-1',
      courseCode: 'PSY 102',
      teacherId: 'tch-1',
      day: WeekDay.sunday,
      startMinutes: 9 * 60,
      endMinutes: 10 * 60 + 30,
      room: 'Room 301',
    ),
    ClassSchedule(
      id: 'sch-2',
      courseCode: 'PSY 102',
      teacherId: 'tch-1',
      day: WeekDay.tuesday,
      startMinutes: 9 * 60,
      endMinutes: 10 * 60 + 30,
      room: 'Room 301',
    ),
    ClassSchedule(
      id: 'sch-3',
      courseCode: 'PSY 112',
      teacherId: 'tch-2',
      day: WeekDay.monday,
      startMinutes: 11 * 60,
      endMinutes: 12 * 60,
      room: 'Room 302',
    ),
    ClassSchedule(
      id: 'sch-4',
      courseCode: 'PSY 150',
      teacherId: 'tch-1',
      day: WeekDay.saturday,
      startMinutes: 14 * 60,
      endMinutes: 15 * 60,
      room: 'Lab 1',
    ),
  ];

  /// PSY 112 has a mid term only.
  static final exams = [
    Exam(
      id: 'exm-1',
      courseCode: 'PSY 112',
      type: ExamType.midTerm,
      date: DateTime(2099, 12, 10),
      startMinutes: 10 * 60,
      endMinutes: 12 * 60,
      room: 'Hall 1',
    ),
  ];
}
