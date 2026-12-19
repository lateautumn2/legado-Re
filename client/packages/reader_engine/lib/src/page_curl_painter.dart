import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';

enum SimulationCurlCorner { top, bottom }

class SimulationCurlGeometry {
  const SimulationCurlGeometry({
    required this.topX,
    required this.botX,
    required this.flapWidth,
    required this.shadowWidth,
    required this.size,
    this.corner,
    this.direction = 1,
  });

  final double topX;
  final double botX;
  final double flapWidth;
  final double shadowWidth;
  final Size size;
  final SimulationCurlCorner? corner;
  final int direction;

  static SimulationCurlGeometry compute({
    required Size size,
    required double progress,
    required int direction,
    double touchYRatio = 0.72,
    SimulationCurlCorner? corner,
  }) {
    final w = size.width;
    final p = progress.clamp(0.0, 1.0);
    final sinP = math.sin(p * math.pi);
    final foldX = direction >= 0 ? w * (1.0 - p) : w * p;
    final touch = touchYRatio.clamp(0.0, 1.0);
    // Tilt in page-width units, keeping the crease near the finger's height.
    final slope = (touch - 0.5) * w * 0.62 * sinP;
    final double topX;
    final double botX;
    if (corner != null) {
      // Start with a small triangle whose vertical lift grows with both
      // inward travel and the finger lifting away from the horizontal edge.
      // Later, unroll it into a full-height crease so the turn can finish.
      final contact = w * (1.0 - p);
      final lift = size.height *
          (corner == SimulationCurlCorner.top ? touch : 1.0 - touch);
      final travel = w * p;
      final depth = travel * 1.55 + math.min(lift, travel * 2) * 0.85;
      final finish = ((p - 0.35) / 0.65).clamp(0.0, 1.0);
      final taper = 1 - finish * finish * (3 - 2 * finish);
      final reach = depth == 0 ? 0.0 : travel * size.height / depth * taper;
      final far = contact + reach;
      double x(double canonical) => direction >= 0 ? canonical : w - canonical;
      topX = x(corner == SimulationCurlCorner.top ? contact : far);
      botX = x(corner == SimulationCurlCorner.bottom ? contact : far);
    } else {
      topX = (foldX - slope * touch).clamp(0.0, w);
      botX = (foldX + slope * (1.0 - touch)).clamp(0.0, w);
    }
    final flapWidth = w * (corner == null ? 0.26 : 0.46) * sinP;
    final shadowWidth = (36.0 * (0.35 + 0.65 * sinP)).clamp(12.0, 44.0);
    return SimulationCurlGeometry(
      topX: topX,
      botX: botX,
      flapWidth: flapWidth,
      shadowWidth: shadowWidth,
      size: size,
      corner: corner,
      direction: direction,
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

  Path buildClippedFrontPath() => Path.combine(
    PathOperation.intersect,
    Path()..addRect(Offset.zero & size),
    buildFrontClipPath(),
  );

  // The visible crease segment ends at the side of the paper when the
  // user is still lifting a corner.
  (Offset, Offset) get visibleCrease {
    final a = Offset(topX, 0);
    final b = Offset(botX, size.height);
    final dx = botX - topX;
    if (dx.abs() < 0.001) return (a, b);
    final leftT = -topX / dx;
    final rightT = (size.width - topX) / dx;
    final start = math.min(leftT, rightT).clamp(0.0, 1.0);
    final end = math.max(leftT, rightT).clamp(0.0, 1.0);
    return (Offset.lerp(a, b, start)!, Offset.lerp(a, b, end)!);
  }

  /// Shape of the actual paper corner folded back around the crease.
  /// Mirroring the same construction keeps previous/next turns symmetric.
  (Path, double) cornerFlap() {
    final (a, b) = visibleCrease;
    final length = (b - a).distance;
    if (length <= 0.001 || flapWidth <= 0.001) return (Path(), 0);
    final outward = Offset((b - a).dy, -(b - a).dx) /
        length * (direction >= 0 ? 1.0 : -1.0);
    final edgeX = direction >= 0 ? size.width : 0.0;
    double distance(Offset point) {
      final relative = point - a;
      return relative.dx * outward.dx + relative.dy * outward.dy;
    }
    Offset fold(Offset point, double d) =>
        point - outward * (d + math.min(d, flapWidth));

    final top = Offset(edgeX, 0);
    final bottom = Offset(edgeX, size.height);
    final topDistance = math.max(0.0, distance(top));
    final bottomDistance = math.max(0.0, distance(bottom));
    final edge = <Offset>[
      b,
      if (bottomDistance > 0.001) fold(bottom, bottomDistance),
      if (topDistance > 0.001) fold(top, topDistance),
      a,
    ];
    final path = Path()
      ..moveTo(a.dx, a.dy)
      ..lineTo(b.dx, b.dy);
    // Round the free corners, keeping the visible paper edge joined to
    // the crease at the actual page boundaries.
    for (var i = 1; i < edge.length - 1; i++) {
      final tip = edge[i];
      final before = Offset.lerp(tip, edge[i - 1], 0.19)!;
      final after = Offset.lerp(tip, edge[i + 1], 0.19)!;
      path
        ..lineTo(before.dx, before.dy)
        ..quadraticBezierTo(tip.dx, tip.dy, after.dx, after.dy);
    }
    path
      ..lineTo(a.dx, a.dy)
      ..close();
    return (path, math.min(flapWidth, math.max(topDistance, bottomDistance)));
  }

  Path buildBackFlapPath() {
    final h = size.height;
    final sign = direction >= 0 ? -1.0 : 1.0;
    final topBackX = topX + sign * flapWidth;
    final botBackX = botX + sign * flapWidth;
    final midBackX = (topBackX + botBackX) * 0.5 + sign * flapWidth * 0.08;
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
    this.corner,
  });

  final double progress;
  final int direction;
  final double touchYRatio;
  final SimulationCurlCorner? corner;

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
      corner: corner,
    );
    return corner == null
        ? geom.buildFrontClipPath()
        : geom.buildClippedFrontPath();
  }

  @override
  bool shouldReclip(covariant SimulationCurlClipper oldClipper) {
    return oldClipper.progress != progress ||
        oldClipper.direction != direction ||
        oldClipper.touchYRatio != touchYRatio ||
        oldClipper.corner != corner;
  }
}

