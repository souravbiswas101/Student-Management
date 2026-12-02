import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../../data/supabase/models/models.dart';

/// Last known profile, so a signed-in user can open the app offline.
/// (The Supabase session itself is saved by supabase_flutter.)
abstract class ProfileCache {
  Profile? read(String userId);
  Future<void> write(Profile profile);
  Future<void> clear();
}

class SharedPrefsProfileCache implements ProfileCache {
  SharedPrefsProfileCache(this._prefs);

  static const _key = 'app_v2.profile';
  final SharedPreferences _prefs;

  static Future<SharedPrefsProfileCache> create() async =>
      SharedPrefsProfileCache(await SharedPreferences.getInstance());

  @override
  Profile? read(String userId) {
    final raw = _prefs.getString(_key);
    if (raw == null) return null;
    try {
      final profile = Profile.fromJson(jsonDecode(raw) as Json);
      return profile.id == userId ? profile : null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(Profile profile) =>
      _prefs.setString(_key, jsonEncode(profile.toRow()));

  @override
  Future<void> clear() => _prefs.remove(_key);
}

class MemoryProfileCache implements ProfileCache {
  Profile? saved;

  @override
  Profile? read(String userId) => saved?.id == userId ? saved : null;

  @override
  Future<void> write(Profile profile) async => saved = profile;

  @override
  Future<void> clear() async => saved = null;
}
