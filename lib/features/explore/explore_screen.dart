import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/errors/app_exception.dart';
import '../../core/routes/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/search_field.dart';
import '../../data/models/department.dart';
import '../../data/models/explore.dart';
import '../../data/services/edutrack_api.dart';
import '../../providers/auth_provider.dart';
import '../auth/auth_guard.dart';
import '../admin/departments/departments_screen.dart';
import '../auth/department_picker.dart';
import '../shared/course_offering_card.dart';
import 'department_detail_screen.dart';

/// University-wide search for everyone who is logged in:
/// - a department's name / code / faculty → open it and see everything
///   (routine, courses, exams, teachers);
/// - a course code or title (any department) → its classes and exams.
/// With an empty box it lists every department.
///
/// It is the home page of an account without a department, and every
/// other home page opens it from the 🔍 button in its app bar.
class ExploreScreen extends StatefulWidget {
  const ExploreScreen({super.key});

  @override
  State<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends State<ExploreScreen> {
  ExploreResult? _result;
  String? _error;
  String _query = '';
  bool _loading = false;
  Timer? _debounce;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _search(''));
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _onChanged(String q) {
    _query = q;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () => _search(_query));
  }

  Future<void> _search(String q) async {
    if (!mounted || context.read<AuthProvider>().currentUser == null) return;
    final id = ++_request;
    setState(() => _loading = true);
    try {
      final r = await context.read<EduTrackApi>().exploreSearch(q);
      if (!mounted || id != _request) return;
      setState(() {
        _result = r;
        _error = null;
      });
    } on AppException catch (e) {
      if (mounted && id == _request) setState(() => _error = e.message);
    } finally {
      if (mounted && id == _request) setState(() => _loading = false);
    }
  }

  Future<void> _openDepartment(Department d) async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => DepartmentDetailScreen(department: d)),
    );
    // It may have been edited or deleted there.
    if (mounted) _search(_query);
  }

  // ---------- Main admin: add / edit / delete departments ----------

  Future<void> _add() async {
    if (await showDepartmentEditor(context, others: _result?.departments)) {
      _search(_query);
    }
  }

  Future<void> _edit(Department d) async {
    if (await showDepartmentEditor(
      context,
      existing: d,
      others: _result?.departments,
    )) {
      _search(_query);
    }
  }

  Future<void> _addAdmin(Department d) => showAddDepartmentAdmin(context, d);

  Future<void> _delete(Department d) async {
    if (await deleteDepartmentWithConfirm(context, d)) _search(_query);
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final user = auth.currentUser;
    if (user == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!context.mounted) return;
        Navigator.of(context)
            .pushNamedAndRemoveUntil(AppRoutes.roleSelect, (_) => false);
      });
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final isHome = !Navigator.of(context).canPop();
    final canManage = user.isSuper;
    final r = _result;
    final searching = _query.trim().isNotEmpty;

    return Scaffold(
      floatingActionButton: canManage
          ? FloatingActionButton.extended(
              key: const Key('add-department'),
              onPressed: _add,
              icon: const Icon(Icons.add_business_rounded),
              label: const Text('Add department'),
            )
          : null,
      appBar: AppBar(
        title: const Text('Search all departments'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () => _search(_query),
          ),
          if (isHome)
            IconButton(
              tooltip: 'Log out',
              icon: const Icon(Icons.logout_rounded),
              onPressed: () => confirmLogout(context),
            ),
        ],
      ),
      body: Column(
        children: [
          if (isHome)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Hello, ${user.name.split(' ').first} 👋',
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: SearchField(
              key: const Key('explore-search'),
              hint: 'Department, course code or course title',
              onChanged: _onChanged,
            ),
          ),
          SizedBox(
            height: 3,
            child: _loading ? const LinearProgressIndicator() : null,
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => _search(_query),
              child: _body(r, searching, canManage),
            ),
          ),
        ],
      ),
    );
  }

  Widget _body(ExploreResult? r, bool searching, bool canManage) {
    if (_error != null && r == null) {
      return ListView(
        children: [
          EmptyState(
            icon: Icons.cloud_off_rounded,
            title: _error!,
            action: FilledButton(
              onPressed: () => _search(_query),
              child: const Text('Retry'),
            ),
          ),
        ],
      );
    }
    if (r == null) return const SizedBox.shrink();
    if (r.isEmpty) {
      return ListView(
        children: [
          EmptyState(
            icon: searching ? Icons.search_off_rounded : Icons.apartment,
            title: searching ? 'Nothing found' : 'No department yet',
            message: searching
                ? 'Try a department name, a course code (e.g. PSY 102) '
                      'or part of a course title.'
                : canManage
                ? 'Tap "Add department" to create the first one.'
                : 'Departments appear here once the admin adds them.',
          ),
        ],
      );
    }
    return ListView(
      padding: EdgeInsets.fromLTRB(16, 4, 16, canManage ? 96 : 24),
      children: [
        if (r.departments.isNotEmpty) ...[
          _SectionTitle(
            searching
                ? 'Departments (${r.departments.length})'
                : 'All departments (${r.departments.length})',
          ),
          for (final d in r.departments)
            _DepartmentResult(
              department: d,
              onTap: () => _openDepartment(d),
              onEdit: canManage ? () => _edit(d) : null,
              onAddAdmin: canManage ? () => _addAdmin(d) : null,
              onDelete: canManage ? () => _delete(d) : null,
            ),
        ],
        if (r.courses.isNotEmpty) ...[
          _SectionTitle('Courses (${r.courses.length})'),
          for (final c in r.courses) ...[
            if (c.department != null)
              Padding(
                padding: const EdgeInsets.only(left: 4, top: 6, bottom: 2),
                child: Text(
                  c.department!.name,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            CourseOfferingCard(
              offering: c.offering,
              onTap: c.department == null
                  ? null
                  : () => _openDepartment(c.department!),
            ),
          ],
        ],
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
    child: Text(
      text,
      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
    ),
  );
}

class _DepartmentResult extends StatelessWidget {
  const _DepartmentResult({
    required this.department,
    required this.onTap,
    this.onEdit,
    this.onAddAdmin,
    this.onDelete,
  });

  final Department department;
  final VoidCallback onTap;

  /// Main admin only (null = no ⋮ menu).
  final VoidCallback? onEdit;
  final VoidCallback? onAddAdmin;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final d = department;
    final info = [
      if (d.faculty.isNotEmpty) d.faculty,
      '${d.courses} courses',
      '${d.teachers} teachers',
      '${d.classes} classes / week',
    ].join(' · ');
    return Card(
      child: ListTile(
        onTap: onTap,
        leading: DepartmentBadge(code: d.code, size: 42),
        title: Text(
          d.name,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: Text(info),
        trailing: onEdit == null
            ? const Icon(Icons.chevron_right_rounded)
            : PopupMenuButton<String>(
                key: Key('department-menu-${d.code}'),
                tooltip: 'Options',
                onSelected: (v) => switch (v) {
                  'edit' => onEdit!(),
                  'admin' => onAddAdmin?.call(),
                  _ => onDelete?.call(),
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(
                    value: 'edit',
                    child: ListTile(
                      leading: Icon(Icons.edit_outlined),
                      title: Text('Edit name / code / faculty'),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'admin',
                    child: ListTile(
                      leading: Icon(Icons.person_add_alt_1_rounded),
                      title: Text('Add department admin'),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'delete',
                    child: ListTile(
                      leading: Icon(Icons.delete_outline, color: Colors.red),
                      title: Text('Delete'),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
