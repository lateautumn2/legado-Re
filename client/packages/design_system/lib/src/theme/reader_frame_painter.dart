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
    if (size.width < 32 || size.height < 26 || style == ReaderStyle.paper) {
      return;
    }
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
        // Outer classic book border + inner hairline frame.
        canvas.drawRRect(
          RRect.fromRectAndRadius(bounds, const Radius.circular(3)),
          stroke..color = ink.withValues(alpha: .46),
        );
        final inner = bounds.deflate(3);
        canvas.drawRRect(
          RRect.fromRectAndRadius(inner, const Radius.circular(1.5)),
          detail..color = ink.withValues(alpha: .16),
        );
        // Layered page-edge stack on right edge.
        for (var i = 0; i < 3; i++) {
          final dx = 1.8 * (i + 1);
          line(
            bounds.right - dx,
            bounds.top + 5 + i * 1.5,
            bounds.right - dx,
            bounds.bottom - 5 - i * 1.5,
            detail..color = ink.withValues(alpha: .28 - i * .06),
          );
        }
        // Book spine crease along left margin.
        line(
          bounds.left + 3.2,
          bounds.top + 3.5,
          bounds.left + 3.2,
          bounds.bottom - 3.5,
          detail..color = ink.withValues(alpha: .35),
        );
        line(
          bounds.left + 5.2,
          bounds.top + 5.0,
          bounds.left + 5.2,
          bounds.bottom - 5.0,
          detail..color = ink.withValues(alpha: .14),
        );
        // Corner bookplate ticks in muted accent.
        final corner = math.min(9.0, side * .55);
        final accentPaint = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.05
          ..strokeCap = StrokeCap.round
          ..color = accent.withValues(alpha: .65);
        line(bounds.left, bounds.top + corner, bounds.left, bounds.top, accentPaint);
        line(bounds.left, bounds.top, bounds.left + corner, bounds.top, accentPaint);
        line(bounds.right, bounds.bottom - corner, bounds.right, bounds.bottom, accentPaint);
        line(bounds.right, bounds.bottom, bounds.right - corner, bounds.bottom, accentPaint);
      case ReaderStyle.ebook:
        // Crisp E-Ink viewport bezel + inner hairline viewport.
        canvas.drawRRect(
          RRect.fromRectAndRadius(bounds, const Radius.circular(10)),
          stroke..color = ink.withValues(alpha: .48),
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(bounds.deflate(2.5), const Radius.circular(7.5)),
          detail..color = ink.withValues(alpha: .18),
        );
        // Subtle corner framing marks + rounded bottom pill indicator.
        final notch = math.min(10.0, side * .6);
        final inkCorner = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.3
          ..strokeCap = StrokeCap.round
          ..color = accent.withValues(alpha: .7);
        line(bounds.left + 4, bounds.top + 4, bounds.left + 4 + notch, bounds.top + 4, inkCorner);
        line(bounds.left + 4, bounds.top + 4, bounds.left + 4, bounds.top + 4 + notch, inkCorner);
        line(bounds.right - 4, bounds.top + 4, bounds.right - 4 - notch, bounds.top + 4, inkCorner);
        line(bounds.right - 4, bounds.top + 4, bounds.right - 4, bounds.top + 4 + notch, inkCorner);
        final x = bounds.center.dx;
        final y = bounds.bottom - 2.4;
        canvas.drawLine(
          Offset(x - side / 2, y),
          Offset(x + side / 2, y),
          detail
            ..color = accent.withValues(alpha: .78)
            ..strokeWidth = 1.6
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
