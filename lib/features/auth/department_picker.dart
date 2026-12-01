import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../data/models/department.dart';

/// Opens a searchable list of departments (grouped by faculty) and
/// returns the one tapped, or null. Works the same for 1 or 34+
/// departments.
Future<Department?> pickDepartment(
  BuildContext context,
  List<Department> departments, {
  Department? selected,
  String title = 'Choose your department',
}) {
  return showModalBottomSheet<Department>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      maxChildSize: 0.95,
      minChildSize: 0.4,
      builder: (context, scroll) => _DepartmentList(
        departments: departments,
        selected: selected,
        title: title,
        scroll: scroll,
      ),
    ),
  );
}

class _DepartmentList extends StatefulWidget {
  const _DepartmentList({
    required this.departments,
    required this.selected,
    required this.title,
    required this.scroll,
  });

  final List<Department> departments;
  final Department? selected;
  final String title;
  final ScrollController scroll;

  @override
  State<_DepartmentList> createState() => _DepartmentListState();
}

class _DepartmentListState extends State<_DepartmentList> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final list = widget.departments.where((d) => d.matches(_query)).toList()
      ..sort((a, b) {
        final f = a.faculty.compareTo(b.faculty);
        return f != 0 ? f : a.name.compareTo(b.name);
      });
    final rows = <Widget>[];
    String? faculty;
    for (final d in list) {
      if (d.faculty != faculty) {
        faculty = d.faculty;
        rows.add(
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
            child: Text(
              faculty.isEmpty ? 'Other' : faculty,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                color: AppColors.textSecondary,
                fontSize: 13,
              ),
            ),
          ),
        );
      }
      final isSelected = d.id == widget.selected?.id;
      rows.add(
        ListTile(
          leading: DepartmentBadge(code: d.code),
          title: Text(d.name),
          trailing: isSelected
              ? const Icon(Icons.check_circle_rounded, color: AppColors.primary)
              : null,
          selected: isSelected,
          onTap: () => Navigator.pop(context, d),
        ),
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: Text(
            widget.title,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: TextField(
            autofocus: widget.departments.length > 8,
            onChanged: (v) => setState(() => _query = v),
            decoration: const InputDecoration(
              hintText: 'Search department, code or faculty',
              prefixIcon: Icon(Icons.search_rounded),
            ),
          ),
        ),
        Expanded(
          child: list.isEmpty
              ? const Center(child: Text('No department matches your search'))
              : ListView(
                  controller: widget.scroll,
                  padding: const EdgeInsets.only(bottom: 24),
                  children: rows,
                ),
        ),
      ],
    );
  }
}

/// The department code in a small rounded box, e.g. [PSY].
class DepartmentBadge extends StatelessWidget {
  const DepartmentBadge({super.key, required this.code, this.size = 44});

  final String code;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
      ),
      child: FittedBox(
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Text(
            code,
            style: const TextStyle(
              fontWeight: FontWeight.w800,
              color: AppColors.primary,
            ),
          ),
        ),
      ),
    );
  }
}

/// A form field that shows the chosen department and opens the picker.
class DepartmentPickerField extends FormField<Department> {
  DepartmentPickerField({
    super.key,
    required List<Department> departments,
    required Department? value,
    required ValueChanged<Department> onChanged,
    String label = 'Department',
    bool required = true,
  }) : super(
         initialValue: value,
         validator: (v) =>
             required && v == null ? 'Choose your department' : null,
         builder: (state) {
           final current = state.value;
           return InkWell(
             borderRadius: BorderRadius.circular(12),
             onTap: () async {
               final d = await pickDepartment(
                 state.context,
                 departments,
                 selected: current,
               );
               if (d != null) {
                 state.didChange(d);
                 onChanged(d);
               }
             },
             child: InputDecorator(
               isEmpty: current == null,
               decoration: InputDecoration(
                 labelText: label,
                 errorText: state.errorText,
                 prefixIcon: const Icon(Icons.apartment_rounded),
                 suffixIcon: const Icon(Icons.unfold_more_rounded),
               ),
               child: current == null
                   ? null
                   : Text(current.name, overflow: TextOverflow.ellipsis),
             ),
           );
         },
       );
}
