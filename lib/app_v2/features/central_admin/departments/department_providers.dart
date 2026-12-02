import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/errors/app_exception.dart';
import '../../../../data/supabase/models/models.dart';
import '../../../providers.dart';

/// All departments with their numbers (Departments tab, Dashboard).
final departmentOverviewProvider = FutureProvider<List<DepartmentSummary>>(
  (ref) => ref.watch(repositoriesProvider).departments.overview(),
);

/// One department (detail screen). Null once deleted.
final departmentSummaryProvider =
    FutureProvider.family<DepartmentSummary?, String>(
      (ref, id) => ref.watch(repositoriesProvider).departments.overviewOf(id),
    );

final universityStatsProvider = FutureProvider<UniversityStats>(
  (ref) => ref.watch(repositoriesProvider).departments.stats(),
);

final departmentActionsProvider = Provider<DepartmentActions>(
  DepartmentActions.new,
);

/// Create / edit / delete, then refresh every screen that shows them.
class DepartmentActions {
  DepartmentActions(this._ref);

  final Ref _ref;

  Future<Department> create(Department d) =>
      _write(() => _ref.read(repositoriesProvider).departments.insert(d), d);

  Future<Department> update(Department d) =>
      _write(() => _ref.read(repositoriesProvider).departments.update(d), d);

  Future<void> delete(String id) async {
    await _ref.read(repositoriesProvider).departments.delete(id);
    _refresh(id);
  }

  Future<Department> _write(
    Future<Department> Function() action,
    Department d,
  ) async {
    try {
      final saved = await action();
      _refresh(saved.id);
      return saved;
    } on DuplicateException {
      throw ValidationException('Code ${d.code} is already in use.');
    }
  }

  void _refresh(String? id) {
    _ref.invalidate(departmentOverviewProvider);
    _ref.invalidate(universityStatsProvider);
    if (id != null) _ref.invalidate(departmentSummaryProvider(id));
  }
}
