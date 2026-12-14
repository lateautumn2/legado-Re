import 'package:material_ui/material_ui.dart';

/// Locally typeset clothbound cover; no disk reads or network dependencies.
class ClothBookCover extends StatelessWidget {
  const ClothBookCover({
    super.key,
    required this.title,
    required this.author,
    required this.borderRadius,
    required this.showTitle,
    this.mediaLabel,
  });

  final String title;
  final String author;
  final BorderRadius borderRadius;
  final bool showTitle;
  final String? mediaLabel;

  static const _colors = [
    (Color(0xFF183F3B), Color(0xFF2C6258), Color(0xFFF1DBA3)),
    (Color(0xFF273551), Color(0xFF3C5079), Color(0xFFF4DEA7)),
    (Color(0xFF57313E), Color(0xFF754751), Color(0xFFF8DFBA)),
    (Color(0xFF463A26), Color(0xFF67522C), Color(0xFFFFE3AA)),
    (Color(0xFF36423A), Color(0xFF4A6052), Color(0xFFECE1B7)),
  ];

  @override
  Widget build(BuildContext context) {
    final hash = title.runes.fold(0, (value, rune) {
      return ((value * 31) + rune) & 0x7fffffff;
    });
    final (cloth, light, foil) = _colors[hash % _colors.length];
    return ClipRRect(
      borderRadius: borderRadius,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final w = constraints.maxWidth;
          final h = constraints.maxHeight;
          final small = w < 69 || h < 92;
          final textVisible = showTitle && w >= 37 && h >= 50;
          final badge = mediaLabel ?? '';
          final showBadge = badge.isNotEmpty && w >= 37 && h >= 56;
          final showAuthor = textVisible && !small && author.trim().isNotEmpty;
          final font = (w * .145).clamp(8.0, (h * .114).clamp(8.0, 25.0));
          return Stack(
            fit: StackFit.expand,
            children: [
              CustomPaint(
                painter: _ClothCoverPainter(
                  cloth,
                  light,
                  foil,
                  textVisible,
                  showBadge,
                ),
              ),
              if (textVisible)
                Positioned(
                  top: h * (small ? .40 : .42),
                  left: w * .20,
                  right: w * .13,
                  child: MediaQuery.withNoTextScaling(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          maxLines: small || showAuthor || showBadge ? 2 : 3,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: foil,
                            fontFamily: 'serif',
                            fontWeight: FontWeight.w700,
                            fontSize: font,
                            height: 1.16,
                          ),
                        ),
                        if (showAuthor) ...[
                          SizedBox(height: h * .035),
                          Text(
                            author,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: foil.withValues(alpha: .83),
                              fontSize: (w * .091).clamp(8.0, 13.0),
                              height: 1.15,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              if (showBadge)
                Positioned(
                  top: h * .826,
                  left: w * .19,
                  right: w * .115,
                  child: MediaQuery.withNoTextScaling(
                    child: Text(
                      badge,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: foil.withValues(alpha: .85),
                        fontSize: (h * .055).clamp(5.0, 10.0),
                        fontWeight: FontWeight.w600,
                        height: 1,
                        letterSpacing: .7,
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _ClothCoverPainter extends CustomPainter {
  const _ClothCoverPainter(
    this.cloth,
    this.light,
    this.foil,
    this.hasTitle,
    this.hasBadge,
  );

  final Color cloth;
  final Color light;
  final Color foil;
  final bool hasTitle;
  final bool hasBadge;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final w = size.width;
    final h = size.height;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [light, cloth],
        ).createShader(rect),
    );
    // The weave is intentionally subdued so it doesn't compete with the title.
    // Batch parallel threads into three paths to avoid hundreds of drawLine calls.
    final evenRows = Path();
    final oddRows = Path();
    for (var y = 2.0; y < h; y += 3.0) {
      if (y % 2 == 0) {
        evenRows.moveTo(0, y);
        evenRows.lineTo(w, y);
      } else {
        oddRows.moveTo(0, y);
        oddRows.lineTo(w, y);
      }
    }
    final cols = Path();
    for (var x = 2.0; x < w; x += 4.0) {
      cols.moveTo(x, 0);
      cols.lineTo(x, h);
    }
    final thread = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .5;
    thread.color = Colors.white.withValues(alpha: .045);
    canvas.drawPath(evenRows, thread);
    thread.color = Colors.white.withValues(alpha: .022);
    canvas.drawPath(oddRows, thread);
    thread.color = Colors.black.withValues(alpha: .10);
    canvas.drawPath(cols, thread);

    final spine = Rect.fromLTWH(0, 0, w * .14, h);
    canvas.drawRect(
      spine,
      Paint()
        ..shader = LinearGradient(
          colors: [
            Colors.black.withValues(alpha: .40),
            Colors.black.withValues(alpha: .12),
            Colors.white.withValues(alpha: .12),
            Colors.black.withValues(alpha: .20),
          ],
          stops: const [0, .58, .76, 1],
        ).createShader(spine),
    );
    final frame = Rect.fromLTRB(w * .184, h * .08, w * .891, h * .91);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = (w * .007).clamp(.55, 1.2)
      ..color = foil.withValues(alpha: .60);
    canvas.drawRect(frame, line);
    final branch = w * .09;
    final corner = w * .025;
    line.color = foil.withValues(alpha: .87);
    for (final (x, y, dx, dy) in [
      (frame.left, frame.top, 1, 1),
      (frame.right, frame.top, -1, 1),
      (frame.left, frame.bottom, 1, -1),
      (frame.right, frame.bottom, -1, -1),
    ]) {
      canvas.drawPath(
        Path()
          ..moveTo(x + dx * corner, y + dy * branch)
          ..lineTo(x + dx * corner, y + dy * corner)
          ..lineTo(x + dx * branch, y + dy * corner),
        line,
      );
    }

    final center = Offset(w * .5375, h * (hasTitle ? .246 : .46));
    final radius = w * (hasTitle ? .118 : .175);
    canvas.drawCircle(center, radius, line);
    canvas.drawCircle(
      center + Offset(radius * .26, -radius * .29),
      radius * .16,
      Paint()..color = foil.withValues(alpha: .92),
    );
    canvas.drawPath(
      Path()
        ..moveTo(center.dx - .78 * radius, center.dy + .23 * radius)
        ..lineTo(center.dx - .32 * radius, center.dy - .32 * radius)
        ..lineTo(center.dx + .18 * radius, center.dy + .23 * radius)
        ..moveTo(center.dx - .05 * radius, center.dy + .01 * radius)
        ..lineTo(center.dx + .27 * radius, center.dy - .15 * radius)
        ..lineTo(center.dx + .76 * radius, center.dy + .23 * radius),
      line,
    );
    if (hasBadge) return;
    final ruleY = h * .846;
    canvas.drawLine(Offset(w * .445, ruleY), Offset(w * .63, ruleY), line);
    canvas.drawCircle(Offset(w * .5375, ruleY), .8, Paint()..color = foil);
  }

  @override
  bool shouldRepaint(_ClothCoverPainter oldDelegate) =>
      oldDelegate.cloth != cloth ||
      oldDelegate.light != light ||
      oldDelegate.foil != foil ||
      oldDelegate.hasTitle != hasTitle ||
      oldDelegate.hasBadge != hasBadge;
}
