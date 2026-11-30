import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/feedback.dart';
import '../../../data/services/edutrack_api.dart';
import '../../../providers/admin_actions.dart';

/// Largest file the app sends. Files go to the server as base64 (about
/// 33% bigger) and Vercel refuses request bodies over 4.5 MB, so 3 MB is
/// the most that safely fits. The backend limit matches (src/app.js).
const int maxUploadBytes = 3 * 1024 * 1024;

/// Largest pasted / converted text sent in one upload (not base64).
const int maxUploadTextBytes = 4 * 1024 * 1024;

/// A message when a file of [bytes] is too big to upload, else null.
String? uploadSizeError(String fileName, int bytes) {
  if (bytes <= maxUploadBytes) return null;
  final mb = (bytes / (1024 * 1024)).toStringAsFixed(1);
  return '$fileName is $mb MB — the largest file you can upload is 3 MB. '
      'Split it into smaller files, or save only the needed pages/sheet.';
}

enum UploadKind {
  routine(
    title: 'Upload routine',
    template:
        'course,teacher,day,start,end,room\n'
        'PSY 102,teacher@uni.edu,Sun,9:00 AM,10:30 AM,Room 301\n'
        'PSY 112,Teacher Full Name,Mon,11:00,12:30,Room 302\n',
    help:
        'One class per row. "teacher" can be the teacher\'s email or full '
        'name. Day: Sat, Sun, Mon, Tue, Wed, Thu, Fri. Time: 9:00 AM or 13:30.',
  ),
  syllabus(
    title: 'Upload syllabus',
    template:
        'code,title,credit,semester,marks,description\n'
        'PSY 102,Introduction to Psychology I,3,1,100,\n'
        'PSY 150,Introduction to Psychology II,3,2,100,\n',
    help:
        'One course per row. Semester 1–8 (1 = 1st Year 1st Sem … '
        '8 = 4th Year 2nd Sem). Existing course codes are updated.',
  ),
  exams(
    title: 'Upload exam routine',
    template:
        'course,type,date,start,end,room\n'
        'PSY 102,mid,15/12/2026,10:00 AM,11:30 AM,Room 301\n'
        'PSY 112,final,2027-01-10,10:00 AM,1:00 PM,Hall 2\n',
    help:
        'One exam per row. type: mid or final (or choose below for the whole '
        'file). Date: 15/12/2026, 15 Dec 2026 or 2026-12-15. A course that '
        'already has that exam is updated, not added twice.',
  ),
  departments(
    title: 'Upload departments',
    template:
        'code,name,faculty\n'
        'PHY,Department of Physics,Faculty of Science\n'
        'ENG,Department of English,Faculty of Arts\n',
    help:
        'One department per row. A plain list of names also works — codes '
        'are made from the name. Existing codes are updated.',
  );

  /// Name the server uses for this kind.
  String get apiName => name;

  const UploadKind({
    required this.title,
    required this.template,
    required this.help,
  });

  final String title;
  final String template;
  final String help;
}

/// Admin: upload the routine, the syllabus or (main admin) the department
/// list from any file — CSV, Excel, Word, PDF, text or JSON, one or many at
/// once. The server turns each file into rows, the admin checks/edits them
/// here, then uploads. The server checks every row and saves nothing if a
/// row is wrong, so a bad file can't half-break the routine.
class CsvUploadScreen extends StatefulWidget {
  const CsvUploadScreen({super.key, required this.kind});

  final UploadKind kind;

  static Future<void> open(BuildContext context, UploadKind kind) =>
      Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => CsvUploadScreen(kind: kind)));

  @override
  State<CsvUploadScreen> createState() => _CsvUploadScreenState();
}

class _CsvUploadScreenState extends State<CsvUploadScreen> {
  final _text = TextEditingController();
  String? _fileName;
  String? _readNote;
  bool _replace = false;
  bool _busy = false;
  bool _converting = false;
  String? _error;

