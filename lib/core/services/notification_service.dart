import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../../data/models/class_schedule.dart';

/// One weekly alarm, e.g. "every Sunday 8:50 AM".
class WeeklyReminder {
  const WeeklyReminder({
    required this.day,
    required this.minutes,
    required this.title,
    required this.body,
  });

  final WeekDay day;

  /// Minutes from midnight when the alarm rings.
  final int minutes;
  final String title;
  final String body;
}

/// The routine's times are Bangladesh times (Asia/Dhaka, UTC+6). Alarms
/// are scheduled in this zone, so they ring at the right moment even when
/// the phone's own time zone is set to something else (e.g. UTC, or the
/// phone reports a zone the timezone database doesn't know).
const String routineTimeZone = 'Asia/Dhaka';

/// The next time after [now] that falls on [day] at [minutes] past
/// midnight, in [now]'s time zone.
tz.TZDateTime nextWeeklyInstance(WeekDay day, int minutes, tz.TZDateTime now) {
  final h = minutes ~/ 60;
  final m = minutes % 60;
  var date = tz.TZDateTime(now.location, now.year, now.month, now.day, h, m);
  while (date.weekday != day.dateTimeWeekday || !date.isAfter(now)) {
    // Build the next day from its date (not +24h), so the wall-clock
    // time stays right in zones with daylight saving.
    date = tz.TZDateTime(
      now.location,
      date.year,
      date.month,
      date.day + 1,
      h,
      m,
    );
  }
  return date;
}

/// Shows class reminders. The real one uses Android notifications;
/// tests use [FakeNotificationService].
abstract class NotificationService {
  Future<void> init();

  /// Asks the user for notification / exact-alarm permission.
  Future<bool> requestPermission();

  /// Replaces every scheduled reminder with [reminders].
  Future<void> replaceAll(List<WeeklyReminder> reminders);

  /// Rings right now, so the user can hear the sound.
  Future<void> showTest();
}

class LocalNotificationService implements NotificationService {
  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  bool _exact = false;
  late tz.Location _zone;

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'class_reminders',
      'Class reminders',
      channelDescription: 'Alarm before your classes start',
      importance: Importance.max,
      priority: Priority.max,
      category: AndroidNotificationCategory.alarm,
      audioAttributesUsage: AudioAttributesUsage.alarm,
      playSound: true,
      enableVibration: true,
      ticker: 'Class reminder',
    ),
  );

  bool get _supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  @override
  Future<void> init() async {
    if (!_supported || _ready) return;
    tzdata.initializeTimeZones();
    _zone = tz.getLocation(routineTimeZone);
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
    );
    _exact = await _android?.canScheduleExactNotifications() ?? false;
    _ready = true;
  }

  @override
  Future<bool> requestPermission() async {
    if (!_supported) return false;
    await init();
    final granted = await _android?.requestNotificationsPermission() ?? false;
    if (!_exact) {
      await _android?.requestExactAlarmsPermission();
      _exact = await _android?.canScheduleExactNotifications() ?? false;
    }
    return granted;
  }

  @override
  Future<void> replaceAll(List<WeeklyReminder> reminders) async {
    if (!_supported) return;
    await init();
    await _plugin.cancelAll();
    var id = 1;
    for (final r in reminders) {
      await _plugin.zonedSchedule(
        id: id++,
        title: r.title,
        body: r.body,
        scheduledDate: nextWeeklyInstance(
          r.day,
          r.minutes,
          tz.TZDateTime.now(_zone),
        ),
        notificationDetails: _details,
        androidScheduleMode: _exact
            ? AndroidScheduleMode.exactAllowWhileIdle
            : AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
      );
    }
  }

  @override
  Future<void> showTest() async {
    if (!_supported) return;
    await init();
    await _plugin.show(
      id: 0,
      title: '🔔 EduTrack reminder test',
      body: 'This is how your class alarm will sound.',
      notificationDetails: _details,
    );
  }
}

/// Records calls instead of showing notifications (used in tests / web).
class FakeNotificationService implements NotificationService {
  List<WeeklyReminder> scheduled = [];
  int testCount = 0;

  @override
  Future<void> init() async {}

  @override
  Future<bool> requestPermission() async => true;

  @override
  Future<void> replaceAll(List<WeeklyReminder> reminders) async =>
      scheduled = List.of(reminders);

  @override
  Future<void> showTest() async => testCount++;
}
