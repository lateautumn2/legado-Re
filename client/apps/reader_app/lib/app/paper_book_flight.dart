import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:feature_bookshelf/feature_bookshelf.dart'
    show ShelfCoverPlane;
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

/// Choreography for lifting a book cover from the 3D shelf into the reader
/// (and reversing smoothly on close). Adapted from Wenku8_Flutter's
/// `PaperFlightPose`.
class PaperFlightPose {
  const PaperFlightPose(this.progress);

  final double progress;

  static double _smooth(double value) {
    final x = value.clamp(0.0, 1.0);
    return x * x * (3 - 2 * x);
  }

  /// Travel starts shortly after the upper edge peels off the shelf.
  static double travel(double progress) =>
      Curves.easeInOutCubic.transform(((progress - 0.10) / 0.50).clamp(0.0, 1.0));

  double depthAt(double row, {double column = 0.5}) {
    if (progress <= 0 || progress >= 1) return 0;
    final v = row.clamp(0.0, 1.0);
    final peel = _smooth((progress - 0.02 - v * 0.11) / 0.12);
    // Keep the peel subtle and fully flattened before the cover finishes
    // turning edge-on into the spine hinge, both forward and in reverse.
    final landing = ((progress - 0.42) / 0.36).clamp(0.0, 1.0);
    final contact = (1 - v) * 0.66 + column.clamp(0.0, 1.0) * 0.34;
    final floating = 1 - _smooth((landing - contact * 0.70) / 0.30);
    final breeze = math.sin((v * 1.3 - progress * 1.6) * math.pi * 2);
    return peel *
        floating *
        (16 +
            6 * math.sin(v * math.pi) +
            2.5 * breeze * math.sin(progress * math.pi));
  }

  double get lift =>
      16 * _smooth(progress / 0.20) * (1 - _smooth((progress - 0.44) / 0.18));

  double get roll =>
      -0.042 *
      math.sin(progress.clamp(0.0, 1.0) * math.pi) *
      (1 - _smooth((progress - 0.44) / 0.18));
}

/// Captures the source cover widget into a single GPU texture once per flight
/// and warps it through a curved 3D mesh from [beginPlane] (oblique shelf face)
/// to a flat facing cover while respecting foreground [occlusion].
class PaperCoverBendSurface extends StatefulWidget {
  const PaperCoverBendSurface({
    super.key,
    required this.progress,
    required this.faceSize,
    required this.beginPlane,
    required this.backingColor,
    required this.child,
    this.occlusion,
  });

  final double progress;
  final Size faceSize;
  final ShelfCoverPlane beginPlane;
  final Color backingColor;
  final Path? occlusion;
  final Widget child;

  @override
  State<PaperCoverBendSurface> createState() => _PaperCoverBendSurfaceState();
}

class _PaperCoverBendSurfaceState extends State<PaperCoverBendSurface> {
  final GlobalKey _captureKey = GlobalKey();
  ui.Image? _texture;
  bool _captureQueued = false;

  @override
  void initState() {
    super.initState();
    _scheduleCapture();
  }

  void _scheduleCapture() {
    if (_captureQueued || _texture != null) return;
    _captureQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _texture != null) return;
      final boundary = _captureKey.currentContext?.findRenderObject();
      if (boundary is! RenderRepaintBoundary ||
          !boundary.hasSize ||
          boundary.size.isEmpty) {
        return;
      }
      final dpr = MediaQuery.devicePixelRatioOf(context);
      final scale = (dpr *
              math.max(
                1.0,
                widget.faceSize.longestSide / boundary.size.longestSide,
              ))
          .clamp(1.0, 6.0);
      try {
        final image = boundary.toImageSync(pixelRatio: scale);
        setState(() => _texture = image);
      } on FlutterError {
        // Fallback keeps rendering the untransformed child widget cleanly.
      }
    });
  }

  @override
  void dispose() {
    _texture?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final child = _texture == null
        ? RepaintBoundary(key: _captureKey, child: widget.child)
        : widget.child;
    return _PaperCoverMesh(
      progress: widget.progress,
      image: _texture,
      faceSize: widget.faceSize,
      beginPlane: widget.beginPlane,
      backingColor: widget.backingColor,
      occlusion: widget.occlusion,
      child: child,
    );
  }
}

