import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/supabase/models/models.dart';
import '../../core/formatting.dart';
import '../../routes.dart';
import '../shared/app_bar_title.dart';
import '../shared/syllabus_text.dart';
import '../student/department/department_data.dart';
import 'lab_data.dart';
import 'lab_widgets.dart';

void _snack(BuildContext context, String text) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(text)));

/// Lab admin: courses of the department, one semester at a time.
class LabCoursesScreen extends ConsumerWidget {
  const LabCoursesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dept = ref.watch(labDeptIdProvider);
    final n = ref.watch(labSemesterProvider);
    final semesters = dept == null
        ? const AsyncValue<List<Semester>>.data([])
        : ref.watch(semestersProvider(dept));
    final all = dept == null
        ? const <Course>[]
        : ref.watch(departmentCoursesProvider(dept)).value ?? const [];
    final semester = semesters.value?.where((s) => s.number == n).firstOrNull;
    final courses = semester == null
        ? null
        : ref.watch(semesterCoursesProvider(semester.id!));
    final counts = {
      for (final s in semesters.value ?? const <Semester>[])
        s.number: all.where((c) => c.semesterId == s.id).length,
    };

    return Scaffold(
      appBar: AppBar(title: const Text('Courses')),
      floatingActionButton: semester == null
          ? null
          : FloatingActionButton.extended(
              onPressed: () async {
                final saved = await showCourseForm(
                  context,
                  ref,
                  semesterId: semester.id!,
                );
                if (saved != null && context.mounted) {
                  _snack(context, '${saved.code} added');
                }
              },
              icon: const Icon(LucideIcons.plus, size: AppSizes.icon),
              label: const Text('Add course'),
            ),
      body: Column(
        children: [
          const SizedBox(height: AppSpace.xs),
          SemesterChips(
            selected: n,
            counts: counts,
            onSelect: ref.read(labSemesterProvider.notifier).select,
          ),
          Expanded(
            child: switch (courses) {
              null when semesters.hasError => ErrorState(
                message: '${semesters.error}',
                onRetry: () => ref.invalidate(semestersProvider(dept!)),
              ),
              null =>
                semesters.isLoading
                    ? SkeletonLoader.list(count: 4)
                    : const EmptyState(
                        icon: LucideIcons.layers,
                        title: 'No semesters yet',
                        message: 'Ask the central admin to set up semesters.',
                      ),
              AsyncValue(hasValue: true, value: final list?)
                  when list.isEmpty =>
                EmptyState(
                  icon: LucideIcons.bookOpen,
                  title: 'No courses in the ${ordinal(n)} semester',
                  message: 'Add them one by one with "Add course".',
                ),
              AsyncValue(hasValue: true, value: final list?) => ListView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpace.screen,
                  AppSpace.xs,
                  AppSpace.screen,
                  96,
                ),
                children: [
                  AppTileGroup(
                    children: [
                      for (final c in list)
                        AppListTile(
                          title: '${c.code} · ${c.title}',
                          subtitle:
                              '${c.credit == c.credit.roundToDouble() ? c.credit.toInt() : c.credit} credits',
                          onTap: () => context.go(Routes.labCourse(c.id!)),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (c.type == CourseType.lab)
                                const StatusBadge(label: 'Lab', showDot: false),
                              const Icon(
                                LucideIcons.chevronRight,
                                size: AppSizes.iconSmall,
                                color: AppPalette.textSubtle,
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ],
              ),
              AsyncValue(:final error?) => ErrorState(
                message: '$error',
                onRetry: () =>
                    ref.invalidate(semesterCoursesProvider(semester!.id!)),
              ),
              _ => SkeletonLoader.list(count: 4),
            },
          ),
        ],
      ),
    );
  }
}

/// Lab admin: one course — edit, delete, teacher, syllabus (text + PDF).
class LabCourseScreen extends ConsumerStatefulWidget {
  const LabCourseScreen({
    super.key,
    required this.courseId,
    this.departmentId,
    this.exitTo,
    this.pdfLocation,
  });

