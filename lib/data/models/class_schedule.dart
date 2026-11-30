/// Days a class can be held on.
enum WeekDay {
  saturday('Sat'),
  sunday('Sun'),
  monday('Mon'),
  tuesday('Tue'),
  wednesday('Wed'),
  thursday('Thu'),
  friday('Fri');

  const WeekDay(this.short);
  final String short;

  String get label => name[0].toUpperCase() + name.substring(1);

  /// Same day as Dart's `DateTime.weekday` (Mon=1 … Sun=7).
  int get dateTimeWeekday => switch (this) {
    WeekDay.monday => DateTime.monday,
    WeekDay.tuesday => DateTime.tuesday,
    WeekDay.wednesday => DateTime.wednesday,
    WeekDay.thursday => DateTime.thursday,
    WeekDay.friday => DateTime.friday,
    WeekDay.saturday => DateTime.saturday,
    WeekDay.sunday => DateTime.sunday,
  };

  WeekDay get previous => WeekDay.values[(index - 1) % WeekDay.values.length];
}

/// One class slot: which teacher takes which course, on which day/time/room.
/// This is what students see when they search a course.
class ClassSchedule {
  const ClassSchedule({
    required this.id,
    required this.courseCode,
    required this.teacherId,
    required this.day,
    required this.startMinutes,
    required this.endMinutes,
    required this.room,
  });

  final String id;
  final String courseCode;
  final String teacherId;
  final WeekDay day;

  /// Minutes from midnight, e.g. 9:30 AM = 570.
  final int startMinutes;
  final int endMinutes;
  final String room;

  String get timeRange =>
      '${formatMinutes(startMinutes)} - ${formatMinutes(endMinutes)}';

  static String formatMinutes(int minutes) {
    final h24 = minutes ~/ 60;
    final m = minutes % 60;
    final period = h24 >= 12 ? 'PM' : 'AM';
    final h12 = h24 % 12 == 0 ? 12 : h24 % 12;
    return '$h12:${m.toString().padLeft(2, '0')} $period';
  }

  ClassSchedule copyWith({
    String? courseCode,
    String? teacherId,
    WeekDay? day,
    int? startMinutes,
    int? endMinutes,
    String? room,
  }) {
    return ClassSchedule(
      id: id,
      courseCode: courseCode ?? this.courseCode,
      teacherId: teacherId ?? this.teacherId,
      day: day ?? this.day,
      startMinutes: startMinutes ?? this.startMinutes,
      endMinutes: endMinutes ?? this.endMinutes,
      room: room ?? this.room,
    );
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'courseCode': courseCode,
    'teacherId': teacherId,
    'day': day.name,
    'startMinutes': startMinutes,
    'endMinutes': endMinutes,
    'room': room,
  };

  factory ClassSchedule.fromMap(Map<String, dynamic> map) => ClassSchedule(
    id: map['id'] as String,
    courseCode: map['courseCode'] as String,
    teacherId: map['teacherId'] as String,
    day: WeekDay.values.byName(map['day'] as String),
    startMinutes: map['startMinutes'] as int,
    endMinutes: map['endMinutes'] as int,
    room: map['room'] as String,
  );
}

extension WeekDayX on WeekDay {
  /// Converts Dart's `DateTime.weekday` (Mon=1 … Sun=7) to [WeekDay].
  static WeekDay fromDateTime(DateTime date) => switch (date.weekday) {
    DateTime.saturday => WeekDay.saturday,
    DateTime.sunday => WeekDay.sunday,
    DateTime.monday => WeekDay.monday,
    DateTime.tuesday => WeekDay.tuesday,
    DateTime.wednesday => WeekDay.wednesday,
    DateTime.thursday => WeekDay.thursday,
    _ => WeekDay.friday,
  };
}

extension ClassScheduleX on ClassSchedule {
  /// True if both slots are on the same day and their times overlap.
  bool overlaps(ClassSchedule other) =>
      day == other.day &&
      startMinutes < other.endMinutes &&
      other.startMinutes < endMinutes;
}
