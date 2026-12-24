import 'package:material_ui/material_ui.dart';

/// Affine basis of a cover face normalized inside its global bounding rect.
/// Preserves the exact skew/slant of an isometric 3D bookshelf cover so
/// book-open/close flights lift seamlessly off the spine rather than snapping
/// to a flat axis-aligned rectangle first.
@immutable
class ShelfCoverPlane {
  const ShelfCoverPlane(this.origin, this.horizontal, this.vertical);

  static const ShelfCoverPlane flat = ShelfCoverPlane(
    Offset.zero,
    Offset(1, 0),
    Offset(0, 1),
  );

  final Offset origin;
  final Offset horizontal;
  final Offset vertical;

  Offset point(double u, double v) => origin + horizontal * u + vertical * v;

  static ShelfCoverPlane lerp(
    ShelfCoverPlane a,
    ShelfCoverPlane b,
    double t,
  ) =>
      ShelfCoverPlane(
        Offset.lerp(a.origin, b.origin, t)!,
        Offset.lerp(a.horizontal, b.horizontal, t)!,
        Offset.lerp(a.vertical, b.vertical, t)!,
      );

  bool get isFlat =>
      (origin - Offset.zero).distanceSquared < 1e-6 &&
      (horizontal - const Offset(1, 0)).distanceSquared < 1e-6 &&
      (vertical - const Offset(0, 1)).distanceSquared < 1e-6;

  Matrix4 toMatrix(Size size) {
    final w = size.width == 0 ? 1.0 : size.width;
    final h = size.height == 0 ? 1.0 : size.height;
    return Matrix4.identity()
      ..setEntry(0, 0, horizontal.dx)
      ..setEntry(1, 0, horizontal.dy * h / w)
      ..setEntry(0, 1, vertical.dx * w / h)
      ..setEntry(1, 1, vertical.dy)
      ..setEntry(0, 3, origin.dx * w)
      ..setEntry(1, 3, origin.dy * h);
  }

  /// Captures the normalized affine face basis of [face] in global coords.
  static ShelfCoverPlane fromRenderBox(RenderBox face) {
    if (!face.attached || !face.hasSize || face.size.isEmpty) {
      return flat;
    }
    final matrix = face.getTransformTo(null);
    final bounds = MatrixUtils.transformRect(matrix, Offset.zero & face.size);
    if (bounds.isEmpty || !bounds.width.isFinite || !bounds.height.isFinite) {
      return flat;
    }

    Offset norm(Offset local) {
      final world = MatrixUtils.transformPoint(matrix, local);
      return Offset(
        (world.dx - bounds.left) / bounds.width,
        (world.dy - bounds.top) / bounds.height,
      );
    }

    final o = norm(Offset.zero);
    return ShelfCoverPlane(
      o,
      norm(Offset(face.size.width, 0)) - o,
      norm(Offset(0, face.size.height)) - o,
    );
  }
}

/// Source scenes (like the 3D archive shelf) implement this so the cover flight
/// can mask itself behind foreground books while pulling out of the row.
abstract interface class ShelfCoverOcclusionSource {
  /// Returns the unioned global-coordinate [Path] of all foreground solids
  /// that overlap [face], or `null` if nothing occludes it.
  Path? coverOcclusion(RenderBox face);
}

/// Geometry, affine face plane, occlusion mask, and original fixed-layout cover
/// for one shelf → reader transition.
class ShelfCoverOrigin {
  ShelfCoverOrigin(this.bookId);

  final String bookId;
  final GlobalKey _internalKey = GlobalKey();
  GlobalKey? _externalKey;
  final ValueNotifier<bool> hidden = ValueNotifier<bool>(false);

  GlobalKey get _activeKey => _externalKey ?? _internalKey;

  bool get isAttached => _activeKey.currentContext != null;

  void dispose() => hidden.dispose();

  void bindExternalKey(GlobalKey key) {
    _externalKey = key;
  }

  Widget wrap(Widget cover) => ValueListenableBuilder<bool>(
        valueListenable: hidden,
        child: cover,
        builder: (_, hide, child) =>
            Opacity(key: _internalKey, opacity: hide ? 0 : 1, child: child),
      );

  Widget? get cover => (_activeKey.currentWidget as Opacity?)?.child;

  RenderBox? get _renderBox {
    final context = _activeKey.currentContext;
    if (context == null || !context.mounted) return null;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize || box.size.isEmpty) {
      return null;
    }
    return box;
  }

  Rect? get bounds {
    final box = _renderBox;
    final context = _activeKey.currentContext;
    if (box == null || context == null) return null;
    final rect = MatrixUtils.transformRect(
      box.getTransformTo(null),
      Offset.zero & box.size,
    );
    final viewport = Scrollable.maybeOf(context)?.context.findRenderObject();
    if (viewport is RenderBox &&
        viewport.hasSize &&
        !(MatrixUtils.transformRect(
          viewport.getTransformTo(null),
          Offset.zero & viewport.size,
        ).contains(rect.center))) {
      return null;
    }
    return rect.isFinite ? rect : null;
  }

  /// Normalized affine basis of the cover face when rendered on an oblique
  /// 3D shelf volume, or `null` when rendered flat (grid/list).
  ShelfCoverPlane? get plane {
    final box = _renderBox;
    if (box == null) return null;
    final captured = ShelfCoverPlane.fromRenderBox(box);
    return captured.isFlat ? null : captured;
  }

  /// Local un-transformed face size for crisp mesh generation during flight.
  Size? get faceSize => _renderBox?.size;

  /// Unioned global occlusion silhouette from foreground shelf solids, or `null`.
  Path? get occlusion {
    final box = _renderBox;
    if (box == null) return null;
    RenderObject? ancestor = box.parent;
    while (ancestor != null) {
      if (ancestor is ShelfCoverOcclusionSource) {
        return (ancestor as ShelfCoverOcclusionSource).coverOcclusion(box);
      }
      ancestor = ancestor.parent;
    }
    return null;
  }
}
