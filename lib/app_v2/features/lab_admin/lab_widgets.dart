import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/supabase/models/models.dart';
import '../../core/formatting.dart';
import '../../core/routine_logic.dart';
import 'lab_data.dart';

/// 1st … 8th semester chips (horizontal).
class SemesterChips extends StatelessWidget {
  const SemesterChips({
    super.key,
    required this.selected,
    required this.onSelect,
    this.counts = const {},
  });

  final int selected;
  final ValueChanged<int> onSelect;

  /// Optional number shown on each chip (e.g. courses).
  final Map<int, int> counts;

  @override
  Widget build(BuildContext context) {
    // Wraps to two lines on small phones: every semester stays visible.
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.screen),
      child: Wrap(
        spacing: AppSpace.xs,
        runSpacing: AppSpace.xxs,
        children: [
          for (var n = 1; n <= 8; n++)
            ChoiceChip(
              label: Text(
                counts.containsKey(n)
                    ? '${ordinal(n)} · ${counts[n]}'
                    : ordinal(n),
              ),
              tooltip: '${ordinal(n)} semester',
              selected: n == selected,
              onSelected: (_) => onSelect(n),
            ),
        ],
      ),
    );
  }
}

/// Read-only field that opens a time picker; text is "HH:MM".
class TimePickerField extends StatelessWidget {
  const TimePickerField({
    super.key,
    required this.label,
    required this.controller,
  });

  final String label;
  final TextEditingController controller;

  @override
  Widget build(BuildContext context) {
    return AppTextField(
      label: label,
      controller: controller,
      readOnly: true,
      hint: '09:00',
      validator: (v) => (v ?? '').isEmpty ? 'Pick a time' : null,
      onTap: () async {
        final now = controller.text.isEmpty
            ? const TimeOfDay(hour: 9, minute: 0)
            : TimeOfDay(
                hour: ClockTime.parse(controller.text).hour,
                minute: ClockTime.parse(controller.text).minute,
              );
        final t = await showTimePicker(context: context, initialTime: now);
        if (t != null) controller.text = ClockTime(t.hour, t.minute).toDb();
      },
    );
  }
}

/// Read-only field that opens a date picker; text is "YYYY-MM-DD".
/// Dates before [first] (Dhaka today) can't be picked.
class DatePickerField extends StatelessWidget {
  const DatePickerField({
    super.key,
    required this.label,
    required this.controller,
    required this.first,
  });

  final String label;
  final TextEditingController controller;
  final DateTime first;

  @override
  Widget build(BuildContext context) {
    return AppTextField(
      label: label,
      controller: controller,
      readOnly: true,
      hint: 'Choose a date',
      validator: (v) {
        if ((v ?? '').isEmpty) return 'Pick a date';
        final d = parseDate(v)!;
        return d.isBefore(dateOnly(first)) ? 'This date has passed' : null;
      },
      onTap: () async {
        final current = parseDate(
          controller.text.isEmpty ? null : controller.text,
        );
        final d = await showDatePicker(
          context: context,
          firstDate: dateOnly(first),
          lastDate: DateTime(first.year + 2),
          initialDate: current != null && !current.isBefore(dateOnly(first))
              ? current
              : dateOnly(first),
        );
        if (d != null) controller.text = formatDate(d)!;
      },
    );
  }
}

// ---------------------------------------------------------------- courses

/// Add (no [existing]) or edit a course of [semesterId].
Future<Course?> showCourseForm(
  BuildContext context,
  WidgetRef ref, {
  required String semesterId,
  Course? existing,
}) {
  final code = TextEditingController(text: existing?.code);
  final title = TextEditingController(text: existing?.title);
  final credit = TextEditingController(
    text: existing == null ? '3' : _credit(existing.credit),
  );
  var type = existing?.type ?? CourseType.theory;

  return BottomSheetForm.show<Course>(
    context,
    title: existing == null ? 'Add course' : 'Edit course',
    submitLabel: existing == null ? 'Add course' : 'Save changes',
    fields: [
      AppTextField(
        label: 'Code',
        controller: code,
        hint: 'CSE 3101',
        textInputAction: TextInputAction.next,
        inputFormatters: [
          TextInputFormatter.withFunction(
            (_, v) => v.copyWith(text: v.text.toUpperCase()),
          ),
        ],
        validator: (v) =>
            (v ?? '').trim().length < 3 ? 'Enter the course code' : null,
      ),
      AppTextField(
        label: 'Title',
        controller: title,
        hint: 'Operating Systems',
        textInputAction: TextInputAction.next,
        validator: (v) =>
            (v ?? '').trim().isEmpty ? 'Enter the course title' : null,
      ),
      AppTextField(
        label: 'Credit',
        controller: credit,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        validator: (v) {
          final n = double.tryParse((v ?? '').trim());
          return n == null || n <= 0 || n > 12 ? 'Enter 0.5 to 12' : null;
        },
      ),
      AppDropdown<CourseType>(
        label: 'Type',
        value: type,
        items: [for (final t in CourseType.values) AppDropdownItem(t, t.label)],
        onChanged: (v) => type = v ?? CourseType.theory,
      ),
    ],
    onSubmit: () => ref
        .read(labActionsProvider)
        .saveCourse(
          Course(
            id: existing?.id,
            semesterId: semesterId,
            code: code.text.trim().replaceAll(RegExp(r'\s+'), ' '),
            title: title.text.trim(),
            credit: double.parse(credit.text.trim()),
            type: type,
          ),
        ),
  );
}

String _credit(double c) =>
    c == c.roundToDouble() ? c.toInt().toString() : c.toString();

// --------------------------------------------------------------- teachers