class _PaperCoverMesh extends SingleChildRenderObjectWidget {
  const _PaperCoverMesh({
    required this.progress,
    required this.image,
    required this.faceSize,
    required this.beginPlane,
    required this.backingColor,
    required this.occlusion,
    required super.child,
  });

  final double progress;
  final ui.Image? image;
  final Size faceSize;
  final ShelfCoverPlane beginPlane;
  final Color backingColor;
  final Path? occlusion;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _PaperCoverMeshRender(this);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as _PaperCoverMeshRender).update(this);
  }
}

class _PaperCoverMeshRender extends RenderProxyBox {
  _PaperCoverMeshRender(this._config);

  _PaperCoverMesh _config;
  ui.ImageShader? _shader;
  ui.Image? _shaderImage;
  List<double> _rows = const <double>[];
  Float32List _positions = Float32List(0);
  Float32List _texture = Float32List(0);
  Uint16List _indices = Uint16List(0);
  Int32List _colors = Int32List(0);
  final Paint _paint = Paint()..isAntiAlias = true;
  final LayerHandle<TransformLayer> _fallbackLayer =
      LayerHandle<TransformLayer>();
  final LayerHandle<ClipPathLayer> _fallbackClipLayer =
      LayerHandle<ClipPathLayer>();

  void update(_PaperCoverMesh next) {
    if (_config.faceSize != next.faceSize) _rows = const <double>[];
    _config = next;
    markNeedsPaint();
  }

  ShelfCoverPlane _currentPlane(double progress) {
    if (progress <= 0) return _config.beginPlane;
    if (progress >= 1) return ShelfCoverPlane.flat;
    final depart = Curves.easeInOutCubic.transform(
      ((progress - 0.02) / 0.36).clamp(0.0, 1.0),
    );
    return ShelfCoverPlane.lerp(_config.beginPlane, ShelfCoverPlane.flat, depart);
  }

  double _occlusionAlpha(double progress) {
    if (_config.occlusion == null) return 0;
    if (progress < 0.16) {
      return 1 - Curves.easeInOut.transform((progress / 0.16).clamp(0.0, 1.0));
    }
    return 0;
  }

  @override
  Rect get paintBounds => (Offset.zero & size).inflate(28);

