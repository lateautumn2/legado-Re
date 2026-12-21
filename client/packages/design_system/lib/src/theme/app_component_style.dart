import 'dart:ui' as ui show ImageFilter;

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
      50,
      10,
      4,
      Icons.check_rounded,
      Icons.chevron_right_rounded,
      false,
      16,
    ),
    AppStyle.liquidGlass => const AppComponentStyle._(
      AppStyle.liquidGlass,
      52,
      12,
      8,
      Icons.check_circle_rounded,
      Icons.unfold_more_rounded,
      false,
      18,
    ),
    AppStyle.aurora => const AppComponentStyle._(
      AppStyle.aurora,
      54,
      14,
      10,
      Icons.auto_awesome_rounded,
      Icons.arrow_forward_ios_rounded,
      false,
      20,
    ),
    AppStyle.editorial => const AppComponentStyle._(
      AppStyle.editorial,
      54,
      12,
      0,
      Icons.bookmark_rounded,
      Icons.east_rounded,
      true,
      20,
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

  /// Only editorial columns need rules between rows.
  /// Group dividers, active tabs and page furniture are independent decisions.
  bool get ruled => style == AppStyle.editorial;
  bool get underlinedTabs => false;
  bool get separateRows => style == AppStyle.aurora;
  bool get containedIcons => switch (style) {
    AppStyle.liquidGlass || AppStyle.aurora || AppStyle.classic => true,
    _ => false,
  };
  double get pageGutter => sheetInset;
  double get cardGap => switch (style) {
    AppStyle.aurora => 16,
    AppStyle.liquidGlass => 14,
    _ => 12,
  };

  Color selectionFill(AppTokens tokens) {
    final tint = switch (style) {
      AppStyle.aurora => .18,
      AppStyle.liquidGlass => .15,
      AppStyle.editorial => .13,
      _ => .095,
    };
    return Color.alphaBlend(
      tokens.accent.withValues(alpha: tint),
      tokens.cardSurface,
    );
  }

  Color selectionInk(AppTokens tokens) => tokens.accent;

  BorderRadius radius(
    AppTokens tokens,
    AppSurfaceRole role, [
    double? override,
  ]) {
    if (override != null) return BorderRadius.circular(override);
    final base = switch (role) {
      AppSurfaceRole.pill || AppSurfaceRole.input => tokens.radiusPill,
      AppSurfaceRole.row => tokens.radiusCard.clamp(0.0, 16.0),
      AppSurfaceRole.sheet when style == AppStyle.classic => tokens.radiusDock,
      AppSurfaceRole.nav when style == AppStyle.liquidGlass => tokens.radiusDock,
      _ => tokens.radiusCard,
    };
    if (style == AppStyle.aurora) {
      return BorderRadius.only(
        topLeft: Radius.circular(base),
        topRight: const Radius.circular(8),
        bottomLeft: const Radius.circular(8),
        bottomRight: Radius.circular(base),
      );
    }
    return BorderRadius.circular(base);
  }

  BorderSide frameSide(AppTokens tokens, AppSurfaceRole role) {
    if (_compact(role)) return BorderSide.none;
    return switch (style) {
      AppStyle.liquidGlass => BorderSide.none,
      AppStyle.aurora => BorderSide(
        color: Color.lerp(
          tokens.hairlineBorder.withValues(alpha: .70),
          tokens.accent.withValues(alpha: .28),
          .45,
        )!,
        width: tokens.hairlineWidth,
      ),
      AppStyle.editorial => BorderSide(
        color: tokens.hairlineBorder.withValues(alpha: .72),
        width: tokens.hairlineWidth,
      ),
      AppStyle.classic => BorderSide(
        color: tokens.hairlineBorder,
        width: tokens.hairlineWidth,
      ),
    };
  }

  Border? frame(AppTokens tokens, AppSurfaceRole role) {
    final edge = frameSide(tokens, role);
    return edge == BorderSide.none ? null : Border.fromBorderSide(edge);
  }

  static bool _compact(AppSurfaceRole role) =>
      role == AppSurfaceRole.row ||
      role == AppSurfaceRole.pill ||
      role == AppSurfaceRole.input;

  BoxDecoration decoration(
    AppTokens tokens,
    AppSurfaceRole role, {
    double? radius,
    Color? color,
    Color? borderColor,
    bool elevated = true,
    bool selected = false,
  }) {
    final compact = _compact(role);
    final isLiquid = style == AppStyle.liquidGlass;
    final isFloatingOverlay =
        role == AppSurfaceRole.nav ||
        role == AppSurfaceRole.sheet ||
        role == AppSurfaceRole.menu;
    final baseFill =
        color ??
        (selected
            ? selectionFill(tokens)
            : switch (role) {
                AppSurfaceRole.row when !separateRows => Colors.transparent,
                AppSurfaceRole.input ||
                AppSurfaceRole.pill ||
                AppSurfaceRole.row => tokens.cardSurfaceSubtle,
                _ => tokens.cardSurface,
              });
    final fill = isLiquid && !compact && !selected && color == null
        ? baseFill.withValues(alpha: isFloatingOverlay ? .54 : .72)
        : baseFill;
    // Never put the glass sheen, Arc wash or ambient shadow on nested controls.
    final wash = compact || selected || color != null
        ? null
        : switch (style) {
            AppStyle.liquidGlass => LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: isFloatingOverlay
                  ? <Color>[
                      Colors.white.withValues(alpha: .20),
                      Colors.white.withValues(alpha: .04),
                      tokens.accent.withValues(alpha: .10),
                    ]
                  : <Color>[
                      Colors.white.withValues(alpha: .12),
                      Colors.transparent,
                      tokens.accent.withValues(alpha: .06),
                    ],
              stops: const [0, .46, 1],
            ),
            AppStyle.aurora => LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                tokens.surfaceHighlight ?? fill,
                fill,
                Color.alphaBlend(tokens.accent.withValues(alpha: .09), fill),
              ],
            ),
            _ => null,
          };
    final List<BoxShadow>? shadows = !elevated || compact
        ? null
        : switch (style) {
            AppStyle.liquidGlass => [
              BoxShadow(
                color: tokens.shadowColor,
                blurRadius: isFloatingOverlay ? 28 : 18,
                spreadRadius: -5,
                offset: Offset(0, isFloatingOverlay ? 12 : 7),
              ),
            ],
            AppStyle.aurora => [
              BoxShadow(
                color: tokens.shadowColor,
                blurRadius: 24,
                spreadRadius: -4,
                offset: const Offset(0, 12),
              ),
              BoxShadow(
                color: tokens.shadowColor.withValues(alpha: .65),
                blurRadius: 8,
                spreadRadius: -2,
                offset: const Offset(0, 3),
              ),
            ],
            AppStyle.editorial when role == AppSurfaceRole.card => null,
            _ => [
              BoxShadow(
                color: tokens.shadowColor,
                blurRadius: 14,
                spreadRadius: -4,
                offset: const Offset(0, 5),
              ),
            ],
          };
    return BoxDecoration(
      color: fill,
      gradient: wash,
      borderRadius: this.radius(tokens, role, radius),
      border: borderColor == null
          ? frame(tokens, role)
          : Border.all(color: borderColor, width: tokens.hairlineWidth),
      boxShadow: shadows,
    );
  }

  /// Translucent iOS-like frosted blur + directional Fresnel rim on glass chrome,
  /// and lightweight specular rim + lens highlight on liquid cards.
  Widget adorn(AppTokens tokens, AppSurfaceRole role, Widget child) {
    if (_compact(role)) {
      return child;
    }
    if (style == AppStyle.liquidGlass) {
      final resolvedRadius = radius(tokens, role);
      final isOverlay =
          role == AppSurfaceRole.nav ||
          role == AppSurfaceRole.sheet ||
          role == AppSurfaceRole.menu;
      final framed = CustomPaint(
        foregroundPainter: _LiquidGlassRimPainter(
          radius: resolvedRadius,
          accent: tokens.accent,
          intense: isOverlay,
        ),
        child: child,
      );
      if (isOverlay) {
        return RepaintBoundary(
          child: ClipRRect(
            borderRadius: resolvedRadius,
            child: BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: 12, sigmaY: 12),
              child: framed,
            ),
          ),
        );
      }
      return ClipRRect(borderRadius: resolvedRadius, child: framed);
    }
    if (style != AppStyle.aurora) {
      return child;
    }
    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        borderRadius: radius(tokens, role),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x0DFFFFFF), Color(0x00FFFFFF)],
          stops: [0, .14],
        ),
      ),
      child: child,
    );
  }

  BoxDecoration tabDecoration(AppTokens tokens) {
    if (style == AppStyle.liquidGlass) {
      return BoxDecoration(
        color: Color.alphaBlend(
          tokens.accent.withValues(alpha: .16),
          tokens.cardSurface.withValues(alpha: .82),
        ),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[
            Colors.white.withValues(alpha: .28),
            Colors.white.withValues(alpha: .04),
            tokens.accent.withValues(alpha: .14),
          ],
          stops: const [0, .5, 1],
        ),
        borderRadius: radius(tokens, AppSurfaceRole.pill),
        border: Border.all(
          color: Colors.white.withValues(alpha: .36),
          width: .9,
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: tokens.accent.withValues(alpha: .16),
            blurRadius: 10,
            spreadRadius: -2,
            offset: const Offset(0, 2),
          ),
        ],
      );
    }
    return decoration(
      tokens,
      AppSurfaceRole.pill,
      selected: true,
      elevated: false,
    );
  }
}

