import 'dart:convert';

import '../../core/errors/app_exception.dart';
import '../../core/services/api_client.dart';
import '../../core/services/key_value_store.dart';
import 'crud_repository.dart';

/// CRUD over the REST API: GET/POST [path], PUT/DELETE [path]/{id}.
///
/// The last list from the server is kept in [cache], so the app (and the
/// class alarms) keep working when the phone is offline.
class ApiRepository<T> implements CrudRepository<T> {
  ApiRepository({
    required this.client,
    required this.path,
    required this.idOf,
    required this.toMap,
    required this.fromMap,
    this.cache,
  });

  final ApiClient client;
  final String path;
  final String Function(T item) idOf;
  final Map<String, dynamic> Function(T item) toMap;
  final T Function(Map<String, dynamic> map) fromMap;
  final KeyValueStore? cache;

  String get cacheKey => 'cache$path';

  String _itemPath(String id) => '$path/${Uri.encodeComponent(id)}';

  List<T> _parse(dynamic list) => [
    for (final m in list as List<dynamic>) fromMap(m as Map<String, dynamic>),
  ];

  @override
  Future<List<T>> getAll() async {
    try {
      final data = await client.get(path);
      await cache?.setString(cacheKey, jsonEncode(data));
      return List.unmodifiable(_parse(data));
    } on NetworkException {
      final saved = cache?.getString(cacheKey);
      if (saved == null) rethrow;
      return List.unmodifiable(_parse(jsonDecode(saved)));
    }
  }

  @override
  Future<T?> getById(String id) async {
    try {
      return fromMap(await client.get(_itemPath(id)) as Map<String, dynamic>);
    } on ApiException catch (e) {
      if (e.statusCode == 404) return null;
      rethrow;
    }
  }

  @override
  Future<void> add(T item) => client.post(path, toMap(item));

  @override
  Future<void> update(T item) => client.put(_itemPath(idOf(item)), toMap(item));

  @override
  Future<void> delete(String id) => client.delete(_itemPath(id));

  /// Forget the offline copy (on logout).
  Future<void> clearCache() async => cache?.remove(cacheKey);
}
