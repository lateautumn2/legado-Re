import 'dart:math' as math;

import 'package:core_domain/core_domain.dart';
import 'package:design_system/src/tokens/app_tokens.dart';
import 'package:material_ui/material_ui.dart';

enum AppSurfaceRole { card, input, pill, menu, sheet, nav, row }

/// Component geometry and composition, separate from the colour palette.
class AppComponentStyle {
  const AppComponentStyle._(
    this.style,
    this.rowHeight,
    this.rowGutter,
    this.optionGap,
    this.optionMarker,
    this.disclosureIcon,
    this.serif,
    this.sheetInset,
  );

  factory AppComponentStyle.forStyle(AppStyle style) => switch (style) {
    AppStyle.classic => const AppComponentStyle._(
      AppStyle.classic,
      46,
      0,
      0,
      Icons.check_rounded,
      Icons.chevron_right_rounded,
      false,
      12,
    ),
    AppStyle.liquidGlass => const AppComponentStyle._(
      AppStyle.liquidGlass,
      52,
      8,
      5,
      Icons.check_circle_rounded,
      Icons.unfold_more_rounded,
      false,
      16,
    ),
    AppStyle.material => const AppComponentStyle._(
      AppStyle.material,
      54,
      10,
      4,
      Icons.radio_button_checked,
      Icons.arrow_forward_rounded,
      false,
      12,
    ),
    AppStyle.aurora => const AppComponentStyle._(
      AppStyle.aurora,
      50,
      8,
      6,
      Icons.auto_awesome_rounded,
      Icons.arrow_forward_ios_rounded,
      false,
      18,
    ),
    AppStyle.editorial => const AppComponentStyle._(
      AppStyle.editorial,
      48,
      8,
      0,
      Icons.bookmark_rounded,
      Icons.east_rounded,
      true,
      8,
    ),
    AppStyle.floating => const AppComponentStyle._(
      AppStyle.floating,
      55,
      8,
      7,
      Icons.adjust_rounded,
      Icons.north_east_rounded,
      false,
      22,
    ),
    AppStyle.geometric => const AppComponentStyle._(
      AppStyle.geometric,
      44,
      7,
      2,
      Icons.stop_rounded,
      Icons.arrow_right_rounded,
      false,
      8,
    ),
    AppStyle.daylight => const AppComponentStyle._(
      AppStyle.daylight,
      46,
      7,
      0,
      Icons.done_all_rounded,
      Icons.chevron_right_rounded,
      false,
      10,
    ),
  };

  static AppComponentStyle of(BuildContext context) =>
      AppComponentStyle.forStyle(context.tokens.appStyle);

  final AppStyle style;
  final double rowHeight;
  final double rowGutter;
  final double optionGap;
  final IconData optionMarker;
  final IconData disclosureIcon;
  final bool serif;
  final double sheetInset;
  bool get ruled =>
      style == AppStyle.classic ||
      style == AppStyle.editorial ||
      style == AppStyle.daylight ||
      style == AppStyle.geometric;

  BorderRadius radius(
    AppTokens tokens,
    AppSurfaceRole role, [
    double? override,
  ]) {
    final compact =
        role == AppSurfaceRole.pill ||
        role == AppSurfaceRole.input ||
        role == AppSurfaceRole.row;
    final base =
        override ??
        (compact
            ? tokens.radiusPill
            : role == AppSurfaceRole.sheet
            ? tokens.radiusDock
            : tokens.radiusCard);
    if (style == AppStyle.classic || override != null) {
      return BorderRadius.circular(base);
    }
    Radius r(double value) => Radius.circular(value);
    return switch (style) {
      AppStyle.liquidGlass => BorderRadius.circular(compact ? 28 : base + 4),
      AppStyle.material => BorderRadius.circular(compact ? 20 : base),
      AppStyle.aurora => BorderRadius.only(
        topLeft: r(base + 5),
        topRight: r(base * .54),
        bottomLeft: r(base * .54),
        bottomRight: r(base + 5),
      ),
      AppStyle.editorial => BorderRadius.circular(
        role == AppSurfaceRole.pill ? 0 : 3,
      ),
      AppStyle.floating => BorderRadius.vertical(
        top: r(base + 4),
        bottom: r(base * .68),
      ),
      AppStyle.geometric => BorderRadius.zero,
      AppStyle.daylight => BorderRadius.circular(compact ? 3 : 7),
      AppStyle.classic => BorderRadius.circular(base),
    };
  }