  final String courseId;

  /// The course's department (from search). Default: the lab admin's own.
  final String? departmentId;

  /// Where to go after deleting the course. Default: the Courses tab.
  final String? exitTo;

  /// Where "View" opens the PDF. Default: under the Courses tab.
  final String? pdfLocation;

  @override
  ConsumerState<LabCourseScreen> createState() => _LabCourseScreenState();
}

class _LabCourseScreenState extends ConsumerState<LabCourseScreen> {
  final _text = TextEditingController();
  bool _loadedText = false;
  bool _preview = false;
  bool _busy = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action, String done) async {
    setState(() => _busy = true);
    try {
      await action();
      if (mounted) _snack(context, done);
    } on AppException catch (e) {
      if (mounted) _snack(context, e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete(Course c) async {
    final ok = await ConfirmDialog.show(
      context,
      title: 'Delete ${c.code}?',
      message:
          'Its syllabus, teacher assignment and routine entries are removed '
          'too. This can\'t be undone.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!ok || !mounted) return;
    try {
      await ref.read(labActionsProvider).deleteCourse(c.id!);
      if (!mounted) return;
      _snack(context, '${c.code} deleted');
      context.go(widget.exitTo ?? Routes.labCourses);
    } on AppException catch (e) {
      if (mounted) _snack(context, e.message);
    }
  }

  Future<void> _uploadPdf() async {
    final List<PlatformFile> files;
    try {
      files = await FilePicker.pickFiles(
        dialogTitle: 'Choose the syllabus PDF',
        type: FileType.custom,
        allowedExtensions: const ['pdf'],
      );
    } catch (e) {
      if (mounted) _snack(context, 'Could not open the files: $e');
      return;
    }
    if (files.isEmpty || !mounted) return;
    final file = files.first;
    await _run(() async {
      final bytes = await file.readAsBytes();
      await ref
          .read(labActionsProvider)
          .uploadSyllabusPdf(
            departmentId: widget.departmentId,
            courseId: widget.courseId,
            fileName: file.name,
            bytes: bytes,
          );
    }, 'PDF uploaded');
  }

  @override
  Widget build(BuildContext context) {
    final course = ref.watch(courseByIdProvider(widget.courseId));
    final syllabus = ref.watch(syllabusProvider(widget.courseId));
    final session = ref.watch(currentSessionProvider).value;
    final dept = widget.departmentId ?? ref.watch(labDeptIdProvider);
    final teachers = dept == null
        ? const <Teacher>[]
        : ref.watch(departmentTeachersProvider(dept)).value ?? const [];
    final assignments = session == null
        ? const <CourseAssignment>[]
        : ref.watch(sessionAssignmentsProvider(session.id!)).value ?? const [];
    final semesters = dept == null
        ? const <Semester>[]
        : ref.watch(semestersProvider(dept)).value ?? const [];

    if (syllabus case AsyncData(:final value) when !_loadedText) {
      _text.text = value?.content ?? '';
      _loadedText = true;
    }

    final c = course.value;
    if (c == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Course')),
        body: course.isLoading
            ? Padding(
                padding: const EdgeInsets.all(AppSpace.screen),
                child: SkeletonLoader.card(),
              )
            : const EmptyState(
                icon: LucideIcons.bookOpen,
                title: 'Course not found',
              ),
      );
    }
    final semester = semesters.where((s) => s.id == c.semesterId).firstOrNull;
    final teacherId = assignments
        .where((a) => a.courseId == c.id)
        .firstOrNull
        ?.teacherId;
    final teacher = teachers.where((t) => t.id == teacherId).firstOrNull;
    final s = syllabus.value;

    return Scaffold(
      appBar: AppBar(
        title: AppBarTitle(
          c.code,
          subtitle: semester == null
              ? null
              : '${ordinal(semester.number)} semester',
        ),
        actions: [
          IconButton(
            tooltip: 'Edit course',
            icon: const Icon(LucideIcons.pencil),
            onPressed: () => showCourseForm(
              context,
              ref,
              semesterId: c.semesterId,
              existing: c,
            ),
          ),
          IconButton(
            tooltip: 'Delete course',
            icon: const Icon(LucideIcons.trash2),
            onPressed: () => _delete(c),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpace.screen,
          AppSpace.lg,
          AppSpace.screen,
          AppSpace.xxl,
        ),
        children: [
          Text(c.title, style: AppType.display),
          const SizedBox(height: AppSpace.xxs),
          Text(
            '${c.credit == c.credit.roundToDouble() ? c.credit.toInt() : c.credit} credits · ${c.type.label}',
            style: AppType.bodySmall,
          ),

          SectionHeader(
            title: session == null ? 'Teacher' : 'Teacher · ${session.name}',
          ),
          AppTileGroup(
            children: [
              AppListTile(
                leading: teacher == null ? null : MonogramAvatar(teacher.name),
                title: teacher?.name ?? 'Not assigned',
                subtitle: teacher?.designation,
                onTap: session == null
                    ? null
                    : () async {
                        final picked = await showTeacherPicker(
                          context,
                          courseLabel: c.code,
                          teachers: teachers,
                          currentTeacherId: teacherId,
                        );
                        if (picked == null || !mounted) return;
                        await _run(
                          () => ref
                              .read(labActionsProvider)
                              .assignTeacher(
                                courseId: c.id!,
                                sessionId: session.id!,
                                teacherId: picked.isEmpty ? null : picked,
                              ),
                          'Teacher saved',
                        );
                      },
                trailing: teacher == null
                    ? const StatusBadge(
                        label: 'Unassigned',
                        tone: StatusTone.warning,
                      )
                    : const Icon(
                        LucideIcons.chevronRight,
                        size: AppSizes.iconSmall,
                        color: AppPalette.textSubtle,
                      ),
              ),
            ],
          ),

          SectionHeader(
            title: 'Syllabus',
            actionLabel: _preview ? 'Edit' : 'Preview',
            onAction: () => setState(() => _preview = !_preview),
          ),
          if (_preview)
            AppCard(
              child: _text.text.trim().isEmpty
                  ? const Text('Nothing written yet.', style: AppType.bodySmall)
                  : SyllabusText(_text.text),
            )
          else
            AppTextField(
              label: 'Text',
              controller: _text,
              maxLines: 12,
              hint: '# Unit 1\n- Topic one\n- Topic two',
              helper:
                  'Start a line with "# " for a heading, "## " for a '
                  'sub-heading and "- " for a bullet.',
            ),
          const SizedBox(height: AppSpace.sm),
          AppButton(
            label: 'Save syllabus text',
            expand: true,
            loading: _busy,
            onPressed: () => _run(
              () => ref
                  .read(labActionsProvider)
                  .saveSyllabusText(c.id!, _text.text, pdfPath: s?.pdfPath),
              'Syllabus saved',
            ),
          ),

          const SectionHeader(title: 'Syllabus PDF'),
          if (s?.pdfPath != null)
            AppTileGroup(
              children: [
                AppNavTile(
                  icon: LucideIcons.fileText,
                  title: s!.pdfPath!.split('/').last,
                  subtitle: 'Tap to view',
                  onTap: () => context.go(
                    widget.pdfLocation ?? Routes.labCoursePdf(c.id!),
                  ),
                ),
              ],
            ),
          const SizedBox(height: AppSpace.xs),
          Row(
            children: [
              Expanded(
                child: AppButton.secondary(
                  label: s?.pdfPath == null ? 'Upload PDF' : 'Replace PDF',
                  icon: LucideIcons.upload,
                  onPressed: _busy ? null : _uploadPdf,
                ),
              ),
              if (s?.pdfPath != null) ...[
                const SizedBox(width: AppSpace.xs),
                AppButton.tertiary(
                  label: 'Remove',
                  onPressed: _busy
                      ? null
                      : () => _run(
                          () => ref
                              .read(labActionsProvider)
                              .removeSyllabusPdf(s!),
                          'PDF removed',
                        ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
