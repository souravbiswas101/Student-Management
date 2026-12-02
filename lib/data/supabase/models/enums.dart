/// Postgres enums from supabase/migrations, with their database spellings.
library;

enum ProfileRole {
  centralAdmin('central_admin', 'Central admin'),
  labAdmin('lab_admin', 'Lab admin'),
  student('student', 'Student');

  const ProfileRole(this.db, this.label);

  final String db;
  final String label;

  static ProfileRole fromDb(String value) => values.firstWhere(
    (r) => r.db == value,
    orElse: () => throw FormatException('Unknown role "$value"'),
  );
}

enum CourseType {
  theory('theory', 'Theory'),
  lab('lab', 'Lab');

  const CourseType(this.db, this.label);

  final String db;
  final String label;

  static CourseType fromDb(String value) => values.firstWhere(
    (t) => t.db == value,
    orElse: () => throw FormatException('Unknown course type "$value"'),
  );
}

enum RoutineType {
  classRoutine('class', 'Class routine'),
  midTerm('mid_term', 'Mid-term exam'),
  finalExam('final', 'Final exam');

  const RoutineType(this.db, this.label);

  final String db;
  final String label;

  bool get isExam => this != classRoutine;

  static RoutineType fromDb(String value) => values.firstWhere(
    (t) => t.db == value,
    orElse: () => throw FormatException('Unknown routine type "$value"'),
  );
}