  BoxDecoration decoration(
    AppTokens tokens,
    AppSurfaceRole role, {
    double? radius,
    Color? color,
    Color? borderColor,
    bool elevated = true,
    bool selected = false,
  }) {
    final compact =
        role == AppSurfaceRole.row ||
        role == AppSurfaceRole.pill ||
        role == AppSurfaceRole.input;
    final selectedFill = Color.alphaBlend(
      tokens.accent.withValues(alpha: .16),
      tokens.cardSurface,
    );
    final plain =
        color ??
        (selected
            ? selectedFill
            : compact
            ? tokens.cardSurfaceSubtle
            : tokens.cardSurface);
    final line =
        borderColor ?? (selected ? tokens.accent : tokens.hairlineBorder);
    BorderSide edge([double? width, Color? tint]) =>
        BorderSide(color: tint ?? line, width: width ?? tokens.hairlineWidth);
    final edgeStyle = switch (style) {
      AppStyle.material when borderColor == null =>
        selected ? Border.fromBorderSide(edge(1.4)) : null,
      AppStyle.editorial => Border(
        top: edge(1.4),
        bottom: edge(1.4),
        left: edge(.6),
        right: edge(.6),
      ),
      AppStyle.geometric => Border(
        top: edge(1.1),
        bottom: edge(1.1),
        left: edge(selected || !compact ? 3 : 1.1),
        right: edge(1.1),
      ),
      AppStyle.daylight when compact => null,
      _ => Border.fromBorderSide(edge()),
    };
    final gradient = color != null
        ? null
        : switch (style) {
            AppStyle.liquidGlass => LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              stops: const [0, .32, .66, 1],
              colors: [
                Color.alphaBlend(Colors.white.withValues(alpha: .13), plain),
                Color.alphaBlend(tokens.accent.withValues(alpha: .08), plain),
                plain,
                Color.alphaBlend(Colors.black.withValues(alpha: .19), plain),
              ],
            ),
            AppStyle.aurora => LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color.alphaBlend(
                  const Color(0xFFCE8DFF).withValues(alpha: .12),
                  plain,
                ),
                plain,
                Color.alphaBlend(
                  const Color(0xFF79A8FF).withValues(alpha: .1),
                  plain,
                ),
              ],
            ),
            AppStyle.floating => LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color.alphaBlend(Colors.black.withValues(alpha: .14), plain),
                plain,
                Color.alphaBlend(tokens.accent.withValues(alpha: .10), plain),
              ],
              stops: const [0, .73, 1],
            ),
            _ => null,
          };
    final shadow = elevated
        ? switch (style) {
            AppStyle.editorial || AppStyle.geometric => null,
            AppStyle.floating => [
              BoxShadow(
                color: tokens.shadowColor,
                blurRadius: 28,
                spreadRadius: -3,
                offset: const Offset(0, 12),
              ),
            ],
            AppStyle.liquidGlass => [
              BoxShadow(
                color: tokens.shadowColor,
                blurRadius: 24,
                spreadRadius: -4,
                offset: const Offset(0, 9),
              ),
            ],
            AppStyle.material => [
              BoxShadow(
                color: tokens.shadowColor,
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
            _ => [
              BoxShadow(
                color: tokens.shadowColor,
                blurRadius: 14,
                spreadRadius: -3,
                offset: const Offset(0, 5),
              ),
            ],
          }
        : null;
    return BoxDecoration(
      color: plain,
      gradient: gradient,
      borderRadius: this.radius(tokens, role, radius),
      border: edgeStyle,
      boxShadow: shadow,
    );
  }

  /// A second visual layer for full surfaces; keeps adornments out of layout.
  Widget adorn(AppTokens tokens, AppSurfaceRole role, Widget child) {
    if (style == AppStyle.classic || style == AppStyle.material) return child;
    return CustomPaint(
      foregroundPainter: _SurfaceDetail(this, tokens, role),
      child: child,
    );
  }

  BoxDecoration tabDecoration(AppTokens tokens) =>
      decoration(tokens, AppSurfaceRole.pill, selected: true, elevated: false);
}

