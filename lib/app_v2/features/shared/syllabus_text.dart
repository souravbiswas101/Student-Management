import 'package:material_ui/material_ui.dart';

import '../../../core/theme/theme.dart';

/// Shows syllabus text written in a tiny Markdown subset:
///   `# Heading`, `## Sub-heading`, `- bullet` (or `* bullet`), paragraphs.
/// The same format the lab admin editor will write.
class SyllabusText extends StatelessWidget {
  const SyllabusText(this.source, {super.key});

  final String source;

  @override
  Widget build(BuildContext context) {
    final blocks = <Widget>[];
    for (final raw in source.split('\n')) {
      final line = raw.trimRight();
      if (line.trim().isEmpty) {
        blocks.add(const SizedBox(height: AppSpace.xs));
      } else if (line.startsWith('## ')) {
        blocks.add(
          _gap(
            Text(
              line.substring(3),
              style: AppType.label.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
        );
      } else if (line.startsWith('# ')) {
        blocks.add(_gap(Text(line.substring(2), style: AppType.heading)));
      } else if (line.startsWith('- ') || line.startsWith('* ')) {
        blocks.add(
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpace.xxs),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(AppSpace.xxs, 9, AppSpace.xs, 0),
                  child: SizedBox.square(
                    dimension: 5,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: AppPalette.textMuted,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ),
                Expanded(child: Text(line.substring(2), style: AppType.body)),
              ],
            ),
          ),
        );
      } else {
        blocks.add(
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpace.xxs),
            child: Text(line, style: AppType.body),
          ),
        );
      }
    }
    return SelectionArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: blocks,
      ),
    );
  }

  static Widget _gap(Widget child) => Padding(
    padding: const EdgeInsets.only(top: AppSpace.sm, bottom: AppSpace.xxs),
    child: child,
  );
}
