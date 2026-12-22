import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:design_system/src/theme/app_motion.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

/// Captures the outgoing theme frame whenever [themeKey] changes and reveals
/// the live new theme underneath via an expanding circular wipe centered at
/// the user's most recent pointer tap (Telegram / iOS style).
///
/// The app widget tree stays mounted underneath, preserving navigation stacks,
/// scroll offsets, and reader state.
class ThemeRevealHost extends StatefulWidget {
  const ThemeRevealHost({
    super.key,
    required this.themeKey,
    required this.child,
    this.ringColor,
    this.duration = const Duration(milliseconds: 850),
  });

  final Object themeKey;
  final Widget child;
  final Color? ringColor;
  final Duration duration;

  @override
  State<ThemeRevealHost> createState() => _ThemeRevealHostState();
}

class _ThemeRevealHostState extends State<ThemeRevealHost>
    with SingleTickerProviderStateMixin {
  final GlobalKey _boundaryKey = GlobalKey();
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
  )..addStatusListener(_handleStatus);
  late final Animation<double> _progress = CurvedAnimation(
    parent: _controller,
    curve: const Cubic(0.30, 0.20, 0.60, 0.96),
  );

  static const Duration _tapFreshnessWindow = Duration(milliseconds: 2500);

  ui.Image? _snapshot;
  Offset? _lastTapGlobal;
  DateTime? _lastTapTime;
  Offset _revealCenter = Offset.zero;
  bool _animating = false;

  void _handleStatus(AnimationStatus status) {
    // Only clear on natural completion: calling forward(from: 0.0) to restart
    // an in-flight reveal emits AnimationStatus.dismissed transiently.
    if (status == AnimationStatus.completed) {
      _releaseSnapshot();
    }
  }

  void _releaseSnapshot() {
    final old = _snapshot;
    if (old == null && !_animating) return;
    if (mounted) {
      setState(() {
        _snapshot = null;
        _animating = false;
      });
    } else {
      _snapshot = null;
      _animating = false;
    }
    if (old != null) {
      // Defer disposal one post-frame so the final paint pass cannot reference
      // a disposed GPU texture.
      WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
    }
  }

  @override
  void didUpdateWidget(covariant ThemeRevealHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.duration != widget.duration) {
      _controller.duration = widget.duration;
    }
    if (oldWidget.themeKey != widget.themeKey) {
      _startReveal();
    }
  }

  void _startReveal() {
    if (!mounted || AppMotion.reduced(context)) {
      _releaseSnapshot();
      return;
    }
    final obj = _boundaryKey.currentContext?.findRenderObject();
    if (obj is! _RenderSnapshotRepaintBoundary || !obj.hasSize || obj.size.isEmpty) {
      return;
    }

    final dpr = MediaQuery.devicePixelRatioOf(context).clamp(1.0, 3.0);
    final captured = obj.capturePreviousFrame(dpr);
    if (captured == null) {
      return;
    }

    final lastTap = _lastTapGlobal;
    final lastTime = _lastTapTime;
    final isFreshTap = lastTap != null &&
        lastTime != null &&
        DateTime.now().difference(lastTime) <= _tapFreshnessWindow;
    final origin = isFreshTap
        ? obj.globalToLocal(lastTap)
        : obj.size.center(Offset.zero);
    final clampedOrigin = Offset(
      origin.dx.clamp(0.0, obj.size.width),
      origin.dy.clamp(0.0, obj.size.height),
    );

    final previous = _snapshot;
    setState(() {
      _snapshot = captured;
      _revealCenter = clampedOrigin;
      _animating = true;
    });
    if (previous != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => previous.dispose());
    }
    unawaited(_controller.forward(from: 0.0));
  }

  @override
  void dispose() {
    _controller.removeStatusListener(_handleStatus);
    _controller.dispose();
    final old = _snapshot;
    _snapshot = null;
    old?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final snapshot = _snapshot;
    final showOverlay = _animating && snapshot != null;

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (event) {
        _lastTapGlobal = event.position;
        _lastTapTime = DateTime.now();
      },
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          _SnapshotRepaintBoundary(
            key: _boundaryKey,
            child: widget.child,
          ),
          if (showOverlay)
            Positioned.fill(
              child: IgnorePointer(
                child: AnimatedBuilder(
                  animation: _progress,
                  builder: (context, _) => CustomPaint(
                    key: const ValueKey('theme-reveal-overlay'),
                    painter: _CircularThemeRevealPainter(
                      snapshot: snapshot,
                      center: _revealCenter,
                      progress: _progress.value,
                      ringColor: widget.ringColor ?? Colors.white,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _CircularThemeRevealPainter extends CustomPainter {
  const _CircularThemeRevealPainter({
    required this.snapshot,
    required this.center,
    required this.progress,
    required this.ringColor,
  });

  final ui.Image snapshot;
  final Offset center;
  final double progress;
  final Color ringColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final t = progress.clamp(0.0, 1.0);

    // Distance to the farthest corner guarantees the circle clears the entire
    // screen regardless of tap location.
    final dx = math.max(center.dx, size.width - center.dx);
    final dy = math.max(center.dy, size.height - center.dy);
    final maxRadius = math.sqrt(dx * dx + dy * dy) + 2.0;
    final radius = maxRadius * t;

    final fullRect = Offset.zero & size;
    final holePath = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(fullRect)
      ..addOval(Rect.fromCircle(center: center, radius: radius));

    canvas.save();
    canvas.clipPath(holePath);
    canvas.drawImageRect(
      snapshot,
      Rect.fromLTWH(
        0,
        0,
        snapshot.width.toDouble(),
        snapshot.height.toDouble(),
      ),
      fullRect,
      Paint()..filterQuality = FilterQuality.low,
    );
    canvas.restore();

    // Subtle crisp leading wavefront highlight while expanding.
    if (t > 0.02 && t < 0.96) {
      final ringAlpha = ((1.0 - t) * 0.42).clamp(0.0, 0.42);
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6 + (1.0 - t) * 2.0
          ..color = ringColor.withValues(alpha: ringAlpha),
      );
    }
  }

  @override
  bool shouldRepaint(_CircularThemeRevealPainter oldDelegate) =>
      oldDelegate.snapshot != snapshot ||
      oldDelegate.center != center ||
      oldDelegate.progress != progress ||
      oldDelegate.ringColor != ringColor;
}

class _SnapshotRepaintBoundary extends SingleChildRenderObjectWidget {
  const _SnapshotRepaintBoundary({
    super.key,
    required super.child,
  });

  @override
  RenderRepaintBoundary createRenderObject(BuildContext context) =>
      _RenderSnapshotRepaintBoundary();
}

/// Exposes synchronous capture of the already-painted retained [OffsetLayer]
/// so an in-flight child ripple/animation marking `debugNeedsPaint = true`
/// during the same frame does not suppress the outgoing theme snapshot.
class _RenderSnapshotRepaintBoundary extends RenderRepaintBoundary {
  ui.Image? capturePreviousFrame(double pixelRatio) {
    final currentLayer = layer;
    if (currentLayer is! OffsetLayer ||
        !attached ||
        !hasSize ||
        size.isEmpty ||
        debugNeedsLayout) {
      return null;
    }
    try {
      return currentLayer.toImageSync(
        Offset.zero & size,
        pixelRatio: pixelRatio,
      );
    } on FlutterError {
      return null;
    } catch (_) {
      return null;
    }
  }
}
