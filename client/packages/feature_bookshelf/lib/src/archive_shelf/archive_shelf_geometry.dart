import 'dart:ui';

/// Shared isometric geometry for the 3D archive bookshelf row.
/// Adapted from Wenku8_Flutter's `ArchiveShelfGeometry`.
abstract final class ArchiveShelfGeometry {
  static const double maxViewportWidth = 520.0;
  static const double depthX = 0.66;
  static const double depthY = -0.30;
  static const double rowStep = 2.5;
  static const double spineTilt = 0.10;
  static const double waveRadius = 1.48;

  static double spineFor(double width) => (width * 0.044).clamp(15.0, 20.0);

  static double pitchFor(double width) => spineFor(width) + 11.5;

  static double coverFor(double width) => (width * 0.32).clamp(100.0, 132.0);

  static double bodyHeight(double cover) => (cover - 18) * 166 / 118 + 52;

  static double footprint(double spine, double cover) => spine + cover * depthX;

  static double pullDistance(double cover) => cover * 0.84;

  static double baseY(double cover, double height) =>
      -cover * depthY + height * 0.60 + 12;

  static double rowHeight(double cover, double height) =>
      baseY(cover, height) + height + 54;

  static double railY(double distance) {
    final d = distance.clamp(-7.0, 7.0);
    return d * rowStep + d * d * 0.45;
  }

  /// Resolves the top-left origin of a book solid given its extraction [weight]
  /// in `[0, 1]`. Zero sits in the shelf rail; one lifts forward and upward.
  static Offset origin(double cover, double height, double weight) {
    final pull = pullDistance(cover) * weight * (1.24 - 0.24 * weight);
    final lift = weight * weight * (3 - 2 * weight);
    return Offset(
      -pull * depthX,
      baseY(cover, height) - pull * depthY - height * 0.60 * lift,
    );
  }
}
