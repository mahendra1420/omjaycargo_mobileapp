// lib/widgets/face_guide_painter.dart
//
// Paints an oval face guide overlay on the camera preview.

import 'package:flutter/material.dart';

class FaceGuidePainter extends CustomPainter {
  final Color strokeColor;
  final double strokeWidth;

  const FaceGuidePainter({
    this.strokeColor = Colors.white,
    this.strokeWidth = 3.0,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = strokeColor
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke;

    // Dim the area outside the oval.
    final dimPaint = Paint()..color = Colors.black.withValues(alpha: 0.45);

    final center = Offset(size.width / 2, size.height * 0.42);
    final rx = size.width * 0.38;
    final ry = size.height * 0.30;
    final ovalRect = Rect.fromCenter(center: center, width: rx * 2, height: ry * 2);

    // Fill entire canvas with dim color then punch out the oval.
    final fullPath = Path()..addRect(Rect.fromLTWH(0, 0, size.width, size.height));
    final ovalPath = Path()..addOval(ovalRect);
    final dimPath = Path.combine(PathOperation.difference, fullPath, ovalPath);
    canvas.drawPath(dimPath, dimPaint);

    // Draw the oval guide.
    canvas.drawOval(ovalRect, paint);
  }

  @override
  bool shouldRepaint(FaceGuidePainter oldDelegate) =>
      oldDelegate.strokeColor != strokeColor ||
      oldDelegate.strokeWidth != strokeWidth;
}
