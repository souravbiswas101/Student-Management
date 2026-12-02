/// Small, dependency-free formatting for dates and times shown to users.
library;

import '../../data/supabase/models/json.dart';

const _weekdays = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];
const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// ISO weekday (1 = Monday) → "Sunday".
String weekdayName(int isoDay) => _weekdays[isoDay - 1];

/// "Sun".
String weekdayShort(int isoDay) => weekdayName(isoDay).substring(0, 3);

String monthShort(int month) => _months[month - 1];

/// "Sun, 13 Dec".
String shortDate(DateTime d) =>
    '${weekdayShort(d.weekday)}, ${d.day} ${monthShort(d.month)}';

/// "13 Dec 2026".
String longDate(DateTime d) => '${d.day} ${monthShort(d.month)} ${d.year}';

/// 09:30 → "9:30 AM".
String time12(ClockTime t) {
  final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
  final m = t.minute.toString().padLeft(2, '0');
  return '$h:$m ${t.hour < 12 ? 'AM' : 'PM'}';
}

/// "9:00 – 10:30 AM", or "11:00 AM – 12:30 PM" across noon.
String timeRange(ClockTime start, ClockTime end) {
  final sameHalf = (start.hour < 12) == (end.hour < 12);
  final s = time12(start);
  return '${sameHalf ? s.substring(0, s.length - 3) : s} – ${time12(end)}';
}

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// "Today", "Tomorrow", "in 4 days".
String daysUntil(DateTime date, DateTime now) {
  final n = dateOnly(date).difference(dateOnly(now)).inDays;
  return switch (n) {
    < 0 => '${-n} ${-n == 1 ? 'day' : 'days'} ago',
    0 => 'Today',
    1 => 'Tomorrow',
    _ => 'in $n days',
  };
}

/// "just now", "5 min ago", "2 h ago", "3 days ago".
String timeAgo(DateTime then, DateTime now) {
  final d = now.difference(then);
  if (d.inMinutes < 1) return 'just now';
  if (d.inHours < 1) return '${d.inMinutes} min ago';
  if (d.inDays < 1) return '${d.inHours} h ago';
  return '${d.inDays} ${d.inDays == 1 ? 'day' : 'days'} ago';
}

/// 1 → "1st", 2 → "2nd", 5 → "5th".
String ordinal(int n) {
  final teen = n % 100 >= 11 && n % 100 <= 13;
  final suffix = teen
      ? 'th'
      : switch (n % 10) {
          1 => 'st',
          2 => 'nd',
          3 => 'rd',
          _ => 'th',
        };
  return '$n$suffix';
}

/// "Good morning" before 12:00, "Good afternoon" before 17:00.
String greeting(DateTime now) => switch (now.hour) {
  < 12 => 'Good morning',
  < 17 => 'Good afternoon',
  _ => 'Good evening',
};

String firstName(String fullName) {
  final parts = fullName.trim().split(RegExp(r'\s+'));
  final skip = {'dr.', 'dr', 'md.', 'md', 'mohammad', 'mr.', 'ms.', 'mrs.'};
  return parts.firstWhere(
    (p) => !skip.contains(p.toLowerCase()),
    orElse: () => parts.first,
  );
}
