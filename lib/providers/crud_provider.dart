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

  /// Bumped by every load/refresh and by [clear]. A server answer is only
  /// used if no newer load or clear happened while it was on the way —
  /// otherwise a slow answer for the old login / department (e.g. the main
  /// admin just opened another department) would overwrite the new data.
  int _ticket = 0;

  List<T> get items => _items;
  bool get isLoading => _isLoading;
  String? get error => _error;
  int get count => _items.length;

  Future<void> load() async {
    // No notify here: load() is often called while widgets are building.
    final ticket = ++_ticket;
    _isLoading = true;
    _error = null;
    List<T>? items;
    String? error;
    try {
      items = await repository.getAll();
    } catch (e) {
      error = e.toString();
    }
    if (ticket != _ticket) return; // a newer load or clear() won
    if (items != null) _items = items;
    _error = error;
    _isLoading = false;
    notifyListeners();
  }

  /// Forgets the list (on logout / department switch). Loads still on the
  /// way are ignored when they finish.
  void clear() {
    _ticket++;
    _items = const [];
    _error = null;
    _isLoading = false;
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
    final ticket = ++_ticket;
    final items = await repository.getAll();
    if (ticket != _ticket) return;
    _items = items;
    _isLoading = false;
    notifyListeners();
  }
}
