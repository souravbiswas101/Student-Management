/// Pure routine helpers (no Flutter), shared by the student and lab admin
/// screens. Days are ISO weekdays: 1 = Monday … 6 = Saturday, 7 = Sunday.
/// All "now" values are Asia/Dhaka wall-clock times (see toDhaka).
library;

import '../../data/supabase/models/models.dart';
import 'formatting.dart';

/// Bangladesh week: Saturday first, Friday last.
const weekDays = [6, 7, 1, 2, 3, 4, 5];

/// Position of an ISO day in [weekDays].
int weekPosition(int isoDay) => weekDays.indexOf(isoDay);

class NowNext {
  const NowNext({this.now, this.next, this.nextInDays = 0});

  /// The class running right now, if any.
  final RoutineEntry? now;

  /// The next class: later today, or the first one of the next day that
  /// has classes.
  final RoutineEntry? next;

  /// 0 = today, 1 = tomorrow, …
  final int nextInDays;
}

/// What is running now and what comes next, from a class routine.
NowNext nowAndNext(List<RoutineEntry> classes, DateTime dhakaNow) {
  final minute = dhakaNow.hour * 60 + dhakaNow.minute;
  List<RoutineEntry> on(int day) => [
    for (final e in classes)
      if (e.dayOfWeek == day) e,
  ]..sort((a, b) => a.startTime.compareTo(b.startTime));

  final today = on(dhakaNow.weekday);
  RoutineEntry? now;
  for (final e in today) {
    if (e.startTime.minutesOfDay <= minute && minute < e.endTime.minutesOfDay) {
      now = e;
      break;
    }
  }
  for (final e in today) {
    if (e.startTime.minutesOfDay > minute) {
      return NowNext(now: now, next: e);
    }
  }
  for (var k = 1; k <= 7; k++) {
    final day = (dhakaNow.weekday - 1 + k) % 7 + 1;
    final list = on(day);
    if (list.isNotEmpty) {
      return NowNext(now: now, next: list.first, nextInDays: k);
    }
  }
  return NowNext(now: now);
}

bool _overlaps(RoutineEntry a, RoutineEntry b) =>
    a.startTime.minutesOfDay < b.endTime.minutesOfDay &&
    b.startTime.minutesOfDay < a.endTime.minutesOfDay;

bool _sameSlot(RoutineEntry a, RoutineEntry b) => a.dayOfWeek != null
    ? a.dayOfWeek == b.dayOfWeek
    : a.examDate != null &&
          b.examDate != null &&
          dateOnly(a.examDate!) == dateOnly(b.examDate!);

/// "Sunday 10:00–11:00" or "Sun 13 Dec 10:00–11:30" (same as the database).
String slotLabel(RoutineEntry e) {
  final when = e.dayOfWeek != null
      ? weekdayName(e.dayOfWeek!)
      : '${weekdayShort(e.examDate!.weekday)} '
            '${e.examDate!.day.toString().padLeft(2, '0')} '
            '${monthShort(e.examDate!.month)}';
  return '$when ${e.startTime.toDb()}–${e.endTime.toDb()}';
}

/// Quick check against the entries already in this routine, so the form
/// can warn before saving. The database checks other semesters, rooms and
/// teachers too (and has the final say). Null when fine.
String? localClash(
  RoutineEntry draft,
  List<RoutineEntry> existing,
  Map<String, String> courseCodes,
) {
  if (draft.endTime.compareTo(draft.startTime) <= 0) {
    return 'The end time must be after the start time.';
  }
  for (final e in existing) {
    if (e.id != null && e.id == draft.id) continue;
    if (!_sameSlot(e, draft) || !_overlaps(e, draft)) continue;
    final code = courseCodes[e.courseId] ?? 'another course';
    return 'This semester already has $code on ${slotLabel(e)}.';
  }
  return null;
}

/// Teacher of each course this session, from course assignments.
Map<String, String> teacherNames(
  List<CourseAssignment> assignments,
  List<Teacher> teachers,
) {
  final byId = {for (final t in teachers) t.id: t.name};
  return {
    for (final a in assignments)
      if (byId[a.teacherId] != null) a.courseId: byId[a.teacherId]!,
  };
}
