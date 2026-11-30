import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import 'key_value_store.dart';

enum LogLevel { info, warn, error }

class LogEntry {
  LogEntry(this.time, this.level, this.tag, this.message);

  final DateTime time;
  final LogLevel level;
  final String tag;
  final String message;

  Map<String, Object> toJson() => {
    't': time.toIso8601String(),
    'l': level.index,
    'g': tag,
    'm': message,
  };

  static LogEntry fromJson(Map<String, dynamic> j) => LogEntry(
    DateTime.parse(j['t'] as String),
    LogLevel.values[j['l'] as int],
    j['g'] as String,
    j['m'] as String,
  );

  String get timeLabel {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(time.hour)}:${two(time.minute)}:${two(time.second)}';
  }

  @override
  String toString() =>
      '[${time.toIso8601String()}] ${level.name.toUpperCase()} $tag: $message';
}

/// In-app log so problems can be seen on the phone itself (no USB / adb
/// needed). Keeps the last [maxEntries] lines and saves them on the phone,
/// so a crash is still visible after reopening the app.
class DebugLog extends ChangeNotifier {
  DebugLog._();

  static final DebugLog instance = DebugLog._();

  /// Show the floating bug button. Turn off for a real release with
  /// `--dart-define=SHOW_DEBUG=false`.
  static const bool showButton = bool.fromEnvironment(
    'SHOW_DEBUG',
    defaultValue: true,
  );

  static const int maxEntries = 400;
  static const String _storeKey = 'debug_log_v1';

  final List<LogEntry> _entries = [];
  KeyValueStore? _store;
  Timer? _saveTimer;

  List<LogEntry> get entries => List.unmodifiable(_entries);
  int get errorCount => _entries.where((e) => e.level == LogLevel.error).length;

  /// Load the log saved by the previous run and keep saving to [store].
  void attach(KeyValueStore store) {
    _store = store;
    final raw = store.getString(_storeKey);
    if (raw == null) return;
    try {
      final old = (jsonDecode(raw) as List)
          .map((e) => LogEntry.fromJson(e as Map<String, dynamic>))
          .toList();
      _entries.insertAll(0, old);
      _trim();
    } catch (_) {
      // Ignore a broken saved log.
    }
  }

  void info(String tag, String message) => add(LogLevel.info, tag, message);
  void warn(String tag, String message) => add(LogLevel.warn, tag, message);
  void error(String tag, String message) => add(LogLevel.error, tag, message);

  void add(LogLevel level, String tag, String message) {
    _entries.add(LogEntry(DateTime.now(), level, tag, message));
    _trim();
    _scheduleSave(immediate: level == LogLevel.error);
    // Logs can arrive during a build; notify after the frame.
    scheduleMicrotask(notifyListeners);
  }

  void clear() {
    _entries.clear();
    _store?.remove(_storeKey);
    notifyListeners();
  }

  String asText() => _entries.map((e) => e.toString()).join('\n');

  void _trim() {
    if (_entries.length > maxEntries) {
      _entries.removeRange(0, _entries.length - maxEntries);
    }
  }

  void _scheduleSave({bool immediate = false}) {
    if (_store == null) return;
    _saveTimer?.cancel();
    if (immediate) {
      _save();
    } else {
      _saveTimer = Timer(const Duration(seconds: 2), _save);
    }
  }

  void _save() {
    _store?.setString(
      _storeKey,
      jsonEncode(_entries.map((e) => e.toJson()).toList()),
    );
  }
}