  bool get _isRoutine => widget.kind == UploadKind.routine;
  bool get _isExams => widget.kind == UploadKind.exams;

  /// Exams: type for rows that don't say mid/final.
  String _examType = 'mid';

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  int get _rowCount =>
      const LineSplitter()
          .convert(_text.text)
          .where((l) => l.trim().isNotEmpty)
          .length -
      1;

  Future<void> _pickFiles() async {
    final List<PlatformFile> files;
    try {
      files = await FilePicker.pickFiles(
        dialogTitle: 'Choose file(s)',
        type: FileType.any,
      );
    } catch (e) {
      if (mounted) {
        showAppSnack(context, 'Could not open the files: $e', error: true);
      }
      return;
    }
    if (files.isEmpty || !mounted) return;

    setState(() {
      _converting = true;
      _error = null;
    });
    final api = context.read<EduTrackApi>();
    final header = widget.kind.template.split('\n').first;
    final dataRows = <String>[];
    final read = <String>[];
    final failed = <String>[];
    for (final file in files) {
      try {
        // Check before reading the file into memory and sending it
        // (length() is null when the platform can't tell).
        final size = await file.length();
        final tooBig = size == null ? null : uploadSizeError(file.name, size);
        if (tooBig != null) {
          failed.add(tooBig);
          continue;
        }
        final bytes = await file.readAsBytes();
        final stillTooBig = uploadSizeError(file.name, bytes.length);
        if (stillTooBig != null) {
          failed.add(stillTooBig);
          continue;
        }
        final r = await api.convertFile(
          kind: widget.kind.apiName,
          fileName: file.name,
          bytes: bytes,
        );
        dataRows.addAll(
          const LineSplitter()
              .convert(r.csv)
              .skip(1)
              .where((l) => l.trim().isNotEmpty),
        );
        read.add('${file.name} (${r.source}, ${r.rows} rows)');
      } on AppException catch (e) {
        failed.add(e.message);
      } catch (e) {
        failed.add('${file.name}: $e');
      }
    }
    if (!mounted) return;
    setState(() {
      _converting = false;
      if (dataRows.isNotEmpty) {
        _text.text = '$header\n${dataRows.join('\n')}\n';
      }
      _fileName = files.length == 1
          ? files.first.name
          : '${files.length} files';
      _readNote = read.isEmpty
          ? null
          : 'Read ${read.join(', ')}. Check the rows below — you can edit '
                'them before uploading.';
      _error = failed.isEmpty ? null : failed.join('\n');
    });
  }

