import 'class_schedule.dart';

enum ExamType {
  midTerm('mid', 'Mid term'),
  finalExam('final', 'Final exam');

  const ExamType(this.apiName, this.label);

  /// Value sent to / received from the server.
  final String apiName;
  final String label;

  static ExamType fromApi(String v) =>
      values.firstWhere((t) => t.apiName == v, orElse: () => midTerm);
}

/// A mid-term or final exam of one course.
class Exam {
  const Exam({
    required this.id,
    required this.courseCode,
    required this.type,
    required this.date,
    required this.startMinutes,
    required this.endMinutes,
    this.room = '',
    this.note = '',
  });

  final String id;
  final String courseCode;
  final ExamType type;

  /// Only the date part is used.
  final DateTime date;
  final int startMinutes;
  final int endMinutes;
  final String room;
  final String note;

  String get timeRange =>
      '${ClassSchedule.formatMinutes(startMinutes)} - '
      '${ClassSchedule.formatMinutes(endMinutes)}';

  DateTime get startsAt => DateTime(
    date.year,
    date.month,
    date.day,
    startMinutes ~/ 60,
    startMinutes % 60,
  );

  /// True until the exam has ended.
  bool isUpcoming([DateTime? now]) => DateTime(
    date.year,
    date.month,
    date.day,
    endMinutes ~/ 60,
    endMinutes % 60,
  ).isAfter(now ?? DateTime.now());

  /// "2026-12-10"
  static String formatIsoDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  static const _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  static const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  /// "Thu, 10 Dec 2026"
  static String formatDate(DateTime d) =>
      '${_weekdays[d.weekday - 1]}, ${d.day} ${_months[d.month - 1]} ${d.year}';

  Exam copyWith({
    String? id,
    String? courseCode,
    ExamType? type,
    DateTime? date,
    int? startMinutes,
    int? endMinutes,
    String? room,
    String? note,
  }) => Exam(
    id: id ?? this.id,
    courseCode: courseCode ?? this.courseCode,
    type: type ?? this.type,
    date: date ?? this.date,
    startMinutes: startMinutes ?? this.startMinutes,
    endMinutes: endMinutes ?? this.endMinutes,
    room: room ?? this.room,
    note: note ?? this.note,
  );

  Map<String, dynamic> toMap() => {
    'id': id,
    'courseCode': courseCode,
    'type': type.apiName,
    'date': formatIsoDate(date),
    'startMinutes': startMinutes,
    'endMinutes': endMinutes,
    'room': room,
    'note': note,
  };

  factory Exam.fromMap(Map<String, dynamic> map) => Exam(
    id: map['id'] as String,
    courseCode: map['courseCode'] as String,
    type: ExamType.fromApi(map['type'] as String),
    date: DateTime.parse(map['date'] as String),
    startMinutes: (map['startMinutes'] as num).toInt(),
    endMinutes: (map['endMinutes'] as num).toInt(),
    room: map['room'] as String? ?? '',
    note: map['note'] as String? ?? '',
  );
}
