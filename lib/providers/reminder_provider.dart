import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../core/services/debug_log.dart';
import '../core/services/key_value_store.dart';
import '../core/services/notification_service.dart';
import '../data/models/class_schedule.dart';
import 'course_provider.dart';
import 'schedule_provider.dart';
import 'teacher_provider.dart';

/// Class alarms for Teachers and Students.
///
/// The user turns reminders on per course; every class of that course
/// then rings [minutesBefore] minutes before it starts, every week.
/// When Admin changes the routine, the alarms update automatically.
class ReminderProvider extends ChangeNotifier {
  ReminderProvider({
    required this.store,
    required this.notifications,
    required this.schedules,
    required this.courses,
    required this.teachers,
  }) {
    for (final p in _sources) {
      p.addListener(_scheduleSync);
    }
    // Alarms belong to whoever used reminders last on this phone.
    final saved = store.getString(_scopeKey);
    _teacherId = (saved == null || saved.isEmpty) ? null : saved;
    _loadScope();
  }

  static const _scopeKey = 'reminders.activeScope';

  static const minuteOptions = [5, 10, 15, 30, 60];

  final KeyValueStore store;
  final NotificationService notifications;
  final ScheduleProvider schedules;
  final CourseProvider courses;
  final TeacherProvider teachers;

  List<ChangeNotifier> get _sources => [schedules, courses, teachers];

  /// null = student view; otherwise only this teacher's classes ring.
  String? _teacherId;
  Set<String> _courseCodes = {};
  int _minutesBefore = 10;
  bool _syncQueued = false;
  bool _disposed = false;

  String? get teacherId => _teacherId;
  int get minutesBefore => _minutesBefore;
  Set<String> get enabledCourses => Set.unmodifiable(_courseCodes);
  bool isEnabled(String courseCode) => _courseCodes.contains(courseCode);

  String get _key => _teacherId == null
      ? 'reminders.student'
      : 'reminders.teacher.$_teacherId';

  /// Call when a Teacher logs in (with their id) or Student opens the app.
  void setScope({String? teacherId}) {
    if (teacherId == _teacherId) return;
    _teacherId = teacherId;
    store.setString(_scopeKey, teacherId ?? '');
    _loadScope();
    _scheduleSync();
    notifyListeners();
  }

  Future<void> toggle(String courseCode) async {
    if (_courseCodes.contains(courseCode)) {
      _courseCodes.remove(courseCode);
    } else {
      if (_courseCodes.isEmpty) await notifications.requestPermission();
      _courseCodes.add(courseCode);
    }
    await _save();
  }

  Future<void> setAll(Iterable<String> codes, bool enabled) async {
    if (enabled && _courseCodes.isEmpty) {
      await notifications.requestPermission();
    }
    enabled ? _courseCodes.addAll(codes) : _courseCodes.removeAll(codes);
    await _save();
  }

  Future<void> setMinutesBefore(int minutes) async {
    _minutesBefore = minutes;
    await _save();
  }

  Future<void> testSound() async {
    await notifications.requestPermission();
    await notifications.showTest();
  }

  /// The alarms that will ring, sorted by day/time.
  List<WeeklyReminder> buildReminders() {
    final result = <WeeklyReminder>[];
    for (final s in schedules.items) {
      if (!_courseCodes.contains(s.courseCode)) continue;
      if (_teacherId != null && s.teacherId != _teacherId) continue;

      var day = s.day;
      var at = s.startMinutes - _minutesBefore;
      if (at < 0) {
        at += 24 * 60;
        day = day.previous;
      }
      final course = courses.byCode(s.courseCode);
      final teacher = teachers.byId(s.teacherId);
      result.add(
        WeeklyReminder(
          day: day,
          minutes: at,
          title: '⏰ ${s.courseCode} starts in $_minutesBefore min',
          body: [
            course?.title,
            s.room,
            if (_teacherId == null) teacher?.name,
            ClassSchedule.formatMinutes(s.startMinutes),
          ].whereType<String>().join(' • '),
        ),
      );
    }
    result.sort((a, b) {
      final d = a.day.index.compareTo(b.day.index);
      return d != 0 ? d : a.minutes.compareTo(b.minutes);
    });
    return result;
  }

  /// Re-schedules the alarms. Never throws: it runs from listeners and
  /// button taps nobody awaits, so an error (e.g. the alarm permission was
  /// taken away) is logged and kept in [syncError] instead.
  Future<void> sync() async {
    if (_disposed) return;
    try {
      await notifications.replaceAll(buildReminders());
      _syncError = null;
    } catch (e) {
      _syncError = 'Could not set the class alarms: $e';
      DebugLog.instance.error('Reminders', _syncError!);
    }
  }

  String? _syncError;

  /// Why the last alarm update failed, or null.
  String? get syncError => _syncError;

  void _loadScope() {
    final raw = store.getString(_key);
    if (raw == null) {
      _courseCodes = {};
      _minutesBefore = 10;
      return;
    }
    final map = jsonDecode(raw) as Map<String, dynamic>;
    _courseCodes = {...(map['courses'] as List<dynamic>).cast<String>()};
    _minutesBefore = map['minutesBefore'] as int? ?? 10;
  }

  Future<void> _save() async {
    await store.setString(
      _key,
      jsonEncode({
        'courses': _courseCodes.toList(),
        'minutesBefore': _minutesBefore,
      }),
    );
    if (_disposed) return;
    notifyListeners();
    await sync();
  }

  /// Batches many quick changes into one re-schedule.
  void _scheduleSync() {
    if (_syncQueued) return;
    _syncQueued = true;
    scheduleMicrotask(() {
      _syncQueued = false;
      unawaited(sync());
    });
  }

  @override
  void dispose() {
    _disposed = true;
    for (final p in _sources) {
      p.removeListener(_scheduleSync);
    }
    super.dispose();
  }
}