Future<Teacher?> showTeacherForm(
  BuildContext context,
  WidgetRef ref, {
  required String departmentId,
  Teacher? existing,
}) {
  final name = TextEditingController(text: existing?.name);
  final designation = TextEditingController(
    text: existing?.designation ?? 'Lecturer',
  );
  final email = TextEditingController(text: existing?.email);
  final phone = TextEditingController(text: existing?.phone);
  String? opt(TextEditingController c) =>
      c.text.trim().isEmpty ? null : c.text.trim();

  return BottomSheetForm.show<Teacher>(
    context,
    title: existing == null ? 'Add teacher' : 'Edit teacher',
    submitLabel: existing == null ? 'Add teacher' : 'Save changes',
    fields: [
      AppTextField(
        label: 'Name',
        controller: name,
        textInputAction: TextInputAction.next,
        validator: (v) => (v ?? '').trim().isEmpty ? 'Enter the name' : null,
      ),
      AppTextField(
        label: 'Designation',
        controller: designation,
        hint: 'Assistant Professor',
        textInputAction: TextInputAction.next,
        validator: (v) =>
            (v ?? '').trim().isEmpty ? 'Enter the designation' : null,
      ),
      AppTextField(
        label: 'Email',
        controller: email,
        optional: true,
        keyboardType: TextInputType.emailAddress,
        textInputAction: TextInputAction.next,
        validator: (v) {
          final t = (v ?? '').trim();
          return t.isEmpty || RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(t)
              ? null
              : 'Enter a valid email';
        },
      ),
      AppTextField(
        label: 'Phone',
        controller: phone,
        optional: true,
        keyboardType: TextInputType.phone,
      ),
    ],
    onSubmit: () => ref
        .read(labActionsProvider)
        .saveTeacher(
          Teacher(
            id: existing?.id,
            departmentId: departmentId,
            name: name.text.trim(),
            designation: designation.text.trim(),
            email: opt(email),
            phone: opt(phone),
          ),
        ),
  );
}

/// Picks this session's teacher for a course. Returns the teacher id,
/// '' for "not assigned", or null when closed.
Future<String?> showTeacherPicker(
  BuildContext context, {
  required String courseLabel,
  required List<Teacher> teachers,
  String? currentTeacherId,
}) {
  String? picked = currentTeacherId ?? '';
  return BottomSheetForm.show<String>(
    context,
    title: 'Teacher for $courseLabel',
    description: teachers.isEmpty
        ? 'Add teachers first (More → Teachers).'
        : 'For the current academic session.',
    submitLabel: 'Save',
    fields: [
      AppDropdown<String>(
        label: 'Teacher',
        value: picked,
        items: [
          const AppDropdownItem('', 'Not assigned'),
          for (final t in teachers)
            AppDropdownItem(t.id!, '${t.name} · ${t.designation}'),
        ],
        onChanged: (v) => picked = v,
      ),
    ],
    onSubmit: () async => picked ?? '',
  );
}

// ---------------------------------------------------------------- entries

/// Add (no [existing]) or edit a routine entry. Checks the routine's own
/// entries first; the database checks rooms and teachers too.
Future<RoutineEntry?> showEntryForm(
  BuildContext context,
  WidgetRef ref, {
  required Routine routine,
  required List<Course> courses,
  required List<RoutineEntry> entries,
  required DateTime dhakaToday,
  RoutineEntry? existing,
}) {
  final isClass = routine.type == RoutineType.classRoutine;
  String? courseId = existing?.courseId;
  int day = existing?.dayOfWeek ?? 7;
  final date = TextEditingController(text: formatDate(existing?.examDate));
  final start = TextEditingController(text: existing?.startTime.toDb());
  final end = TextEditingController(text: existing?.endTime.toDb());
  final room = TextEditingController(text: existing?.room);
  final codes = {for (final c in courses) c.id!: c.code};

  return BottomSheetForm.show<RoutineEntry>(
    context,
    title: existing == null
        ? (isClass ? 'Add class' : 'Add exam')
        : (isClass ? 'Edit class' : 'Edit exam'),
    submitLabel: 'Save',
    fields: [
      AppDropdown<String>(
        label: 'Course',
        value: courseId,
        hint: courses.isEmpty ? 'Add courses first' : 'Choose a course',
        items: [
          for (final c in courses)
            AppDropdownItem(c.id!, '${c.code} · ${c.title}'),
        ],
        onChanged: courses.isEmpty ? null : (v) => courseId = v,
        validator: (v) => v == null ? 'Choose a course' : null,
      ),
      if (isClass)
        AppDropdown<int>(
          label: 'Day',
          value: day,
          items: [for (final d in weekDays) AppDropdownItem(d, weekdayName(d))],
          onChanged: (v) => day = v ?? day,
        )
      else
        DatePickerField(
          label: 'Exam date',
          controller: date,
          first: dhakaToday,
        ),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: TimePickerField(label: 'Starts', controller: start),
          ),
          const SizedBox(width: AppSpace.sm),
          Expanded(
            child: TimePickerField(label: 'Ends', controller: end),
          ),
        ],
      ),
      AppTextField(label: 'Room', controller: room, hint: 'Room 301'),
    ],
    onSubmit: () async {
      final draft = RoutineEntry(
        id: existing?.id,
        routineId: routine.id!,
        courseId: courseId!,
        dayOfWeek: isClass ? day : null,
        examDate: isClass ? null : parseDate(date.text),
        startTime: ClockTime.parse(start.text),
        endTime: ClockTime.parse(end.text),
        room: room.text.trim().isEmpty ? null : room.text.trim(),
      );
      final clash = localClash(draft, entries, codes);
      if (clash != null) throw clash;
      return ref.read(labActionsProvider).saveEntry(draft);
    },
  );
}