  void _prepareMesh(ui.Image image, PaperFlightPose pose) {
    if (_shaderImage != image) {
      _shader?.dispose();
      _shaderImage = image;
      _shader = ui.ImageShader(
        image,
        TileMode.clamp,
        TileMode.clamp,
        Matrix4.identity().storage,
        filterQuality: FilterQuality.medium,
      );
      _paint.shader = _shader;
    }

    final face = _config.faceSize;
    final radiusY = (4 / math.max(1.0, face.height)).clamp(0.0, 0.5);
    final radiusX = (4 / math.max(1.0, face.width)).clamp(0.0, 0.5);
    const columns = 15;

    if (_rows.isEmpty) {
      final rows = <double>{for (var i = 0; i <= 24; i++) i / 24};
      for (var i = 1; i <= 4; i++) {
        final v = radiusY * (1 - math.cos(i / 4 * math.pi / 2));
        rows.add(v);
        rows.add(1 - v);
      }
      _rows = rows.toList()..sort();
      _positions = Float32List(_rows.length * columns * 2);
      _texture = Float32List(_positions.length);
      _indices = Uint16List((_rows.length - 1) * (columns - 1) * 6);
      var tri = 0;
      for (var r = 0; r < _rows.length - 1; r++) {
        for (var c = 0; c < columns - 1; c++) {
          final tl = r * columns + c;
          final bl = tl + columns;
          _indices[tri++] = tl;
          _indices[tri++] = bl;
          _indices[tri++] = tl + 1;
          _indices[tri++] = tl + 1;
          _indices[tri++] = bl;
          _indices[tri++] = bl + 1;
        }
      }
      _colors = Int32List(_positions.length ~/ 2);
    }

    _colors.fillRange(0, _colors.length, _config.backingColor.toARGB32());
    final imgW = image.width.toDouble();
    final imgH = image.height.toDouble();
    final plane = _currentPlane(pose.progress);

    for (var r = 0; r < _rows.length; r++) {
      final v = _rows[r];
      final corner = math.min(v, 1 - v) / math.max(0.001, radiusY);
      final inset = corner >= 1
          ? 0.0
          : radiusX *
              (1 - math.sqrt(math.max(0, 1 - (1 - corner) * (1 - corner))));
      for (var c = 0; c < columns; c++) {
        final u = inset + (1 - 2 * inset) * c / (columns - 1);
        final scale = 300 / (300 - pose.depthAt(v, column: u));
        final base = (r * columns + c) * 2;
        final pt = plane.point(0.5 + (u - 0.5) * scale, 0.5 + (v - 0.5) * scale);
        _positions[base] = size.width * pt.dx;
        _positions[base + 1] = size.height * pt.dy;
        _texture[base] = imgW * u;
        _texture[base + 1] = imgH * v;
      }
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (size.isEmpty || child == null) return;
    final progress = _config.progress.clamp(0.0, 1.0);
    final pose = PaperFlightPose(progress);
    final occlAlpha = _occlusionAlpha(progress);
    final mask = occlAlpha > 0 && _config.occlusion != null
        ? (() {
            final inv = Matrix4.tryInvert(getTransformTo(null));
            return inv == null
                ? null
                : _config.occlusion!.transform(inv.storage);
          })()
        : null;

    final image = _config.image;
    if (image == null) {
      final matrix = Matrix4.identity()
        ..translateByDouble(size.width / 2, size.height / 2 - pose.lift, 0, 1)
        ..rotateZ(pose.roll)
        ..translateByDouble(-size.width / 2, -size.height / 2, 0, 1)
        ..multiply(_currentPlane(progress).toMatrix(size));

      void paintFallback(PaintingContext context, Offset offset) {
        _fallbackLayer.layer = context.pushTransform(
          needsCompositing,
          offset,
          matrix,
          (context, offset) => super.paint(context, offset),
          oldLayer: _fallbackLayer.layer,
        );
      }

      if (mask == null) {
        _fallbackClipLayer.layer = null;
        paintFallback(context, offset);
      } else {
        _fallbackClipLayer.layer = context.pushClipPath(
          needsCompositing,
          offset,
          paintBounds,
          Path.combine(
            PathOperation.difference,
            Path()..addRect(paintBounds),
            mask,
          ),
          paintFallback,
          oldLayer: _fallbackClipLayer.layer,
        );
      }
      return;
    }

    _fallbackLayer.layer = null;
    _fallbackClipLayer.layer = null;
    _prepareMesh(image, pose);

    final vertices = ui.Vertices.raw(
      ui.VertexMode.triangles,
      _positions,
      textureCoordinates: _texture,
      indices: _indices,
    );
    final canvas = context.canvas;
    if (mask != null) canvas.saveLayer(paintBounds.shift(offset), Paint());
    canvas.save();
    canvas.translate(
      offset.dx + size.width / 2,
      offset.dy + size.height / 2 - pose.lift,
    );
    canvas.rotate(pose.roll);
    canvas.translate(-size.width / 2, -size.height / 2);
    canvas.drawVertices(vertices, BlendMode.srcOver, _paint);
    canvas.restore();
    if (mask != null) {
      canvas.drawPath(
        mask.shift(offset),
        Paint()
          ..blendMode = BlendMode.dstOut
          ..color = Colors.black.withValues(alpha: occlAlpha),
      );
      canvas.restore();
    }
    vertices.dispose();
  }

  @override
  void dispose() {
    _fallbackLayer.layer = null;
    _fallbackClipLayer.layer = null;
    _shader?.dispose();
    super.dispose();
  }
}

/// Deterministic halftone ink/paper stipple veil inspired by the reference
/// video's book-open particle dissolve. Zero textures, zero state, fully
/// reversible when closing the book (`progress` going 1 -> 0).
class InkParticleVeil extends StatelessWidget {
  const InkParticleVeil({
    super.key,
    required this.progress,
    required this.originRect,
    required this.color,
    this.paperColor,
  });

