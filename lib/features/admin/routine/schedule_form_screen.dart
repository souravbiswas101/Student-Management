import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/id_generator.dart';
import '../../../core/utils/time_utils.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/feedback.dart';
import '../../../data/models/class_schedule.dart';
import '../../../providers/course_provider.dart';
import '../../../providers/schedule_provider.dart';
import '../../../providers/teacher_provider.dart';

/// Admin: add or edit one class in the routine.
/// Shows a live warning if the room or teacher is already busy.
class ScheduleFormScreen extends StatefulWidget {
  const ScheduleFormScreen({
    super.key,
    this.existing,
    this.initialCourseCode,
    this.initialTeacherId,
    this.initialDay,
  });

  final ClassSchedule? existing;
  final String? initialCourseCode;
  final String? initialTeacherId;
  final WeekDay? initialDay;

  @override
  State<ScheduleFormScreen> createState() => _ScheduleFormScreenState();
}

class _ScheduleFormScreenState extends State<ScheduleFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _room = TextEditingController(text: widget.existing?.room ?? '');
  late String? _courseCode =
      widget.existing?.courseCode ?? widget.initialCourseCode;
  late String? _teacherId =
      widget.existing?.teacherId ?? widget.initialTeacherId;
  late WeekDay _day =
      widget.existing?.day ??
      widget.initialDay ??
      WeekDayX.fromDateTime(DateTime.now());
  late int _start = widget.existing?.startMinutes ?? 9 * 60;
  late int _end = widget.existing?.endMinutes ?? 10 * 60 + 30;

  bool get _isEdit => widget.existing != null;

  @override
  void dispose() {
    _room.dispose();
    super.dispose();
  }

  ClassSchedule? get _draft {
    if (_courseCode == null || _teacherId == null) return null;
    return ClassSchedule(
      id: widget.existing?.id ?? 'draft',
      courseCode: _courseCode!,
      teacherId: _teacherId!,
      day: _day,
      startMinutes: _start,
      endMinutes: _end,
      room: _room.text.trim(),
    );
  }

  Future<void> _pickTime({required bool start}) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeUtils.toTimeOfDay(start ? _start : _end),
    );
    if (picked == null || !mounted) return;
    setState(() {
      final m = TimeUtils.fromTimeOfDay(picked);
      if (start) {
        final length = _end - _start;
        _start = m;
        // Keep the same class length when moving the start time.
        if (length > 0 && m + length < 24 * 60) _end = m + length;
      } else {
        _end = m;
      }
    });
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final provider = context.read<ScheduleProvider>();
    final draft = _draft!;
    final item = _isEdit ? draft : draft.copyWithId(IdGenerator.next('sch'));
    final ok = await runWithFeedback(
      context,
      () => _isEdit ? provider.update(item) : provider.add(item),
      success: _isEdit ? 'Class updated' : 'Class added to routine',
    );
    if (ok && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final courses = context.watch<CourseProvider>().items;
    final teachers = context.watch<TeacherProvider>().items;
    final draft = _draft;
    final conflict = draft == null || draft.room.isEmpty
        ? null
        : context.watch<ScheduleProvider>().findConflict(draft);
    final badTime = _end <= _start;

    return Scaffold(
      appBar: AppBar(title: Text(_isEdit ? 'Edit class' : 'Add class')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            DropdownButtonFormField<String>(
              initialValue: courses.any((c) => c.code == _courseCode)
                  ? _courseCode
                  : null,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Course',
                prefixIcon: Icon(Icons.menu_book_outlined),
              ),
              items: [
                for (final c in courses)
                  DropdownMenuItem(
                    value: c.code,
                    child: Text(
                      '${c.code} — ${c.title}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              validator: (v) => v == null ? 'Choose a course' : null,
              onChanged: (v) => setState(() => _courseCode = v),
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              initialValue: teachers.any((t) => t.id == _teacherId)
                  ? _teacherId
                  : null,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Teacher',
                prefixIcon: Icon(Icons.person_outline_rounded),
              ),
              items: [
                for (final t in teachers)
                  DropdownMenuItem(
                    value: t.id,
                    child: Text(
                      '${t.name} (${t.designation})',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              validator: (v) => v == null ? 'Choose a teacher' : null,
              onChanged: (v) => setState(() => _teacherId = v),
            ),
            const SizedBox(height: 18),
            const Text('Day', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final d in WeekDay.values)
                  ChoiceChip(
                    label: Text(d.short),
                    selected: _day == d,
                    onSelected: (_) => setState(() => _day = d),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: _TimeBox(
                    label: 'Starts',
                    value: TimeUtils.format(_start),
                    onTap: () => _pickTime(start: true),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _TimeBox(
                    label: 'Ends',
                    value: TimeUtils.format(_end),
                    error: badTime,
                    onTap: () => _pickTime(start: false),
                  ),
                ),
              ],
            ),
            if (badTime)
              Padding(
                padding: const EdgeInsets.only(top: 6, left: 4),
                child: Text(
                  'End time must be after start time',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.error,
                    fontSize: 12.5,
                  ),
                ),
              ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _room,
              onChanged: (_) => setState(() {}),
              validator: (v) => Validators.required(v, 'Room'),
              decoration: const InputDecoration(
                labelText: 'Room',
                hintText: 'e.g. Room 301 or Lab 2',
                prefixIcon: Icon(Icons.meeting_room_outlined),
              ),
            ),
            const SizedBox(height: 16),
            if (conflict != null)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.errorContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.warning_amber_rounded,
                      color: Theme.of(context).colorScheme.error,
                    ),
                    const SizedBox(width: 8),
                    Expanded(child: Text('Time clash: $conflict')),
                  ],
                ),
              )
            else if (draft != null && draft.room.isNotEmpty && !badTime)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.secondary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Row(
                  children: [
                    Icon(
                      Icons.check_circle_outline,
                      color: AppColors.secondary,
                    ),
                    SizedBox(width: 8),
                    Text('Room and teacher are free at this time'),
                  ],
                ),
              ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: conflict != null || badTime ? null : _save,
              icon: const Icon(Icons.save_outlined),
              label: Text(_isEdit ? 'Save changes' : 'Add to routine'),
            ),
          ],
        ),
      ),
    );
  }
}

class _TimeBox extends StatelessWidget {
  const _TimeBox({
    required this.label,
    required this.value,
    required this.onTap,
    this.error = false,
  });

  final String label;
  final String value;
  final VoidCallback onTap;
  final bool error;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: const Icon(Icons.schedule_rounded),
          errorText: error ? '' : null,
          errorStyle: const TextStyle(height: 0, fontSize: 0),
        ),
        child: Text(value, style: const TextStyle(fontSize: 16)),
      ),
    );
  }
}

extension on ClassSchedule {
  ClassSchedule copyWithId(String id) => ClassSchedule(
    id: id,
    courseCode: courseCode,
    teacherId: teacherId,
    day: day,
    startMinutes: startMinutes,
    endMinutes: endMinutes,
    room: room,
  );
}
