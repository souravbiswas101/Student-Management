import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';
import 'app_button.dart';
import 'error_state.dart';

/// A short form in a modal bottom sheet: title bar with close, scrolling
/// fields, and a fixed submit button that stays above the keyboard.
///
/// [onSubmit] runs only after the form validates. Return a value to close
/// the sheet with it; throw to keep it open and show the error message.
///
/// ```dart
/// final name = await BottomSheetForm.show<String>(
///   context,
///   title: 'Add lab',
///   submitLabel: 'Add',
///   fields: [AppTextField(label: 'Lab name', controller: c)],
///   onSubmit: () async => c.text,
/// );
/// ```
class BottomSheetForm<T> extends StatefulWidget {
  const BottomSheetForm({
    super.key,
    required this.title,
    required this.fields,
    required this.onSubmit,
    this.description,
    this.submitLabel = 'Save',
  });

  final String title;
  final String? description;
  final List<Widget> fields;
  final Future<T> Function() onSubmit;
  final String submitLabel;

  static Future<T?> show<T>(
    BuildContext context, {
    required String title,
    required List<Widget> fields,
    required Future<T> Function() onSubmit,
    String? description,
    String submitLabel = 'Save',
  }) {
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      barrierColor: AppPalette.scrim,
      builder: (_) => BottomSheetForm<T>(
        title: title,
        description: description,
        fields: fields,
        onSubmit: onSubmit,
        submitLabel: submitLabel,
      ),
    );
  }

  @override
  State<BottomSheetForm<T>> createState() => _BottomSheetFormState<T>();
}

class _BottomSheetFormState<T> extends State<BottomSheetForm<T>> {
  final _formKey = GlobalKey<FormState>();
  bool _busy = false;
  String? _error;

  Future<void> _submit() async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await widget.onSubmit();
      if (mounted) Navigator.of(context).pop(result);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.9;

    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _Handle(),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpace.md,
                AppSpace.xxs,
                AppSpace.xxs,
                AppSpace.xs,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(widget.title, style: AppType.title),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    icon: const Icon(LucideIcons.x),
                    onPressed: _busy ? null : () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            if (widget.description != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpace.md,
                  0,
                  AppSpace.md,
                  AppSpace.xs,
                ),
                child: Text(widget.description!, style: AppType.bodySmall),
              ),
            const Divider(),
            Flexible(
              child: Form(
                key: _formKey,
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.all(AppSpace.md),
                  children: [
                    for (var i = 0; i < widget.fields.length; i++) ...[
                      if (i > 0) const SizedBox(height: AppSpace.md),
                      widget.fields[i],
                    ],
                    if (_error != null) ...[
                      const SizedBox(height: AppSpace.md),
                      InlineAlert(message: _error!),
                    ],
                  ],
                ),
              ),
            ),
            const Divider(),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpace.md,
                  AppSpace.sm,
                  AppSpace.md,
                  AppSpace.sm,
                ),
                child: AppButton(
                  label: widget.submitLabel,
                  loading: _busy,
                  expand: true,
                  onPressed: _submit,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Handle extends StatelessWidget {
  const _Handle();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        margin: const EdgeInsets.only(top: AppSpace.xs),
        width: 32,
        height: 4,
        decoration: const BoxDecoration(
          color: AppPalette.borderStrong,
          borderRadius: AppRadius.small,
        ),
      ),
    );
  }
}
