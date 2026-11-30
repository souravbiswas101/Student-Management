import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

/// EduTrack logo: a graduation cap resting on an open book,
/// inside a rounded gradient badge. Drawn in code, so it stays
/// sharp at any size and needs no image asset.
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 96});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: AppColors.brandGradient,
        borderRadius: BorderRadius.circular(size * 0.28),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.35),
            blurRadius: size * 0.25,
            offset: Offset(0, size * 0.10),
          ),
        ],
      ),
      child: CustomPaint(painter: _LogoPainter()),
    );
  }
}

class _LogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final white = Paint()..color = Colors.white;
    final soft = Paint()..color = Colors.white.withValues(alpha: 0.75);

    // ---- Open book (two pages) ----
    final leftPage = Path()
      ..moveTo(s * 0.50, s * 0.58)
      ..quadraticBezierTo(s * 0.36, s * 0.52, s * 0.20, s * 0.56)
      ..lineTo(s * 0.20, s * 0.78)
      ..quadraticBezierTo(s * 0.36, s * 0.74, s * 0.50, s * 0.80)
      ..close();
    final rightPage = Path()
      ..moveTo(s * 0.50, s * 0.58)
      ..quadraticBezierTo(s * 0.64, s * 0.52, s * 0.80, s * 0.56)
      ..lineTo(s * 0.80, s * 0.78)
      ..quadraticBezierTo(s * 0.64, s * 0.74, s * 0.50, s * 0.80)
      ..close();
    canvas.drawPath(leftPage, soft);
    canvas.drawPath(rightPage, white);

    // Spine line
    canvas.drawLine(
      Offset(s * 0.50, s * 0.58),
      Offset(s * 0.50, s * 0.80),
      Paint()
        ..color = AppColors.primary.withValues(alpha: 0.5)
        ..strokeWidth = s * 0.015,
    );

    // ---- Graduation cap ----
    final capTop = Path()
      ..moveTo(s * 0.50, s * 0.18)
      ..lineTo(s * 0.82, s * 0.32)
      ..lineTo(s * 0.50, s * 0.46)
      ..lineTo(s * 0.18, s * 0.32)
      ..close();
    canvas.drawPath(capTop, white);

    final capBase = Path()
      ..moveTo(s * 0.32, s * 0.38)
      ..lineTo(s * 0.32, s * 0.48)
      ..quadraticBezierTo(s * 0.50, s * 0.57, s * 0.68, s * 0.48)
      ..lineTo(s * 0.68, s * 0.38)
      ..lineTo(s * 0.50, s * 0.46)
      ..close();
    canvas.drawPath(capBase, soft);

    // ---- Tassel (amber accent) ----
    final tassel = Paint()
      ..color = AppColors.accent
      ..strokeWidth = s * 0.025
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(s * 0.50, s * 0.32),
      Offset(s * 0.76, s * 0.36),
      tassel,
    );
    canvas.drawLine(
      Offset(s * 0.76, s * 0.36),
      Offset(s * 0.76, s * 0.50),
      tassel,
    );
    canvas.drawCircle(
      Offset(s * 0.76, s * 0.52),
      s * 0.035,
      Paint()..color = AppColors.accent,
    );

    // Small sparkle (top-left) for a friendly touch
    _sparkle(canvas, Offset(s * 0.22, s * 0.17), s * 0.045, white);
  }

  void _sparkle(Canvas canvas, Offset c, double r, Paint p) {
    final path = Path();
    for (var i = 0; i < 8; i++) {
      final angle = i * math.pi / 4;
      final rad = i.isEven ? r : r * 0.35;
      final pt = Offset(
        c.dx + rad * math.cos(angle),
        c.dy + rad * math.sin(angle),
      );
      i == 0 ? path.moveTo(pt.dx, pt.dy) : path.lineTo(pt.dx, pt.dy);
    }
    canvas.drawPath(path..close(), p);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
