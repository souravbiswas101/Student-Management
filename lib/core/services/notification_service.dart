import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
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
    try {
      final info = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(info.identifier));
    } catch (_) {
      tz.setLocalLocation(tz.getLocation('Asia/Dhaka'));
    }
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
        scheduledDate: _nextInstance(r.day, r.minutes),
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

  tz.TZDateTime _nextInstance(WeekDay day, int minutes) {
    final now = tz.TZDateTime.now(tz.local);
    var date = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      minutes ~/ 60,
      minutes % 60,
    );
    while (date.weekday != day.dateTimeWeekday || !date.isAfter(now)) {
      date = date.add(const Duration(days: 1));
    }
    return date;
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
