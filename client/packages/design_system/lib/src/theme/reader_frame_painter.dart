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
    final page = Offset.zero & size;
    // Keep decoration in the margins, including narrow preview tiles.
    final margin = math.min(14.0, math.max(2.0, writingMargin - 2));
    final edge = math.min(margin, size.shortestSide * .14);
    final paint = Paint()..style = PaintingStyle.stroke;
    void rule(Path path, Color color, double width) {
      canvas.drawPath(
        path,
        paint
          ..color = color
          ..strokeWidth = width,
      );
    }

    switch (style) {
      case ReaderStyle.paper:
        return;
      case ReaderStyle.realistic:
        // A shaded gutter and a thin band of reflected light along the fold.
        final gutter = Rect.fromLTWH(0, 0, edge, size.height);
        canvas.drawRect(
          gutter,
          Paint()
            ..shader = LinearGradient(
              colors: [
                ink.withValues(alpha: .04),
                ink.withValues(alpha: .30),
                ink.withValues(alpha: .11),
                Colors.white.withValues(alpha: .13),
                Colors.white.withValues(alpha: 0),
              ],
              stops: const [0, .17, .41, .67, 1],
            ).createShader(gutter),
        );
        final foreEdge = Rect.fromLTWH(
          page.right - edge * .65,
          0,
          edge * .65,
          size.height,
        );
        canvas.drawRect(
          foreEdge,
          Paint()
            ..shader = LinearGradient(
              colors: [ink.withValues(alpha: 0), ink.withValues(alpha: .18)],
            ).createShader(foreEdge),
        );
        for (var i = 0; i < 3; i++) {
          final x = page.right - edge * (.1 + .17 * i);
          rule(
            Path()
              ..moveTo(x, 0)
              ..lineTo(x, page.bottom),
            ink.withValues(alpha: .26 - i * .05),
            .65,
          );
        }
      case ReaderStyle.ebook:
        final bezel = page.deflate(edge * .32);
        final radius = Radius.circular(math.min(12, size.shortestSide * .12));
        canvas.drawRRect(
          RRect.fromRectAndRadius(bezel, radius),
          paint
            ..color = ink.withValues(alpha: .35)
            ..strokeWidth = 1,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(bezel.deflate(1.4), radius),
          paint
            ..color = ink.withValues(alpha: .10)
            ..strokeWidth = 1.6,
        );
        final y = page.bottom - edge * .66;
        final half = math.min(14.0, size.width * .09);
        canvas.drawLine(
          Offset(page.center.dx - half, y),
          Offset(page.center.dx + half, y),
          paint
            ..color = ink.withValues(alpha: .52)
            ..strokeWidth = 2
            ..strokeCap = StrokeCap.round,
        );
      case ReaderStyle.classical:
        // Double rules and mirrored fret motifs inspired by thread-bound books.
        final outer = page.deflate(edge * .25);
        final gap = edge * .22;
        canvas.drawRect(
          outer,
          paint
            ..color = accent.withValues(alpha: .56)
            ..strokeWidth = 1.2,
        );
        canvas.drawRect(
          outer.deflate(gap),
          paint
            ..color = ink.withValues(alpha: .36)
            ..strokeWidth = .65,
        );
        for (final right in [false, true]) {
          for (final bottom in [false, true]) {
            canvas.save();
            canvas.translate(
              right ? outer.right : outer.left,
              bottom ? outer.bottom : outer.top,
            );
            canvas.scale(right ? -1 : 1, bottom ? -1 : 1);
            final fret = Path()
              ..moveTo(0, 3 * gap)
              ..lineTo(3 * gap, 3 * gap)
              ..lineTo(3 * gap, 0)
              ..moveTo(gap, 2 * gap)
              ..lineTo(2 * gap, 2 * gap)
              ..lineTo(2 * gap, gap);
            rule(fret, accent.withValues(alpha: .8), .95);
            canvas.restore();
          }
        }
    }
  }

  @override
  bool shouldRepaint(ReaderFramePainter oldDelegate) =>
      style != oldDelegate.style ||
      ink != oldDelegate.ink ||
      accent != oldDelegate.accent ||
      writingMargin != oldDelegate.writingMargin;
}