class _LiquidGlassRimPainter extends CustomPainter {
  const _LiquidGlassRimPainter({
    required this.radius,
    required this.accent,
    required this.intense,
  });

  final BorderRadius radius;
  final Color accent;
  final bool intense;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    final rrect = radius.toRRect(rect);

    // Subtle convex top-edge lens sheen.
    final sheenPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: <Color>[
          Colors.white.withValues(alpha: intense ? .18 : .10),
          Colors.transparent,
        ],
        stops: const [0.0, 0.30],
      ).createShader(rect);
    canvas.drawRRect(rrect, sheenPaint);

    // Directional Fresnel specular edge highlight.
    final rimRect = rect.deflate(.55);
    final rimRRect = radius.toRRect(rimRect);
    final rimPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = intense ? 1.1 : .9
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: <Color>[
          Colors.white.withValues(alpha: intense ? .60 : .38),
          Colors.white.withValues(alpha: .07),
          accent.withValues(alpha: intense ? .32 : .18),
          Colors.white.withValues(alpha: intense ? .30 : .16),
        ],
        stops: const [0.0, 0.36, 0.72, 1.0],
      ).createShader(rect);
    canvas.drawRRect(rimRRect, rimPaint);
  }

  @override
  bool shouldRepaint(_LiquidGlassRimPainter oldDelegate) =>
      radius != oldDelegate.radius ||
      accent != oldDelegate.accent ||
      intense != oldDelegate.intense;
}
