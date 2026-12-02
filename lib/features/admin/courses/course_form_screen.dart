import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/utils/validators.dart';
import '../../../core/widgets/feedback.dart';
import '../../../data/models/course.dart';
import '../../../providers/course_provider.dart';

/// Admin: add or edit a syllabus course.
class CourseFormScreen extends StatefulWidget {
  const CourseFormScreen({super.key, this.existing, this.initialSemester});

  final Course? existing;

  /// Semester picked for a new course (the one being viewed in the list).
  final int? initialSemester;

  @override
  State<CourseFormScreen> createState() => _CourseFormScreenState();
}

class _CourseFormScreenState extends State<CourseFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _code = TextEditingController(text: widget.existing?.code);
  late final _title = TextEditingController(text: widget.existing?.title);
  late final _credit = TextEditingController(
    text: widget.existing == null ? '3' : _fmt(widget.existing!.credit),
  );
  // Every department has semesters 1–8.
  late int _semester =
      (widget.existing?.semester ?? widget.initialSemester ?? 1).clamp(1, 8);
  late final _marks = TextEditingController(
    text: widget.existing?.marks.toString() ?? '100',
  );
  late final _description = TextEditingController(
    text: widget.existing?.description,
  );

  bool get _isEdit => widget.existing != null;

  static String _fmt(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toString();

  @override
  void dispose() {
    for (final c in [_code, _title, _credit, _marks, _description]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final provider = context.read<CourseProvider>();
    final course = Course(
      code: _code.text.trim().toUpperCase().replaceAll(RegExp(r'[\s_-]+'), ' '),
      title: _title.text.trim(),
      credit: double.parse(_credit.text.trim()),
      semester: _semester,
      marks: int.parse(_marks.text.trim()),
      description: _description.text.trim(),
    );
    final ok = await runWithFeedback(
      context,
      () => _isEdit ? provider.update(course) : provider.add(course),
      success: _isEdit ? 'Course updated' : 'Course added',
    );
    if (ok && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_isEdit ? 'Edit course' : 'Add course')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _code,
              enabled: !_isEdit,
              textCapitalization: TextCapitalization.characters,
              validator: (v) => Validators.required(v, 'Course code'),
              decoration: InputDecoration(
                labelText: 'Course code',
                hintText: 'e.g. PSY 102',
                helperText: _isEdit ? 'Course code cannot be changed' : null,
                prefixIcon: const Icon(Icons.tag_rounded),
              ),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _title,
              textCapitalization: TextCapitalization.words,
              validator: (v) => Validators.required(v, 'Course title'),
              decoration: const InputDecoration(
                labelText: 'Course title',
                hintText: 'e.g. Introduction to Psychology I',
                prefixIcon: Icon(Icons.title_rounded),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _credit,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    validator: (v) {
                      final n = double.tryParse(v?.trim() ?? '');
                      return n == null || n <= 0 ? 'Invalid credit' : null;
                    },
                    decoration: const InputDecoration(
                      labelText: 'Credit',
                      prefixIcon: Icon(Icons.star_outline_rounded),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButtonFormField<int>(
                    initialValue: _semester,
                    isExpanded: true,
                    onChanged: (v) => setState(() => _semester = v ?? 1),
                    items: [
                      for (var n = 1; n <= 8; n++)
                        DropdownMenuItem(
                          value: n,
                          child: Text(semesterLabel(n)),
                        ),
                    ],
                    decoration: const InputDecoration(
                      labelText: 'Semester',
                      prefixIcon: Icon(Icons.layers_outlined),
                    ),
                  ),
                ),
              ],
            ),
            const Padding(
              padding: EdgeInsets.only(top: 6, left: 4),
              child: Text(
                '1 = 1st Year 1st Sem, 2 = 1st Year 2nd Sem … 8 = 4th Year 2nd Sem',
                style: TextStyle(fontSize: 12.5),
              ),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _marks,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              validator: (v) => int.tryParse(v?.trim() ?? '') == null
                  ? 'Invalid marks'
                  : null,
              decoration: const InputDecoration(
                labelText: 'Marks',
                prefixIcon: Icon(Icons.grade_outlined),
              ),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _description,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Description (optional)',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: _save,
              icon: const Icon(Icons.save_outlined),
              label: Text(_isEdit ? 'Save changes' : 'Add course'),
            ),
          ],
        ),
      ),
    );
  }
}

/// 1 → "1st semester".
String semesterLabel(int n) {
  final suffix = switch (n) {
    1 => 'st',
    2 => 'nd',
    3 => 'rd',
    _ => 'th',
  };
  return '$n$suffix semester';
}
