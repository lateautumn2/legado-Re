import 'dart:math' as math;

import 'package:core_domain/core_domain.dart';
import 'package:material_ui/material_ui.dart';

/// Ornament only: does not paint a fill, take space or intercept gestures.
class ReaderFramePainter extends CustomPainter {
  const ReaderFramePainter({
    required this.style,
    required this.ink,
    required this.accent,
    this.writingMargin = 18,
  });

  final ReaderStyle style;
  final Color ink;
  final Color accent;
  final double writingMargin;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width < 32 || size.height < 26 || style == ReaderStyle.paper)
      return;
    final inset = math.min(8.0, math.max(2.0, writingMargin * .35));
    final bounds = (Offset.zero & size).deflate(inset);
    final side = math.min(20.0, bounds.width / 6);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .9
      ..color = ink.withValues(alpha: .51);
    final detail = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .8
      ..color = accent.withValues(alpha: .72);

    void line(double x1, double y1, double x2, double y2, Paint paint) {
      canvas.drawLine(Offset(x1, y1), Offset(x2, y2), paint);
    }

    switch (style) {
      case ReaderStyle.paper:
        break;
      case ReaderStyle.realistic:
        canvas.drawRRect(
          RRect.fromRectAndRadius(bounds, const Radius.circular(3)),
          stroke,
        );
        for (final inset in [2.0, 4.0]) {
          line(
            bounds.right - inset,
            bounds.top + 4,
            bounds.right - inset,
            bounds.bottom - 4,
            detail..color = ink.withValues(alpha: .29),
          );
        }
        line(
          bounds.left + 3,
          bounds.top + 4,
          bounds.left + 3,
          bounds.bottom - 4,
          detail..color = ink.withValues(alpha: .37),
        );
        line(
          bounds.left + 4,
          bounds.bottom - 2.6,
          bounds.right - 4,
          bounds.bottom - 2.6,
          detail,
        );
      case ReaderStyle.ebook:
        canvas.drawRRect(
          RRect.fromRectAndRadius(bounds, const Radius.circular(9)),
          stroke,
        );
        final x = bounds.center.dx;
        final y = bounds.bottom - 2;
        canvas.drawLine(
          Offset(x - side / 2, y),
          Offset(x + side / 2, y),
          detail
            ..strokeWidth = 1.45
            ..strokeCap = StrokeCap.round,
        );
    }
  }

  @override
  bool shouldRepaint(ReaderFramePainter oldDelegate) =>
      style != oldDelegate.style ||
      ink != oldDelegate.ink ||
      accent != oldDelegate.accent ||
      writingMargin != oldDelegate.writingMargin;
}
