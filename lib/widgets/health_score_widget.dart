import 'package:flutter/material.dart';
import 'dart:math';
import '../theme/app_theme.dart';

class HealthScoreWidget extends StatelessWidget {
  final double score;
  final double size;

  const HealthScoreWidget({
    super.key,
    required this.score,
    this.size = 120,
  });

  Color get _scoreColor {
    if (score >= 70) return const Color(0xFF4CAF50);
    if (score >= 40) return const Color(0xFFFFA726);
    return const Color(0xFFEF5350);
  }

  Color get _scoreColorLight {
    if (score >= 70) return const Color(0xFF81C784);
    if (score >= 40) return const Color(0xFFFFCC80);
    return const Color(0xFFE57373);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: size,
          height: size,
          child: CustomPaint(
            painter: _GradientScoreRingPainter(
              score: score,
              color: _scoreColor,
              colorLight: _scoreColorLight,
              strokeWidth: size * 0.08,
            ),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${score.round()}',
                    style: TextStyle(
                      fontSize: size * 0.30,
                      fontWeight: FontWeight.w800,
                      color: _scoreColor,
                      letterSpacing: -1,
                    ),
                  ),
                  Text(
                    'out of 100',
                    style: TextStyle(
                      fontSize: size * 0.09,
                      color: AppColors.textHint,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _GradientScoreRingPainter extends CustomPainter {
  final double score;
  final Color color;
  final Color colorLight;
  final double strokeWidth;

  _GradientScoreRingPainter({
    required this.score,
    required this.color,
    required this.colorLight,
    required this.strokeWidth,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width - strokeWidth) / 2;
    const startAngle = -pi / 2;
    final sweepAngle = 2 * pi * (score / 100);

    // Background ring
    final bgPaint = Paint()
      ..color = color.withOpacity(0.08)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(center, radius, bgPaint);

    // Gradient ring
    final rect = Rect.fromCircle(center: center, radius: radius);
    final gradient = SweepGradient(
      startAngle: startAngle,
      endAngle: startAngle + sweepAngle,
      colors: [colorLight, color],
      tileMode: TileMode.clamp,
    );

    final scorePaint = Paint()
      ..shader = gradient.createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(rect, startAngle, sweepAngle, false, scorePaint);

    // Glow dot at the end
    final dotAngle = startAngle + sweepAngle;
    final dotCenter = Offset(
      center.dx + radius * cos(dotAngle),
      center.dy + radius * sin(dotAngle),
    );

    final glowPaint = Paint()
      ..color = color.withOpacity(0.25)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
    canvas.drawCircle(dotCenter, strokeWidth * 0.8, glowPaint);

    final dotPaint = Paint()..color = color;
    canvas.drawCircle(dotCenter, strokeWidth * 0.38, dotPaint);
  }

  @override
  bool shouldRepaint(covariant _GradientScoreRingPainter oldDelegate) {
    return oldDelegate.score != score || oldDelegate.color != color;
  }
}
