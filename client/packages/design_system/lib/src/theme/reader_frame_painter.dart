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
        // Scale the fold with the text inset, leaving breathing room for glyphs.
        final band = math.min(
          math.min(24.0, size.shortestSide * .16),
          writingMargin * .82,
        );
        if (band < 2) return;
        // Each sheet follows one contour from the binding around the fore-edge.
        // The reader reserves 14 logical pixels above and below its contents.
        final depth = math.min(10.0, band * .62);
        final fold = band * .55;
        final width = math.min(1.0, depth * .1);
        Path sheet(int layer) {
          final y = depth * (1 - .22 * layer);
          final x = page.right - band * (.69 - .18 * layer);
          final radius = depth * .32;
          final bottom = page.bottom - y;
          return Path()
            ..moveTo(0, y)
            ..quadraticBezierTo(fold * .6, y, fold, y + depth * .22)
            ..quadraticBezierTo(band, y, band * 2, y)
            ..lineTo(x - radius, y)
            ..quadraticBezierTo(x, y, x, y + radius)
            ..lineTo(x, bottom - radius)
            ..quadraticBezierTo(x, bottom, x - radius, bottom)
            ..lineTo(band * 2, bottom)
            ..quadraticBezierTo(band, bottom, fold, bottom - depth * .22)
            ..quadraticBezierTo(fold * .6, bottom, 0, bottom);
        }

        canvas.save();
        canvas.clipPath(sheet(2)..close());
        final gutter = Rect.fromLTWH(0, 0, band, size.height);
        canvas.drawRect(
          gutter,
          Paint()
            ..shader = LinearGradient(
              colors: [
                ink.withValues(alpha: .10),
                ink.withValues(alpha: .18),
                ink.withValues(alpha: .54),
                ink.withValues(alpha: .19),
                Colors.white.withValues(alpha: .24),
                Colors.white.withValues(alpha: 0),
              ],
              stops: const [0, .32, .55, .64, .78, 1],
            ).createShader(gutter),
        );
        final foreEdge = gutter.shift(Offset(page.right - band, 0));
        canvas.drawRect(
          foreEdge,
          Paint()
            ..shader = LinearGradient(
              colors: [
                ink.withValues(alpha: 0),
                ink.withValues(alpha: .06),
                ink.withValues(alpha: .30),
                ink.withValues(alpha: .09),
                ink.withValues(alpha: .18),
              ],
              stops: const [0, .25, .31, .69, 1],
            ).createShader(foreEdge),
        );
        canvas.restore();
        for (var i = 2; i >= 0; i--) {
          final outline = sheet(i);
          rule(outline, Colors.white.withValues(alpha: .34), width * 2.6);
          rule(outline, ink.withValues(alpha: .54 - i * .12), width);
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