  final double progress;
  final Rect originRect;
  final Color color;
  final Color? paperColor;

  @override
  Widget build(BuildContext context) {
    if (progress <= 0.04 || progress >= 0.96) {
      return const SizedBox.shrink();
    }
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _InkParticlePainter(
            progress: progress,
            originRect: originRect,
            inkColor: color,
            paperColor: paperColor ?? color,
          ),
        ),
      ),
    );
  }
}

class _InkParticlePainter extends CustomPainter {
  const _InkParticlePainter({
    required this.progress,
    required this.originRect,
    required this.inkColor,
    required this.paperColor,
  });

  final double progress;
  final Rect originRect;
  final Color inkColor;
  final Color paperColor;

  static double _hash(int seed) {
    var x = seed ^ 0x45d9f3b;
    x = ((x >> 16) ^ x) * 0x45d9f3b;
    x = ((x >> 16) ^ x) * 0x45d9f3b;
    x = (x >> 16) ^ x;
    return (x & 0x7fffffff) / 0x7fffffff;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final t = ((progress - 0.14) / 0.72).clamp(0.0, 1.0);
    if (t <= 0 || t >= 1) return;

    // Bell-shaped density envelope: dense right as the cover turns edge-on,
    // clearing cleanly as text settles.
    final envelope = math.sin(t * math.pi);
    final inkPaint = Paint();
    const count = 180;

    for (var i = 0; i < count; i++) {
      final rx = _hash(i * 3 + 1);
      final ry = _hash(i * 3 + 2);
      final rs = _hash(i * 3 + 3);
      final birth = rs * 0.42;
      final local = ((t - birth) / 0.58).clamp(0.0, 1.0);
      if (local <= 0 || local >= 1) continue;

      final ease = Curves.easeOutCubic.transform(local);
      final startX = originRect.left + originRect.width * rx;
      final startY = originRect.top + originRect.height * ry;
      // Drift diagonally across the page like light stippled ink dust.
      final driftX = (rx - 0.25) * size.width * 0.55 + 32 * (rs - 0.5);
      final driftY = (ry - 0.55) * size.height * 0.42 - 18 * rs;
      final x = startX + driftX * ease;
      final y = startY + driftY * ease;

      final radius = (1.1 + rs * 2.1) * (1 - ease * 0.55);
      final alpha = (math.sin(local * math.pi) * envelope * (0.28 + 0.34 * rs))
          .clamp(0.0, 0.55);
      if (alpha < 0.02 || radius < 0.4) continue;

      final tint = i % 5 == 0 ? paperColor : inkColor;
      inkPaint.color = tint.withValues(alpha: alpha);
      if (i % 7 == 0) {
        // Tiny ink streak grain for editorial paper texture.
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset(x, y),
              width: radius * 2.6,
              height: radius * 0.85,
            ),
            const Radius.circular(0.8),
          ),
          inkPaint,
        );
      } else {
        canvas.drawCircle(Offset(x, y), radius, inkPaint);
      }
    }
  }

  @override
  bool shouldRepaint(_InkParticlePainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.originRect != originRect ||
      oldDelegate.inkColor != inkColor;
}
