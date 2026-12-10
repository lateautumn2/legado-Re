import 'dart:math' as math;

import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';

class SimulationCurlGeometry {
  const SimulationCurlGeometry({
    required this.topX,
    required this.botX,
    required this.flapWidth,
    required this.shadowWidth,
    required this.size,
  });

  final double topX;
  final double botX;
  final double flapWidth;
  final double shadowWidth;
  final Size size;

  static SimulationCurlGeometry compute({
    required Size size,
    required double progress,
    required int direction,
    double touchYRatio = 0.72,
  }) {
    final w = size.width;
    final p = progress.clamp(0.0, 1.0);
    final sinP = math.sin(p * math.pi);
    final foldX = direction >= 0 ? w * (1.0 - p) : w * p;
    final touch = touchYRatio.clamp(0.0, 1.0);
    // Tilt in page-width units, keeping the crease near the finger's height.
    final slope = (touch - 0.5) * w * 0.62 * sinP;
    final topX = (foldX - slope * touch).clamp(0.0, w);
    final botX = (foldX + slope * (1.0 - touch)).clamp(0.0, w);
    final flapWidth = (w * 0.26 * sinP).clamp(0.0, w * 0.32);
    final shadowWidth = (36.0 * (0.35 + 0.65 * sinP)).clamp(12.0, 44.0);
    return SimulationCurlGeometry(
      topX: topX,
      botX: botX,
      flapWidth: flapWidth,
      shadowWidth: shadowWidth,
      size: size,
    );
  }

  Path buildFrontClipPath() {
    final h = size.height;
    return Path()
      ..moveTo(0, 0)
      ..lineTo(topX, 0)
      ..lineTo(botX, h)
      ..lineTo(0, h)
      ..close();
  }

  Path buildBackFlapPath() {
    final h = size.height;
    final topBackX = topX - flapWidth;
    final botBackX = botX - flapWidth;
    final midBackX = (topBackX + botBackX) * 0.5 - flapWidth * 0.08;
    return Path()
      ..moveTo(topBackX, 0)
      ..lineTo(topX, 0)
      ..lineTo(botX, h)
      ..lineTo(botBackX, h)
      ..quadraticBezierTo(midBackX, h * 0.5, topBackX, 0)
      ..close();
  }
}

class SimulationCurlClipper extends CustomClipper<Path> {
  const SimulationCurlClipper({
    required this.progress,
    required this.direction,
    required this.touchYRatio,
  });

  final double progress;
  final int direction;
  final double touchYRatio;

  @override
  Path getClip(Size size) {
    if (progress <= 0.0 || progress >= 1.0) {
      // Forward clips the outgoing sheet; backward reveals the incoming one.
      final showTop = direction >= 0 ? progress <= 0.0 : progress >= 1.0;
      return showTop ? (Path()..addRect(Offset.zero & size)) : Path();
    }
    final geom = SimulationCurlGeometry.compute(
      size: size,
      progress: progress,
      direction: direction,
      touchYRatio: touchYRatio,
    );
    return geom.buildFrontClipPath();
  }

  @override
  bool shouldReclip(covariant SimulationCurlClipper oldClipper) {
    return oldClipper.progress != progress ||
        oldClipper.direction != direction ||
        oldClipper.touchYRatio != touchYRatio;
  }
}

class SimulationCurlPainter extends CustomPainter {
  const SimulationCurlPainter({
    required this.progress,
    required this.direction,
    required this.touchYRatio,
    required this.curlTokens,
    required this.hairlineBorder,
  });

  final double progress;
  final int direction;
  final double touchYRatio;
  final ReaderPageCurlTokens curlTokens;
  final Color hairlineBorder;

  @override
  void paint(Canvas canvas, Size size) {
    final p = progress.clamp(0.0, 1.0);
    if (p <= 0.002 || p >= 0.998 || size.width <= 0 || size.height <= 0) {
      return;
    }
    final geom = SimulationCurlGeometry.compute(
      size: size,
      progress: p,
      direction: direction,
      touchYRatio: touchYRatio,
    );
    final h = size.height;
    final shadowStrength = math.sin(p * math.pi);
    final castColor = curlTokens.shadowCast.withValues(
      alpha: curlTokens.shadowCast.a * shadowStrength,
    );
    final innerColor = curlTokens.shadowInner.withValues(
      alpha: curlTokens.shadowInner.a * shadowStrength,
    );

    // 1. Cast shadow onto the underlying target page (Layer 1) to the right of crease.
    final castPath = Path()
      ..moveTo(geom.topX, 0)
      ..lineTo((geom.topX + geom.shadowWidth).clamp(0.0, size.width), 0)
      ..lineTo((geom.botX + geom.shadowWidth).clamp(0.0, size.width), h)
      ..lineTo(geom.botX, h)
      ..close();
    final castRect = Rect.fromLTRB(
      math.min(geom.topX, geom.botX),
      0,
      math.min(size.width, math.max(geom.topX, geom.botX) + geom.shadowWidth),
      h,
    );
    if (castRect.width > 0.5) {
      final castPaint = Paint()
        ..shader = LinearGradient(
          colors: <Color>[
            castColor,
            castColor.withValues(alpha: 0.0),
          ],
        ).createShader(castRect);
      canvas.drawPath(castPath, castPaint);
    }

    // 2. Inner soft shadow falling from curled flap edge onto Layer 2.
    if (geom.flapWidth > 2.0) {
      final innerWidth = math.min(16.0, geom.flapWidth * 0.45);
      final innerLeft = math.min(geom.topX, geom.botX) - geom.flapWidth - innerWidth;
      final innerRight = math.max(geom.topX, geom.botX) - geom.flapWidth;
      final innerPath = Path()
        ..moveTo(geom.topX - geom.flapWidth - innerWidth, 0)
        ..lineTo(geom.topX - geom.flapWidth, 0)
        ..lineTo(geom.botX - geom.flapWidth, h)
        ..lineTo(geom.botX - geom.flapWidth - innerWidth, h)
        ..close();
      final innerRect = Rect.fromLTRB(innerLeft, 0, innerRight, h);
      if (innerRect.width > 0.5) {
        final innerPaint = Paint()
          ..shader = LinearGradient(
            colors: <Color>[
              innerColor.withValues(alpha: 0.0),
              innerColor,
            ],
          ).createShader(innerRect);
        canvas.drawPath(innerPath, innerPaint);
      }

      // 3. 100% opaque curled back flap gradient.
      final flapPath = geom.buildBackFlapPath();
      final flapBounds = flapPath.getBounds();
      final opaqueCrease = Color.alphaBlend(
        curlTokens.creaseHighlight,
        curlTokens.backBase,
      );
      final flapPaint = Paint()
        ..shader = LinearGradient(
          stops: const <double>[0.0, 0.24, 0.52, 0.78, 1.0],
          colors: <Color>[
            curlTokens.backFold,
            curlTokens.backBase,
            opaqueCrease,
            curlTokens.backBase,
            curlTokens.backFold,
          ],
        ).createShader(flapBounds);
      canvas.drawPath(flapPath, flapPaint);

      final edgePaint = Paint()
        ..color = hairlineBorder.withValues(alpha: 0.7)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.75;
      canvas.drawPath(flapPath, edgePaint);
    }
  }

  @override
  bool shouldRepaint(covariant SimulationCurlPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.direction != direction ||
        oldDelegate.touchYRatio != touchYRatio ||
        oldDelegate.curlTokens != curlTokens ||
        oldDelegate.hairlineBorder != hairlineBorder;
  }
}
