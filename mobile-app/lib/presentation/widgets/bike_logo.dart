import 'dart:math' as math;
import 'package:flutter/material.dart';

const Color _ink = Color(0xFF1E2B1C);
const Color _accent = Color(0xFFB6E35C);

/// The app logo: a lime location pin with a bike wheel inside, drawn in code
/// (same artwork as the app icon). [tile] adds the dark rounded square.
class BikeLogoMark extends StatelessWidget {
  const BikeLogoMark({super.key, this.size = 40, this.tile = true});

  final double size;
  final bool tile;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _LogoPainter(tile)),
    );
  }
}

class _LogoPainter extends CustomPainter {
  _LogoPainter(this.tile);
  final bool tile;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 512, size.height / 512);

    if (tile) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
            const Rect.fromLTWH(0, 0, 512, 512), const Radius.circular(116)),
        Paint()..color = _ink,
      );
      canvas.drawCircle(const Offset(256, 230), 170,
          Paint()..color = _accent.withValues(alpha: 0.08));
    }

    final pin = Path()
      ..moveTo(256, 440)
      ..cubicTo(256, 440, 132, 336, 132, 228)
      ..arcTo(Rect.fromCircle(center: const Offset(256, 228), radius: 124),
          math.pi, math.pi, false)
      ..cubicTo(380, 336, 256, 440, 256, 440)
      ..close();
    canvas.drawPath(pin, Paint()..color = _accent);

    canvas.drawCircle(const Offset(256, 228), 78, Paint()..color = _ink);
    canvas.drawCircle(
      const Offset(256, 228),
      58,
      Paint()
        ..color = _accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 9,
    );
    final spoke = Paint()
      ..color = _accent
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(206, 228), const Offset(306, 228), spoke);
    canvas.drawLine(const Offset(231, 184.7), const Offset(281, 271.3), spoke);
    canvas.drawLine(const Offset(281, 184.7), const Offset(231, 271.3), spoke);
    canvas.drawCircle(const Offset(256, 228), 11, Paint()..color = _accent);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _LogoPainter old) => old.tile != tile;
}

/// Small logo + "BikeTrack" written like the wordmark.
class BikeBrand extends StatelessWidget {
  const BikeBrand({super.key, this.size = 30});
  final double size;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        BikeLogoMark(size: size),
        const SizedBox(width: 10),
        const Text.rich(
          TextSpan(
            style: TextStyle(
              color: _ink,
              fontSize: 18,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.3,
            ),
            children: [
              TextSpan(text: 'Bike'),
              TextSpan(text: 'Track', style: TextStyle(color: Color(0xFF7FB82E))),
            ],
          ),
        ),flutter clean

      ],
    );
  }
}