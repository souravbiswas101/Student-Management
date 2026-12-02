import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../data/supabase/models/json.dart';

class CachedJson {
  const CachedJson(this.data, this.savedAt);

  final Json data;
  final DateTime savedAt;
}

/// Last good server answers, kept on the phone for offline viewing.
abstract class JsonCache {
  CachedJson? read(String key);
  Future<void> write(String key, Json data);
  Future<void> clear();
}

class SharedPrefsJsonCache implements JsonCache {
  SharedPrefsJsonCache(this._prefs);

  static const _prefix = 'app_v2.cache.';
  final SharedPreferences _prefs;

  @override
  CachedJson? read(String key) {
    final raw = _prefs.getString('$_prefix$key');
    if (raw == null) return null;
    try {
      final j = jsonDecode(raw) as Json;
      return CachedJson(
        j['data'] as Json,
        toDhaka(DateTime.parse(j['saved_at'] as String)),
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(String key, Json data) => _prefs.setString(
    '$_prefix$key',
    jsonEncode({
      'data': data,
      'saved_at': DateTime.now().toUtc().toIso8601String(),
    }),
  );

  @override
  Future<void> clear() async {
    for (final k in _prefs.getKeys().where((k) => k.startsWith(_prefix))) {
      await _prefs.remove(k);
    }
  }
}

class MemoryJsonCache implements JsonCache {
  MemoryJsonCache({DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;
  final entries = <String, CachedJson>{};

  @override
  CachedJson? read(String key) => entries[key];

  @override
  Future<void> write(String key, Json data) async =>
      entries[key] = CachedJson(jsonDecode(jsonEncode(data)) as Json, _clock());

  @override
  Future<void> clear() async => entries.clear();
}
