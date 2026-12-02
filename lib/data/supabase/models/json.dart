/// Small helpers for reading PostgREST JSON.
library;

typedef Json = Map<String, dynamic>;

/// Bangladesh has no daylight saving: always UTC+6.
const dhakaOffset = Duration(hours: 6);

/// The wall-clock time in Dhaka at [instant], whatever the phone's time
/// zone. The result is a plain (non-UTC) DateTime: use its fields
/// (weekday, hour, day) for "today" and "now".
DateTime toDhaka(DateTime instant) {
  final t = instant.toUtc().add(dhakaOffset);
  return DateTime(
    t.year,
    t.month,
    t.day,
    t.hour,
    t.minute,
    t.second,
    t.millisecond,
  );
}

/// Inverse of [toDhaka]: a Dhaka wall-clock time → the UTC instant.
DateTime dhakaToUtc(DateTime wall) => DateTime.utc(
  wall.year,
  wall.month,
  wall.day,
  wall.hour,
  wall.minute,
  wall.second,
  wall.millisecond,
).subtract(dhakaOffset);

/// "Now" as Dhaka wall-clock time.
DateTime dhakaNow() => toDhaka(DateTime.now());

/// timestamptz → Dhaka wall-clock time.
DateTime? parseTimestamp(Object? v) =>
    v == null ? null : toDhaka(DateTime.parse(v as String));

/// `date` column ("2026-12-13") → local midnight.
DateTime? parseDate(Object? v) {
  if (v == null) return null;
  final p = (v as String).split('-').map(int.parse).toList();
  return DateTime(p[0], p[1], p[2]);
}

String? formatDate(DateTime? d) => d == null
    ? null
    : '${d.year.toString().padLeft(4, '0')}-'
          '${d.month.toString().padLeft(2, '0')}-'
          '${d.day.toString().padLeft(2, '0')}';

/// Postgres `time` without a date, e.g. 09:30.
class ClockTime implements Comparable<ClockTime> {
  const ClockTime(this.hour, this.minute)
    : assert(hour >= 0 && hour < 24),
      assert(minute >= 0 && minute < 60);

  /// Accepts "HH:MM" or "HH:MM:SS".
  factory ClockTime.parse(String value) {
    final p = value.split(':');
    return ClockTime(int.parse(p[0]), int.parse(p[1]));
  }

  final int hour;
  final int minute;

  int get minutesOfDay => hour * 60 + minute;

  /// Value sent to the database.
  String toDb() =>
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

  @override
  int compareTo(ClockTime other) => minutesOfDay - other.minutesOfDay;

  @override
  bool operator ==(Object other) =>
      other is ClockTime && other.minutesOfDay == minutesOfDay;

  @override
  int get hashCode => minutesOfDay;

  @override
  String toString() => toDb();
}

/// Adds `key: value` only when [value] is not null (so inserts let the
/// database fill defaults such as ids).
extension PutIfNotNull on Json {
  void putIfNotNull(String key, Object? value) {
    if (value != null) this[key] = value;
  }
}
