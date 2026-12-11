import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// A book-shaped mark with R and e as transparent cutouts.
class ReadingReLogo extends StatelessWidget {
  const ReadingReLogo({super.key, this.size = 148});

  static const aspectRatio = 264 / 154;

  /// Width in logical pixels; the book outline keeps its original proportions.
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: '阅读 Re 标志',
    child: SizedBox(
      width: size,
      height: size / aspectRatio,
      child: CustomPaint(
        painter: ReadingReLogoPainter(
          dark: Theme.of(context).brightness == Brightness.dark,
        ),
      ),
    ),
  );
}

/// These paths mirror assets/reading_re_logo.svg.
class ReadingReLogoPainter extends CustomPainter {
  const ReadingReLogoPainter({this.dark = false});

  final bool dark;

  static final _leftPage = Path()
    ..moveTo(14, 109)
    ..lineTo(36, 27)
    ..cubicTo(39, 18, 62, 15, 82, 19)
    ..cubicTo(105, 23, 123, 32, 127, 47)
    ..lineTo(106, 47)
    ..cubicTo(112, 48, 114, 52, 114, 59)
    ..lineTo(114, 131)
    ..cubicTo(103, 121, 91, 114, 78, 110)
    ..cubicTo(55, 103, 36, 105, 20, 112)
    ..cubicTo(16, 114, 13, 112, 14, 109)
    ..close();

  static final _rightPage = Path()
    ..moveTo(128, 47)
    ..cubicTo(143, 22, 181, 13, 207, 19)
    ..cubicTo(218, 21, 224, 24, 226, 30)
    ..lineTo(248, 109)
    ..cubicTo(249, 113, 246, 114, 242, 113)
    ..cubicTo(220, 106, 198, 104, 179, 109)
    ..cubicTo(163, 113, 149, 113, 140, 104)
    ..cubicTo(135, 100, 131, 95, 128, 91)
    ..cubicTo(145, 86, 157, 78, 157, 68)
    ..cubicTo(157, 57, 146, 48, 128, 47)
    ..close();

  static final _rStem = Path()
    ..moveTo(122, 58)
    ..cubicTo(122, 57, 124, 56, 126, 56)
    ..cubicTo(138, 56, 145, 62, 145, 71)
    ..cubicTo(145, 79, 138, 86, 127, 89)
    ..cubicTo(132, 103, 140, 116, 151, 124)
    ..cubicTo(139, 128, 129, 135, 122, 142)
    ..close();

  static final _leftFold = Path()
    ..moveTo(23, 124)
    ..cubicTo(44, 112, 65, 111, 83, 118)
    ..cubicTo(97, 123, 108, 130, 114, 136)
    ..cubicTo(94, 128, 74, 127, 57, 129)
    ..cubicTo(43, 130, 33, 136, 27, 135)
    ..cubicTo(22, 134, 20, 129, 23, 124)
    ..close();

  static final _rightFold = Path()
    ..moveTo(139, 136)
    ..cubicTo(156, 125, 175, 118, 194, 115)
    ..cubicTo(214, 112, 232, 115, 238, 122)
    ..cubicTo(242, 126, 238, 133, 233, 134)
    ..cubicTo(228, 135, 218, 130, 207, 128)
    ..cubicTo(185, 124, 162, 127, 139, 136)
    ..close();

  static final _bookmark = Path()
    ..moveTo(186, 19)
    ..cubicTo(194, 18, 202, 18, 207, 19)
    ..lineTo(207, 48)
    ..lineTo(196.5, 41)
    ..lineTo(186, 48)
    ..close();

  // An e with a closed counter and a lower arc shared with the leg of R.
  static final _smallE = Path()
    ..fillType = PathFillType.evenOdd
    ..moveTo(173.8, 101.8)
    ..cubicTo(173.6, 103.4, 173.2, 104, 171.9, 104)
    ..lineTo(158.5, 104)
    ..cubicTo(158.8, 109.2, 163.9, 112, 169.7, 111.1)
    ..cubicTo(173, 110.5, 175.9, 109.5, 178.2, 108.7)
    ..cubicTo(175.4, 112.7, 170.2, 115.6, 164.5, 115.6)
    ..cubicTo(155.9, 115.6, 150.8, 110.3, 151.5, 103)
    ..cubicTo(152.2, 96.2, 157.6, 92.8, 164.3, 92.8)
    ..cubicTo(170.1, 92.8, 174.2, 96.7, 173.8, 101.8)
    ..close()
    ..moveTo(158.5, 101)
    ..lineTo(168.2, 101)
    ..cubicTo(168.7, 98, 166.9, 95, 163.9, 95)
    ..cubicTo(160.7, 95, 159, 97.7, 158.5, 101)
    ..close();

  static final _rightPageWithCutout = Path.combine(
    PathOperation.difference,
    _rightPage,
    _smallE,
  );

  @override
  void paint(Canvas canvas, Size size) {
    final scale = math.min(size.width / 264, size.height / 154);
    canvas
      ..save()
      ..translate(
        (size.width - 264 * scale) / 2,
        (size.height - 154 * scale) / 2,
      )
      ..scale(scale);

    final paper = Paint()
      ..color = dark ? const Color(0xFF9AC6BB) : const Color(0xFF315F61);
    for (final path in [
      _leftPage,
      _rightPageWithCutout,
      _rStem,
      _leftFold,
      _rightFold,
    ]) {
      canvas.drawPath(path, paper);
    }
    canvas
      ..drawPath(
        _bookmark,
        Paint()
          ..color = dark ? const Color(0xFFE1A775) : const Color(0xFFC68B55),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(covariant ReadingReLogoPainter oldDelegate) =>
      dark != oldDelegate.dark;
}
