import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/constants/api_config.dart';
import '../../core/services/debug_log.dart';
import '../../core/services/key_value_store.dart';
import '../../data/services/edutrack_api.dart';
import '../../providers/auth_provider.dart';

/// Shows on the phone what the app is doing: the server address it uses,
/// a "test connection" button, and a timed log of every server call,
/// error and crash. Open it with the floating bug button.
class DebugScreen extends StatefulWidget {
  const DebugScreen({super.key});

  @override
  State<DebugScreen> createState() => _DebugScreenState();
}

class _DebugScreenState extends State<DebugScreen> {
  late final TextEditingController _url;
  bool _errorsOnly = false;
  bool _testing = false;
  String? _testResult;
  bool _testOk = false;

  @override
  void initState() {
    super.initState();
    _url = TextEditingController(
      text: context.read<EduTrackApi>().client.baseUrl,
    );
  }

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final client = context.read<EduTrackApi>().client;
    final store = context.read<KeyValueStore>();
    final auth = context.read<AuthProvider>();
    final url = ApiConfig.normalize(_url.text);
    _url.text = url;
    client.baseUrl = url;
    await store.setString(ApiConfig.storeKey, url);
    DebugLog.instance.info('Config', 'Server address set to $url');
    await _test();
    await auth.refreshStatus();
  }

  Future<void> _reset() async {
    final client = context.read<EduTrackApi>().client;
    await context.read<KeyValueStore>().remove(ApiConfig.storeKey);
    client.baseUrl = ApiConfig.defaultBaseUrl;
    _url.text = ApiConfig.defaultBaseUrl;
    DebugLog.instance.info('Config', 'Server address reset to default');
    if (mounted) setState(() {});
  }

  Future<void> _test() async {
    final client = context.read<EduTrackApi>().client;
    setState(() {
      _testing = true;
      _testResult = null;
    });
    try {
      await client.get('/health');
      _testOk = true;
      _testResult = 'Connected to ${client.baseUrl} ✓';
    } catch (e) {
      _testOk = false;
      _testResult = '$e';
    }
    if (mounted) setState(() => _testing = false);
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: DebugLog.instance.asText()));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Log copied')));
  }

  @override
  Widget build(BuildContext context) {
    final log = context.watch<DebugLog>();
    final entries = log.entries.reversed
        .where((e) => !_errorsOnly || e.level != LogLevel.info)
        .toList();
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Debug'),
        actions: [
          IconButton(
            tooltip: 'Copy log',
            icon: const Icon(Icons.copy_rounded),
            onPressed: _copy,
          ),
          IconButton(
            tooltip: 'Clear log',
            icon: const Icon(Icons.delete_outline_rounded),
            onPressed: log.clear,
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _url,
                  keyboardType: TextInputType.url,
                  autocorrect: false,
                  decoration: const InputDecoration(
                    labelText: 'Server address',
                    helperText:
                        'Your computer\'s Wi-Fi IP, e.g. 192.168.0.105 '
                        '(port 3000 and /api are added)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _testing ? null : _save,
                        icon: const Icon(Icons.save_rounded),
                        label: const Text('Save & test'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton(
                      onPressed: _testing ? null : _test,
                      child: const Text('Test'),
                    ),
                    TextButton(onPressed: _reset, child: const Text('Reset')),
                  ],
                ),
                if (_testing) const LinearProgressIndicator(),
                if (_testResult != null)
                  Container(
                    margin: const EdgeInsets.only(top: 6),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: _testOk
                          ? Colors.green.withValues(alpha: 0.12)
                          : scheme.errorContainer,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(_testResult!),
                  ),
                Row(
                  children: [
                    Text(
                      '${log.entries.length} lines · ${log.errorCount} errors',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const Spacer(),
                    const Text('Problems only'),
                    Switch(
                      value: _errorsOnly,
                      onChanged: (v) => setState(() => _errorsOnly = v),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: entries.isEmpty
                ? const Center(child: Text('Nothing logged yet'))
                : ListView.separated(
                    itemCount: entries.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (_, i) => _LogTile(entry: entries[i]),
                  ),
          ),
        ],
      ),
    );
  }
}

class _LogTile extends StatelessWidget {
  const _LogTile({required this.entry});

  final LogEntry entry;

  @override
  Widget build(BuildContext context) {
    final color = switch (entry.level) {
      LogLevel.error => Colors.red.shade700,
      LogLevel.warn => Colors.orange.shade800,
      LogLevel.info => Colors.blueGrey.shade700,
    };
    final day = entry.time;
    final today = DateTime.now();
    final sameDay =
        day.year == today.year &&
        day.month == today.month &&
        day.day == today.day;
    return InkWell(
      onLongPress: () =>
          Clipboard.setData(ClipboardData(text: entry.toString())),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${sameDay ? '' : '${day.day}/${day.month} '}'
              '${entry.timeLabel}  ${entry.level.name.toUpperCase()}  '
              '${entry.tag}',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
            SelectableText(
              entry.message,
              style: TextStyle(
                fontSize: 12.5,
                fontFamily: 'monospace',
                color: entry.level == LogLevel.info ? null : color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
