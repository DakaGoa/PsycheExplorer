import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// Brand mark: a benzene ring (alternating double bonds) whose centre is a
/// glowing nitrogen "pupil" — the molecular head reduced to one eye.
class LogoMark extends StatelessWidget {
  const LogoMark({super.key, this.size = 28});
  final double size;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: const LogoPainter());
}

class LogoPainter extends CustomPainter {
  const LogoPainter({this.background = false});

  /// Draws a filled rounded-square tile behind the mark (used for app icons).
  final bool background;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final c = size.center(Offset.zero);

    if (background) {
      final rect = Offset.zero & size;
      canvas.drawRect(
        rect,
        Paint()
          ..shader = const RadialGradient(
            center: Alignment(0, -0.2),
            radius: 0.9,
            colors: [Color(0xFF16202A), Tokens.bg],
          ).createShader(rect),
      );
    }

    final r = s * (background ? 0.30 : 0.40);
    final pts = [
      for (var k = 0; k < 6; k++)
        c + Offset(math.cos(math.pi / 6 + k * math.pi / 3), math.sin(math.pi / 6 + k * math.pi / 3)) * r,
    ];

    final bond = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = s * 0.055
      ..shader = const LinearGradient(colors: [Tokens.accent, Tokens.violet])
          .createShader(Rect.fromCircle(center: c, radius: r));
    for (var k = 0; k < 6; k++) {
      canvas.drawLine(pts[k], pts[(k + 1) % 6], bond);
    }
    // inner double bonds
    final inner = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = s * 0.035
      ..color = Tokens.accent.withValues(alpha: 0.55);
    for (final k in [0, 2, 4]) {
      final a = Offset.lerp(pts[k], c, 0.24)!;
      final b = Offset.lerp(pts[(k + 1) % 6], c, 0.24)!;
      canvas.drawLine(Offset.lerp(a, b, 0.18)!, Offset.lerp(a, b, 0.82)!, inner);
    }
    // atoms
    for (final p in pts) {
      canvas.drawCircle(p, s * 0.055, Paint()..color = Tokens.text);
    }
    // nitrogen pupil
    canvas.drawCircle(
      c,
      s * 0.16,
      Paint()
        ..color = Tokens.violet.withValues(alpha: 0.55)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, s * 0.08),
    );
    canvas.drawCircle(c, s * 0.075, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant LogoPainter old) => old.background != background;
}
