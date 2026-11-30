import 'package:material_ui/material_ui.dart';

import '../core/errors/app_exception.dart';
import '../data/repositories/crud_repository.dart';

/// Shared state logic for any list of items:
/// loading flag, error message, and add / update / delete.
///
/// CRUD methods throw [AppException] on failure, so screens can
/// show the message in a SnackBar.
abstract class CrudProvider<T> extends ChangeNotifier {
  CrudProvider(this.repository);

  final CrudRepository<T> repository;

  List<T> _items = const [];
  bool _isLoading = false;
  String? _error;

  List<T> get items => _items;
  bool get isLoading => _isLoading;
  String? get error => _error;
  int get count => _items.length;

  Future<void> load() async {
    // No notify here: load() is often called while widgets are building.
    _isLoading = true;
    _error = null;
    try {
      _items = await repository.getAll();
    } catch (e) {
      _error = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Forgets the list (on logout).
  void clear() {
    _items = const [];
    _error = null;
    notifyListeners();
  }

  @protected
  Future<void> addItem(T item) async {
    await repository.add(item);
    await _refresh();
  }

  @protected
  Future<void> updateItem(T item) async {
    await repository.update(item);
    await _refresh();
  }

  Future<void> delete(String id) async {
    await repository.delete(id);
    await _refresh();
  }

  Future<void> _refresh() async {
    _items = await repository.getAll();
    notifyListeners();
  }
}
