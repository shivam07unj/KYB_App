import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';

class ScannerOverlayWidget extends StatefulWidget {
  final double cutoutWidth;
  final double cutoutHeight;
  final bool isScanning;

  const ScannerOverlayWidget({
    super.key,
    this.cutoutWidth = 280,
    this.cutoutHeight = 280,
    this.isScanning = true,
  });

  @override
  State<ScannerOverlayWidget> createState() => _ScannerOverlayWidgetState();
}

class _ScannerOverlayWidgetState extends State<ScannerOverlayWidget>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scanLineAnimation;
  late final Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 2000));

    _scanLineAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOutSine),
    );

    _pulseAnimation = Tween<double>(begin: 0.7, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );

    if (widget.isScanning) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void didUpdateWidget(covariant ScannerOverlayWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isScanning != oldWidget.isScanning) {
      if (widget.isScanning) {
        _controller.repeat(reverse: true);
      } else {
        _controller.stop();
        _controller.value = 0.5; // Freeze line in middle
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return CustomPaint(
          size: Size.infinite,
          painter: _ScannerOverlayPainter(
            cutoutWidth: widget.cutoutWidth,
            cutoutHeight: widget.cutoutHeight,
            scanLinePosition: _scanLineAnimation.value,
            cornerOpacity: _pulseAnimation.value,
            isScanning: widget.isScanning,
          ),
        );
      },
    );
  }
}

class _ScannerOverlayPainter extends CustomPainter {
  final double cutoutWidth;
  final double cutoutHeight;
  final double scanLinePosition;
  final double cornerOpacity;
  final bool isScanning;

  _ScannerOverlayPainter({
    required this.cutoutWidth,
    required this.cutoutHeight,
    required this.scanLinePosition,
    required this.cornerOpacity,
    required this.isScanning,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // 1. Draw darkened background with transparent cutout cut
    final backgroundPaint = Paint()
      ..color = Colors.black.withOpacity(0.5)
      ..style = PaintingStyle.fill;
      
    final backgroundPath = Path()
      ..addRect(Rect.fromLTWH(0, 0, size.width, size.height));

    final cutoutRect = Rect.fromCenter(
      center: Offset(size.width / 2, size.height / 2),
      width: cutoutWidth,
      height: cutoutHeight,
    );
    
    final cutoutPath = Path()
      ..addRRect(RRect.fromRectAndRadius(cutoutRect, const Radius.circular(16)));

    // Use evenOdd to carve the hole
    final finalPath = Path.combine(PathOperation.difference, backgroundPath, cutoutPath);
    canvas.drawPath(finalPath, backgroundPaint);

    // 2. Draw 4 Corner Brackets
    final cornerPaint = Paint()
      ..color = AppColors.primary.withOpacity(isScanning ? cornerOpacity : 1.0)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;

    final length = cutoutWidth * 0.15;
    final r = 16.0; // corner radius matches cutout
    
    void drawCorner(double startX, double startY, double dx1, double dy1, double dx2, double dy2) {
      final path = Path();
      path.moveTo(startX + dx1 * length, startY + dy1 * length);
      path.lineTo(startX + dx1 * r, startY + dy1 * r);
      path.quadraticBezierTo(startX, startY, startX + dx2 * r, startY + dy2 * r);
      path.lineTo(startX + dx2 * length, startY + dy2 * length);
      canvas.drawPath(path, cornerPaint);
    }

    // Top-Left
    drawCorner(cutoutRect.left, cutoutRect.top, 0, 1, 1, 0);
    // Top-Right
    drawCorner(cutoutRect.right, cutoutRect.top, -1, 0, 0, 1);
    // Bottom-Left
    drawCorner(cutoutRect.left, cutoutRect.bottom, 0, -1, 1, 0);
    // Bottom-Right
    drawCorner(cutoutRect.right, cutoutRect.bottom, -1, 0, 0, -1);

    // 3. Draw Scan Line
    if (isScanning) {
      final scanLinePaint = Paint()
        ..color = AppColors.primary.withOpacity(0.8)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2;

      // scanLinePosition is 0.0 to 1.0
      // Map it to y inside the cutout
      final y = cutoutRect.top + (cutoutRect.height * scanLinePosition);
      
      canvas.drawLine(
        Offset(cutoutRect.left + 8, y),
        Offset(cutoutRect.right - 8, y),
        scanLinePaint,
      );
      
      // Add subtle glow under scan line
      final glowPaint = Paint()
        ..color = AppColors.primary.withOpacity(0.3)
        ..style = PaintingStyle.fill;
      canvas.drawRect(
        Rect.fromLTRB(cutoutRect.left + 8, y - 10, cutoutRect.right - 8, y), 
        glowPaint
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ScannerOverlayPainter oldDelegate) {
    return oldDelegate.scanLinePosition != scanLinePosition ||
           oldDelegate.cornerOpacity != cornerOpacity ||
           oldDelegate.isScanning != isScanning;
  }
}
