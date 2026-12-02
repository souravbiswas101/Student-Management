import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';

/// EduTrack logo: an open book with a few lines of text and an amber
/// bookmark, on a flat bottle-green tile. Drawn in code (sharp at any size,
/// no image asset). The same drawing makes the launcher icon
/// (tool/launcher_icons_test.dart).
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 96});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'EduTrack logo',
      image: true,
      child: SizedBox.square(
        dimension: size,
        child: const CustomPaint(painter: LogoPainter()),
      ),
    );
  }
}

class LogoPainter extends CustomPainter {
  const LogoPainter({this.cornerRadius = 0.24});

  /// Corner radius as a share of the side (0 = square).
  final double cornerRadius;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    Offset p(double x, double y) => Offset(x * s, y * s);

    // Tile.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Offset.zero & Size.square(s),
        Radius.circular(s * cornerRadius),
      ),
      Paint()..color = AppPalette.accent,
    );

    // Pages: gentle curves meeting at the spine.
    Path page({required bool left}) {
      double x(double v) => left ? v : 1 - v;
      return Path()
        ..moveTo(p(0.5, 0.33).dx, p(0.5, 0.33).dy)
        ..cubicTo(
          p(x(0.43), 0.28).dx,
          p(x(0.43), 0.28).dy,
          p(x(0.31), 0.27).dx,
          p(x(0.31), 0.27).dy,
          p(x(0.20), 0.30).dx,
          p(x(0.20), 0.30).dy,
        )
        ..lineTo(p(x(0.20), 0.71).dx, p(x(0.20), 0.71).dy)
        ..cubicTo(
          p(x(0.31), 0.68).dx,
          p(x(0.31), 0.68).dy,
          p(x(0.43), 0.69).dx,
          p(x(0.43), 0.69).dy,
          p(0.5, 0.74).dx,
          p(0.5, 0.74).dy,
        )
        ..close();
    }

    canvas.drawPath(page(left: true), Paint()..color = AppPalette.accentTint);
    canvas.drawPath(page(left: false), Paint()..color = Colors.white);

    // Lines of text on both pages.
    final line = Paint()
      ..color = AppPalette.accent.withValues(alpha: 0.32)
      ..strokeWidth = s * 0.022
      ..strokeCap = StrokeCap.round;
    for (final (y, short) in [(0.46, false), (0.54, false), (0.62, true)]) {
      canvas.drawLine(p(0.27, y), p(short ? 0.37 : 0.43, y), line);
      canvas.drawLine(p(0.57, y), p(short ? 0.63 : 0.73, y), line);
    }

    // Spine.
    canvas.drawLine(
      p(0.5, 0.34),
      p(0.5, 0.73),
      Paint()
        ..color = AppPalette.accent
        ..strokeWidth = s * 0.016
        ..strokeCap = StrokeCap.round,
    );

    // Amber bookmark hanging from the right page.
    canvas.drawPath(
      Path()
        ..moveTo(p(0.64, 0.27).dx, p(0.64, 0.27).dy)
        ..lineTo(p(0.71, 0.27).dx, p(0.71, 0.27).dy)
        ..lineTo(p(0.71, 0.41).dx, p(0.71, 0.41).dy)
        ..lineTo(p(0.675, 0.38).dx, p(0.675, 0.38).dy)
        ..lineTo(p(0.64, 0.41).dx, p(0.64, 0.41).dy)
        ..close(),
      Paint()..color = AppPalette.secondary,
    );
  }

  @override
  bool shouldRepaint(covariant LogoPainter oldDelegate) =>
      oldDelegate.cornerRadius != cornerRadius;
}
