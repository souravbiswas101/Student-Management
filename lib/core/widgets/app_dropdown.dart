import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';
import 'app_text_field.dart';

class AppDropdownItem<T> {
  const AppDropdownItem(this.value, this.label);

  final T value;
  final String label;
}

/// Select field matching [AppTextField]: label above, same border and height.
class AppDropdown<T> extends StatelessWidget {
  const AppDropdown({
    super.key,
    required this.label,
    required this.items,
    required this.onChanged,
    this.value,
    this.hint = 'Select',
    this.helper,
    this.optional = false,
    this.validator,
  });

  final String label;
  final List<AppDropdownItem<T>> items;

  /// Null disables the field.
  final ValueChanged<T?>? onChanged;
  final T? value;
  final String hint;
  final String? helper;
  final bool optional;
  final FormFieldValidator<T>? validator;

  @override
  Widget build(BuildContext context) {
    final enabled = onChanged != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        FieldLabel(label, optional: optional),
        DropdownButtonFormField<T>(
          // Rebuild when the value changes from outside.
          key: ValueKey(value),
          initialValue: value,
          isExpanded: true,
          validator: validator,
          onChanged: onChanged,
          style: AppType.body,
          borderRadius: AppRadius.card,
          dropdownColor: AppPalette.surface,
          elevation: 2,
          menuMaxHeight: 360,
          icon: Icon(
            LucideIcons.chevronDown,
            size: AppSizes.iconSmall,
            color: enabled ? AppPalette.textMuted : AppPalette.textSubtle,
          ),
          hint: Text(
            hint,
            style: AppType.body.copyWith(color: AppPalette.textSubtle),
          ),
          decoration: InputDecoration(
            helperText: helper,
            fillColor: enabled ? AppPalette.surface : AppPalette.surfaceSunken,
          ),
          items: [
            for (final item in items)
              DropdownMenuItem<T>(
                value: item.value,
                child: Text(item.label, overflow: TextOverflow.ellipsis),
              ),
          ],
        ),
      ],
    );
  }
}