class _SurfaceDetail extends CustomPainter {
  const _SurfaceDetail(this.finish, this.tokens, this.role);

  final AppComponentStyle finish;
  final AppTokens tokens;
  final AppSurfaceRole role;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    if (w < 36 || h < 24) return;
    final compact =
        role == AppSurfaceRole.row ||
        role == AppSurfaceRole.input ||
        role == AppSurfaceRole.pill;
    final ink = Paint()
      ..color = tokens.accent.withValues(alpha: .32)
      ..strokeWidth = 1;
    switch (finish.style) {
      case AppStyle.liquidGlass:
        final x = math.min(w * .34, 96.0);
        ink.shader = LinearGradient(
          colors: [
            Colors.transparent,
            Colors.white38,
            Colors.white.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromLTWH(8, 0, x, 8));
        canvas.drawLine(const Offset(8, 4), Offset(8 + x, 4), ink);
      case AppStyle.aurora:
        if (compact) return;
        ink.color = tokens.accent.withValues(alpha: .65);
        canvas.drawCircle(Offset(w - 12, 10), 1.5, ink);
        canvas.drawCircle(Offset(w - 18, 10), 1, ink);
        canvas.drawCircle(Offset(w - 23, 10), .75, ink);
      case AppStyle.editorial:
        if (compact) return;
        final path = Path();
        for (final (dx, dy) in [
          (1.0, 1.0),
          (-1.0, 1.0),
          (1.0, -1.0),
          (-1.0, -1.0),
        ]) {
          final x = dx > 0 ? 4.0 : w - 4;
          final y = dy > 0 ? 4.0 : h - 4;
          path.moveTo(x, y + 7 * dy);
          path.lineTo(x, y);
          path.lineTo(x + 7 * dx, y);
        }
        ink.style = PaintingStyle.stroke;
        canvas.drawPath(path, ink);
      case AppStyle.floating:
        if (compact) return;
        final x = math.min(w * .48, 144.0);
        ink.strokeWidth = 2;
        ink.strokeCap = StrokeCap.round;
        canvas.drawLine(
          Offset((w - x) / 2, h - 4),
          Offset((w + x) / 2, h - 4),
          ink,
        );
      case AppStyle.geometric:
        if (compact) return;
        ink.color = tokens.accent;
        canvas.drawPath(
          Path()
            ..moveTo(w - 13, 0)
            ..lineTo(w, 0)
            ..lineTo(w, 13)
            ..close(),
          ink,
        );
      case AppStyle.daylight:
        if (compact) {
          canvas.drawLine(Offset(3, h - 1), Offset(w - 3, h - 1), ink);
          return;
        }
        for (var i = 0; i < 3; i++) {
          canvas.drawLine(
            Offset(w - 15 + i * 4, 5),
            Offset(w - 15 + i * 4, 11),
            ink,
          );
          canvas.drawLine(
            Offset(w - 16, 5 + i * 3),
            Offset(w - 6, 5 + i * 3),
            ink,
          );
        }
      case AppStyle.classic:
      case AppStyle.material:
        break;
    }
  }

  @override
  bool shouldRepaint(covariant _SurfaceDetail oldDelegate) =>
      oldDelegate.finish.style != finish.style ||
      oldDelegate.tokens != tokens ||
      oldDelegate.role != role;
}
