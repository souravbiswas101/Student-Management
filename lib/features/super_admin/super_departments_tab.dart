import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/errors/app_exception.dart';
import '../../core/theme/theme.dart';
import '../../core/widgets/widgets.dart';
import '../../data/models/department.dart';
import '../../data/services/edutrack_api.dart';
import '../admin/upload/csv_upload_screen.dart';
import '../auth/auth_guard.dart';
import 'super_department_screen.dart';

/// Main admin: every department, with its lab admin (or an amber
/// "No lab admin"). One "Add department" button; tap a row for the rest.
class SuperDepartmentsTab extends StatefulWidget {
  const SuperDepartmentsTab({super.key});

  @override
  State<SuperDepartmentsTab> createState() => _SuperDepartmentsTabState();
}

class _SuperDepartmentsTabState extends State<SuperDepartmentsTab> {
  List<Department>? _items;
  String? _error;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final items = await context.read<EduTrackApi>().departments();
      if (mounted) {
        setState(() {
          _items = items;
          _error = null;
        });
      }
    } on AppException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _add() async {
    final saved = await showDepartmentForm(context, others: _items ?? []);
    if (saved == null || !mounted) return;
    await _load();
    if (!mounted) return;
    // Next step for a new department: its lab admin.
    await _open(saved, offerAdmin: true);
  }

  Future<void> _open(Department d, {bool offerAdmin = false}) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            SuperDepartmentScreen(department: d, offerAdmin: offerAdmin),
      ),
    );
    if (mounted) _load();
  }

  Future<void> _upload() async {
    await CsvUploadScreen.open(context, UploadKind.departments);
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final all = _items;
    final shown = (all ?? const <Department>[])
        .where((d) => d.matches(_query))
        .toList();
    final noAdmin = (all ?? const <Department>[])
        .where((d) => !d.hasAdmin)
        .length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Departments'),
        actions: [
          IconButton(
            tooltip: 'Add from a file',
            icon: const Icon(LucideIcons.fileUp),
            onPressed: _upload,
          ),
          IconButton(
            tooltip: 'Log out',
            icon: const Icon(LucideIcons.logOut),
            onPressed: () => confirmLogout(context),
          ),
        ],
      ),
      floatingActionButton: all == null || all.isEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: _add,
              icon: const Icon(LucideIcons.plus, size: AppSizes.icon),
              label: const Text('Add department'),
            ),
      body: switch ((all, _error)) {
        (null, final String error) => ErrorState(
          title: 'Couldn\'t load departments',
          message: error,
          onRetry: _load,
        ),
        (null, _) => Padding(
          padding: const EdgeInsets.all(AppSpace.screen),
          child: SkeletonLoader.list(count: 5),
        ),
        (final List<Department> list, _) when list.isEmpty => EmptyState(
          icon: LucideIcons.building2,
          title: 'No departments yet',
          message: 'Add the first department, then assign its lab admin.',
          action: AppButton(
            label: 'Add department',
            icon: LucideIcons.plus,
            onPressed: _add,
          ),
        ),
        (final List<Department> list, _) => RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              AppSpace.screen,
              AppSpace.sm,
              AppSpace.screen,
              96,
            ),
            children: [
              TextField(
                onChanged: (v) => setState(() => _query = v),
                style: AppType.body,
                decoration: const InputDecoration(
                  hintText: 'Search name, code or faculty',
                  prefixIcon: Icon(
                    LucideIcons.search,
                    size: AppSizes.iconSmall,
                  ),
                ),
              ),
              SectionHeader(
                title: noAdmin == 0
                    ? 'All departments'
                    : 'All departments · $noAdmin without lab admin',
                count: list.length,
              ),
              if (shown.isEmpty)
                const AppCard(
                  child: Text(
                    'No department matches.',
                    style: AppType.bodySmall,
                  ),
                )
              else
                AppTileGroup(
                  children: [
                    for (final d in shown)
                      _DepartmentRow(d, onTap: () => _open(d)),
                  ],
                ),
            ],
          ),
        ),
      },
    );
  }
}

class _DepartmentRow extends StatelessWidget {
  const _DepartmentRow(this.d, {required this.onTap});

  final Department d;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final admin = d.adminNames.isEmpty ? null : d.adminNames.join(', ');
    return AppListTile(
      leading: DepartmentCode(d.code),
      title: d.name,
      subtitle: [
        if (admin != null) 'Lab admin: $admin',
        '${d.students} students',
      ].join(' · '),
      onTap: onTap,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!d.hasAdmin)
            const StatusBadge(label: 'No lab admin', tone: StatusTone.warning),
          const SizedBox(width: AppSpace.xxs),
          const Icon(
            LucideIcons.chevronRight,
            size: AppSizes.iconSmall,
            color: AppPalette.textSubtle,
          ),
        ],
      ),
    );
  }
}

/// Department code in a small tinted box.
class DepartmentCode extends StatelessWidget {
  const DepartmentCode(this.code, {super.key});

  final String code;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 48),
      height: AppSizes.avatar,
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs),
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: AppPalette.accentTint,
        borderRadius: AppRadius.card,
      ),
      child: Text(
        code,
        style: AppType.caption.copyWith(
          color: AppPalette.accent,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// Add (no [existing]) or edit a department in a bottom sheet. Returns
/// the saved department, or null when closed.
Future<Department?> showDepartmentForm(
  BuildContext context, {
  Department? existing,
  List<Department> others = const [],
}) {
  final api = context.read<EduTrackApi>();
  final name = TextEditingController(text: existing?.name);
  final code = TextEditingController(text: existing?.code);
  final faculty = TextEditingController(text: existing?.faculty);
  final taken = {
    for (final o in others)
      if (o.id != existing?.id) o.code: o.name,
  };

  return BottomSheetForm.show<Department>(
    context,
    title: existing == null ? 'Add department' : 'Edit department',
    submitLabel: existing == null ? 'Add department' : 'Save changes',
    fields: [
      AppTextField(
        label: 'Name',
        controller: name,
        hint: 'Department of Computer Science and Engineering',
        textInputAction: TextInputAction.next,
        validator: (v) =>
            (v ?? '').trim().isEmpty ? 'Enter the department name' : null,
      ),
      AppTextField(
        label: 'Code',
        controller: code,
        hint: 'CSE',
        helper: 'Short and unique: 2–10 capital letters or numbers.',
        maxLength: 10,
        textInputAction: TextInputAction.next,
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9&-]')),
          TextInputFormatter.withFunction(
            (_, v) => v.copyWith(text: v.text.toUpperCase()),
          ),
        ],
        validator: (v) {
          final c = (v ?? '').trim();
          if (c.length < 2) return 'Enter a short code, e.g. CSE';
          final owner = taken[c];
          return owner == null ? null : '$c is already used by $owner';
        },
      ),
      AppTextField(
        label: 'Faculty',
        controller: faculty,
        optional: true,
        hint: 'Faculty of Engineering',
      ),
    ],
    onSubmit: () => api.saveDepartment(
      id: existing?.id,
      code: code.text,
      name: name.text,
      faculty: faculty.text,
    ),
  );
}
