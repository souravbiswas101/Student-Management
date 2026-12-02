import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/widgets/widgets.dart';
import '../../../../data/supabase/models/models.dart';
import 'department_providers.dart';

/// 2–12 upper-case letters, digits or dashes (same rule as the database).
final _codePattern = RegExp(r'^[A-Z0-9-]{2,12}$');

final _upperCase = TextInputFormatter.withFunction(
  (_, value) => value.copyWith(text: value.text.toUpperCase()),
);

/// Field rules, also used by tests.
class DepartmentRules {
  DepartmentRules._();

  static String? name(String? v) =>
      (v ?? '').trim().isEmpty ? 'Enter the department name' : null;

  /// [taken]: codes already used by other departments → their names.
  static String? code(String? v, Map<String, String> taken) {
    final code = (v ?? '').trim();
    if (code.isEmpty) return 'Enter a short code, e.g. CSE';
    if (!_codePattern.hasMatch(code)) {
      return 'Use 2–12 capital letters, digits or dashes';
    }
    final owner = taken[code];
    if (owner != null) return '$code is already used by $owner';
    return null;
  }
}

/// Add (no [existing]) or edit a department in a bottom sheet.
/// Returns the saved department, or null when cancelled.
Future<Department?> showDepartmentForm(
  BuildContext context,
  WidgetRef ref, {
  DepartmentSummary? existing,
}) async {
  final d = existing?.department;
  final name = TextEditingController(text: d?.name);
  final code = TextEditingController(text: d?.code);
  final description = TextEditingController(text: d?.description);

  // Codes in use by *other* departments, for an instant uniqueness check.
  final others = ref.read(departmentOverviewProvider).value ?? const [];
  final taken = {
    for (final o in others)
      if (o.id != d?.id) o.code: o.name,
  };

  // The controllers are not disposed here: the sheet still rebuilds with
  // them while it animates closed. Nothing else holds them, so they are
  // collected with the sheet.
  return BottomSheetForm.show<Department>(
    context,
    title: d == null ? 'Add department' : 'Edit department',
    submitLabel: d == null ? 'Add department' : 'Save changes',
    fields: [
      AppTextField(
        label: 'Name',
        controller: name,
        hint: 'Computer Science and Engineering',
        textInputAction: TextInputAction.next,
        validator: DepartmentRules.name,
      ),
      AppTextField(
        label: 'Code',
        controller: code,
        hint: 'CSE',
        helper: 'Short and unique. Shown on routines and course lists.',
        textInputAction: TextInputAction.next,
        maxLength: 12,
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9-]')),
          _upperCase,
        ],
        validator: (v) => DepartmentRules.code(v, taken),
      ),
      AppTextField(
        label: 'Description',
        controller: description,
        optional: true,
        maxLines: 3,
      ),
    ],
    onSubmit: () {
      final draft = Department(
        id: d?.id,
        name: name.text.trim(),
        code: code.text.trim(),
        description: description.text.trim().isEmpty
            ? null
            : description.text.trim(),
      );
      final actions = ref.read(departmentActionsProvider);
      return d == null ? actions.create(draft) : actions.update(draft);
    },
  );
}
