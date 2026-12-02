import 'package:material_ui/material_ui.dart';

import '../../../core/theme/theme.dart';

/// [text] with every match of [query] (case-insensitive, spaces optional so
/// "cse3101" marks "CSE 3101") shown in accent, semibold.
class HighlightedText extends StatelessWidget {
  const HighlightedText(
    this.text, {
    super.key,
    required this.query,
    this.style = AppType.label,
    this.maxLines = 2,
  });

  final String text;
  final String query;
  final TextStyle style;
  final int maxLines;

  /// [start, end) ranges in [text] that match [query].
  static List<(int, int)> matches(String text, String query) {
    final needle = query.replaceAll(' ', '').toLowerCase();
    if (needle.isEmpty) return const [];
    // Text without spaces, remembering where each kept character was.
    final positions = <int>[];
    final buffer = StringBuffer();
    for (var i = 0; i < text.length; i++) {
      if (text[i] != ' ') {
        positions.add(i);
        buffer.write(text[i].toLowerCase());
      }
    }
    final hay = buffer.toString();
    final ranges = <(int, int)>[];
    var from = 0;
    while (true) {
      final at = hay.indexOf(needle, from);
      if (at < 0) break;
      ranges.add((positions[at], positions[at + needle.length - 1] + 1));
      from = at + needle.length;
    }
    return ranges;
  }

  @override
  Widget build(BuildContext context) {
    final ranges = matches(text, query);
    final strong = style.copyWith(
      color: AppPalette.accent,
      fontWeight: FontWeight.w600,
    );
    final spans = <TextSpan>[];
    var at = 0;
    for (final (s, e) in ranges) {
      if (s > at) spans.add(TextSpan(text: text.substring(at, s)));
      spans.add(TextSpan(text: text.substring(s, e), style: strong));
      at = e;
    }
    if (at < text.length) spans.add(TextSpan(text: text.substring(at)));
    return Text.rich(
      TextSpan(style: style, children: spans),
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
    );
  }
}