  Future<void> _upload() async {
    if (_rowCount < 1) {
      setState(() => _error = 'Add a header row and at least one data row.');
      return;
    }
    if (utf8.encode(_text.text).length > maxUploadTextBytes) {
      setState(
        () => _error =
            'This is too much text for one upload (max about 4 MB). '
            'Upload it in two or more parts.',
      );
      return;
    }
    if ((_isRoutine || _isExams) && _replace) {
      final ok = await confirmDialog(
        context,
        title: _isRoutine
            ? 'Replace the whole routine?'
            : 'Replace the old exam routine?',
        message: _isRoutine
            ? 'All current classes will be deleted and replaced by the '
                  '$_rowCount rows of this file.'
            : 'The current exams of the type(s) in this file (mid and/or '
                  'final) will be deleted and replaced by these $_rowCount rows.',
        confirmLabel: 'Replace',
      );
      if (!ok || !mounted) return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final actions = context.read<AdminActions>();
    final api = context.read<EduTrackApi>();
    try {
      final r = switch (widget.kind) {
        UploadKind.routine => await actions.uploadRoutine(
          _text.text,
          replace: _replace,
        ),
        UploadKind.syllabus => await actions.uploadSyllabus(_text.text),
        UploadKind.exams => await actions.uploadExams(
          _text.text,
          defaultType: _examType,
          replace: _replace,
        ),
        UploadKind.departments => await api.uploadDepartments(_text.text),
      };
      if (!mounted) return;
      showAppSnack(context, switch (widget.kind) {
        UploadKind.routine => '${r.added} class(es) added to the routine',
        UploadKind.syllabus =>
          '${r.added} course(s) added, ${r.updated} updated',
        UploadKind.exams => '${r.added} exam(s) added, ${r.updated} updated',
        UploadKind.departments =>
          '${r.added} department(s) added, ${r.updated} updated',
      });
      Navigator.pop(context);
    } on AppException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final kind = widget.kind;
    return Scaffold(
      appBar: AppBar(title: Text(kind.title)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Any file works',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Excel (.xlsx), Word (.docx), PDF, CSV, text or JSON — '
                    'pick one or many. Columns can be in any order; a header '
                    'row helps. Old .xls/.doc: "Save as" .xlsx/.docx first. '
                    'Scanned pictures can\'t be read.',
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'Columns',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    kind.help,
                    style: const TextStyle(color: AppColors.textSecondary),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.background,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: SelectableText(
                      kind.template,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                  Wrap(
                    spacing: 8,
                    children: [
                      TextButton.icon(
                        onPressed: () => setState(() {
                          _text.text = kind.template;
                          _fileName = null;
                        }),
                        icon: const Icon(Icons.edit_note_rounded),
                        label: const Text('Use template'),
                      ),
                      TextButton.icon(
                        onPressed: () async {
                          await Clipboard.setData(
                            ClipboardData(text: kind.template),
                          );
                          if (context.mounted) {
                            showAppSnack(context, 'Template copied');
                          }
                        },
                        icon: const Icon(Icons.copy_rounded),
                        label: const Text('Copy'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 52)),
            onPressed: _busy || _converting ? null : _pickFiles,
            icon: _converting
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2.2),
                  )
                : const Icon(Icons.upload_file_rounded),
            label: Text(
              _converting
                  ? 'Reading file…'
                  : _fileName ?? 'Choose file(s) — Excel, Word, PDF, CSV, text',
            ),
          ),
          if (_readNote != null)
            Padding(
              padding: const EdgeInsets.only(top: 8, left: 4),
              child: Text(
                _readNote!,
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 12.5,
                ),
              ),
            ),
          const SizedBox(height: 12),
          TextField(
            controller: _text,
            minLines: 6,
            maxLines: 14,
            onChanged: (_) => setState(() {}),
            style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
            decoration: const InputDecoration(
              labelText: 'Rows (CSV) — paste or edit here',
              alignLabelWithHint: true,
            ),
          ),
          if (_rowCount > 0)
            Padding(
              padding: const EdgeInsets.only(top: 6, left: 4),
              child: Text('$_rowCount row(s)'),
            ),
          if (_isExams) ...[
            const SizedBox(height: 12),
            const Text(
              'Rows without a type are',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'mid', label: Text('Mid term')),
                ButtonSegment(value: 'final', label: Text('Final')),
              ],
              selected: {_examType},
              onSelectionChanged: (v) => setState(() => _examType = v.first),
            ),
            const SizedBox(height: 8),
            Card(
              child: SwitchListTile(
                value: _replace,
                onChanged: (v) => setState(() => _replace = v),
                title: const Text('Replace old exam routine'),
                subtitle: Text(
                  _replace
                      ? 'Old exams of the same type are deleted first'
                      : 'Rows are added; existing course exams are updated',
                ),
              ),
            ),
          ],
          if (_isRoutine) ...[
            const SizedBox(height: 8),
            Card(
              child: SwitchListTile(
                value: _replace,
                onChanged: (v) => setState(() => _replace = v),
                title: const Text('Replace current routine'),
                subtitle: Text(
                  _replace
                      ? 'Old classes are deleted first'
                      : 'Rows are added to the current routine',
                ),
              ),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.errorContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(_error!),
            ),
          ],
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: _busy || _converting ? null : _upload,
            icon: _busy
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.cloud_upload_outlined),
            label: const Text('Upload'),
          ),
        ],
      ),
    );
  }
}
