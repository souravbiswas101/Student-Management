import '../../core/errors/app_exception.dart';

/// Contract every data source must follow: [ApiRepository] (the server)
/// in the app, [InMemoryRepository] in tests. Providers and UI only see
/// this interface.
abstract class CrudRepository<T> {
  Future<List<T>> getAll();
  Future<T?> getById(String id);
  Future<void> add(T item);
  Future<void> update(T item);
  Future<void> delete(String id);
}

/// Keeps data in memory (lost when the app restarts).
class InMemoryRepository<T> implements CrudRepository<T> {
  InMemoryRepository({
    required this.idOf,
    required this.entityName,
    Iterable<T> seed = const [],
  }) {
    for (final item in seed) {
      _items[idOf(item)] = item;
    }
  }

  /// How to read the unique ID of an item.
  final String Function(T item) idOf;

  /// Used in error messages, e.g. "Course".
  final String entityName;

  // Map literals keep insertion order, so lists stay stable.
  final Map<String, T> _items = {};

  @override
  Future<List<T>> getAll() async => List.unmodifiable(_items.values);

  @override
  Future<T?> getById(String id) async => _items[id];

  @override
  Future<void> add(T item) async {
    final id = idOf(item);
    if (_items.containsKey(id)) {
      throw DuplicateException('$entityName "$id" already exists.');
    }
    _items[id] = item;
  }

  @override
  Future<void> update(T item) async {
    final id = idOf(item);
    if (!_items.containsKey(id)) {
      throw NotFoundException('$entityName "$id" was not found.');
    }
    _items[id] = item;
  }

  @override
  Future<void> delete(String id) async {
    if (_items.remove(id) == null) {
      throw NotFoundException('$entityName "$id" was not found.');
    }
  }
}
