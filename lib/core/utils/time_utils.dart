import 'package:material_ui/material_ui.dart';

import '../../data/models/class_schedule.dart';

/// Converts between "minutes from midnight" (how we store time)
/// and Flutter's [TimeOfDay].
class TimeUtils {
  TimeUtils._();

  static TimeOfDay toTimeOfDay(int minutes) =>
      TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60);

  static int fromTimeOfDay(TimeOfDay t) => t.hour * 60 + t.minute;

  static String format(int minutes) => ClassSchedule.formatMinutes(minutes);

  static int nowMinutes() {
    final n = DateTime.now();
    return n.hour * 60 + n.minute;
  }
}