class SimulationCurlPainter extends CustomPainter {
  const SimulationCurlPainter({
    required this.progress,
    required this.direction,
    required this.touchYRatio,
    this.corner,
    required this.curlTokens,
    required this.hairlineBorder,
  });

  final double progress;
  final int direction;
  final double touchYRatio;
  final SimulationCurlCorner? corner;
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
      corner: corner,
    );
    if (corner != null) {
      _paintCorner(canvas, geom, math.sin(p * math.pi));
      return;
    }
    final h = size.height;
    final shadowStrength = math.sin(p * math.pi);
    final castColor = curlTokens.shadowCast.withValues(
      alpha: curlTokens.shadowCast.a * shadowStrength,
    );
    final innerColor = curlTokens.shadowInner.withValues(
      alpha: curlTokens.shadowInner.a * shadowStrength,
    );

    final forward = direction >= 0;
    final castSign = forward ? 1.0 : -1.0;
    final flapSign = forward ? -1.0 : 1.0;

    // 1. Cast shadow onto the underlying target page (Layer 1) away from flap.
    final castPath = Path()
      ..moveTo(geom.topX, 0)
      ..lineTo((geom.topX + castSign * geom.shadowWidth).clamp(0.0, size.width), 0)
      ..lineTo((geom.botX + castSign * geom.shadowWidth).clamp(0.0, size.width), h)
      ..lineTo(geom.botX, h)
      ..close();
    final castLeft = forward
        ? math.min(geom.topX, geom.botX)
        : math.max(0.0, math.min(geom.topX, geom.botX) - geom.shadowWidth);
    final castRight = forward
        ? math.min(size.width, math.max(geom.topX, geom.botX) + geom.shadowWidth)
        : math.max(geom.topX, geom.botX);
    final castRect = Rect.fromLTRB(castLeft, 0, castRight, h);
    if (castRect.width > 0.5) {
      final castPaint = Paint()
        ..shader = LinearGradient(
          colors: forward
              ? <Color>[castColor, castColor.withValues(alpha: 0.0)]
              : <Color>[castColor.withValues(alpha: 0.0), castColor],
        ).createShader(castRect);
      canvas.drawPath(castPath, castPaint);
    }

    // 2. Inner soft shadow falling from curled flap edge onto Layer 2.
    if (geom.flapWidth > 2.0) {
      final innerWidth = math.min(16.0, geom.flapWidth * 0.45);
      final topFlapEdge = geom.topX + flapSign * geom.flapWidth;
      final botFlapEdge = geom.botX + flapSign * geom.flapWidth;
      final innerLeft = forward
          ? math.min(topFlapEdge, botFlapEdge) - innerWidth
          : math.min(topFlapEdge, botFlapEdge);
      final innerRight = forward
          ? math.max(topFlapEdge, botFlapEdge)
          : math.max(topFlapEdge, botFlapEdge) + innerWidth;
      final innerPath = Path()
        ..moveTo(topFlapEdge + flapSign * innerWidth, 0)
        ..lineTo(topFlapEdge, 0)
        ..lineTo(botFlapEdge, h)
        ..lineTo(botFlapEdge + flapSign * innerWidth, h)
        ..close();
      final innerRect = Rect.fromLTRB(innerLeft, 0, innerRight, h);
      if (innerRect.width > 0.5) {
        final innerPaint = Paint()
          ..shader = LinearGradient(
            colors: forward
                ? <Color>[innerColor.withValues(alpha: 0.0), innerColor]
                : <Color>[innerColor, innerColor.withValues(alpha: 0.0)],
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

  void _paintCorner(
    Canvas canvas,
    SimulationCurlGeometry geometry,
    double strength,
  ) {
    final (a, b) = geometry.visibleCrease;
    final length = (b - a).distance;
    if (length <= 0.5) return;
    final baseNormal = Offset((b - a).dy, -(b - a).dx) / length;
    final normal = direction >= 0 ? baseNormal : -baseNormal;
    final shadow = normal * math.min(geometry.shadowWidth, length * 0.35);
    final outerA = a + shadow;
    final outerB = b + shadow;
    final shadowPath = Path()
      ..moveTo(a.dx, a.dy)
      ..lineTo(b.dx, b.dy)
      ..lineTo(outerB.dx, outerB.dy)
      ..lineTo(outerA.dx, outerA.dy)
      ..close();
    final cast = curlTokens.shadowCast.withValues(
      alpha: curlTokens.shadowCast.a * strength,
    );
    final (flap, width) = geometry.cornerFlap();
    final paperNormal = -normal;
    final flapBounds = flap.getBounds();
    canvas.save();
    canvas.clipRect(Offset.zero & geometry.size);
    canvas.drawPath(
      shadowPath,
      Paint()..shader = ui.Gradient.linear(a, outerA, [cast, cast.withValues(alpha: 0)]),
    );
    if (width > 0.5 && flapBounds.width > 0.01 && flapBounds.height > 0.01) {
      final inner = curlTokens.shadowInner.withValues(
        alpha: curlTokens.shadowInner.a * strength,
      );
      // A soft contact shadow wraps around the rounded overhanging tip.
      canvas.drawPath(
        flap.shift(paperNormal * math.min(5.0, width * 0.12)),
        Paint()
          ..color = inner
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      );
      final highlight = Color.alphaBlend(
        curlTokens.creaseHighlight,
        curlTokens.backBase,
      );
      final outer = a + paperNormal * width;
      canvas.drawPath(
        flap,
        Paint()..shader = ui.Gradient.linear(
          a, outer,
          [curlTokens.backFold, highlight, curlTokens.backBase, curlTokens.backFold],
          [0.0, 0.22, 0.60, 1.0],
        ),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant SimulationCurlPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.direction != direction ||
        oldDelegate.touchYRatio != touchYRatio ||
        oldDelegate.corner != corner ||
        oldDelegate.curlTokens != curlTokens ||
        oldDelegate.hairlineBorder != hairlineBorder;
  }
}
