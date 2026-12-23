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
    final isDark = ThemeData.estimateBrightnessForColor(tokens.canvasBg) ==
        Brightness.dark;
    final fill = isLiquid && !compact && !selected && color == null
        ? baseFill.withValues(
            alpha: isFloatingOverlay
                ? (isDark ? .44 : .36)
                : (isDark ? .32 : .40),
          )
        : baseFill;
    // Keep a single subtle directional tint on liquid glass instead of
    // triple-stacking opaque fill + white wash + top sheen.
    final wash = compact || selected || color != null
        ? null
        : switch (style) {
            AppStyle.liquidGlass => LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: isFloatingOverlay
                  ? <Color>[
                      Colors.white.withValues(alpha: isDark ? .12 : .24),
                      Colors.white.withValues(alpha: isDark ? .02 : .04),
                      tokens.accent.withValues(alpha: isDark ? .08 : .06),
                    ]
                  : <Color>[
                      Colors.white.withValues(alpha: isDark ? .08 : .18),
                      Colors.transparent,
                      tokens.accent.withValues(alpha: isDark ? .05 : .04),
                    ],
              stops: const [0, .48, 1],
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
    // Liquid glass renders its shadow strictly *outside* the glass body via
    // _OuterGlassShadowPainter in adorn() so dark shadow ink never bleeds
    // through translucent cards and makes them look muddy.
    final List<BoxShadow>? shadows = !elevated || compact || isLiquid
        ? null
        : switch (style) {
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
  ///
  /// Pass [borderRadius] and [elevated] to match [decoration] so custom-radius
  /// or flat cards never suffer mismatched outer shadow cutouts.
  Widget adorn(
    AppTokens tokens,
    AppSurfaceRole role,
    Widget child, {
    double? borderRadius,
    bool elevated = true,
  }) {
    if (_compact(role)) {
      return child;
    }
    final resolvedRadius = radius(tokens, role, borderRadius);
    if (style == AppStyle.liquidGlass) {
      final isDark = ThemeData.estimateBrightnessForColor(tokens.canvasBg) ==
          Brightness.dark;
      final isOverlay =
          role == AppSurfaceRole.nav ||
          role == AppSurfaceRole.sheet ||
          role == AppSurfaceRole.menu;
      final rim = CustomPaint(
        foregroundPainter: _LiquidGlassRimPainter(
          radius: resolvedRadius,
          accent: tokens.accent,
          intense: isOverlay,
          isDark: isDark,
        ),
        child: child,
      );
      final shadow = elevated
          ? _OuterGlassShadowPainter(
              radius: resolvedRadius,
              color: tokens.shadowColor.withValues(
                alpha: isOverlay ? (isDark ? .42 : .16) : (isDark ? .30 : .10),
              ),
              blurRadius: isOverlay ? 20 : 14,
              offset: Offset(0, isOverlay ? 9 : 5),
            )
          : null;
      if (isOverlay) {
        // Keep the outer shadow strictly OUTSIDE ClipRRect + BackdropFilter so
        // it actually paints around the glass and never triggers readback artifacts.
        final glassBody = RepaintBoundary(
          child: ClipRRect(
            borderRadius: resolvedRadius,
            child: BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10),
              child: rim,
            ),
          ),
        );
        return shadow == null
            ? glassBody
            : CustomPaint(painter: shadow, child: glassBody);
      }
      return shadow == null ? rim : CustomPaint(painter: shadow, child: rim);
    }
    if (style != AppStyle.aurora) {
      return child;
    }
    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        borderRadius: resolvedRadius,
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
      final isDark = ThemeData.estimateBrightnessForColor(tokens.canvasBg) ==
          Brightness.dark;
      return BoxDecoration(
        color: Color.alphaBlend(
          tokens.accent.withValues(alpha: isDark ? .20 : .12),
          tokens.cardSurface.withValues(alpha: isDark ? .42 : .52),
        ),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[
            Colors.white.withValues(alpha: isDark ? .18 : .34),
            Colors.white.withValues(alpha: .02),
            tokens.accent.withValues(alpha: isDark ? .14 : .08),
          ],
          stops: const [0, .5, 1],
        ),
        borderRadius: radius(tokens, AppSurfaceRole.pill),
        border: Border.all(
          color: Colors.white.withValues(alpha: isDark ? .28 : .68),
          width: .95,
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: tokens.accent.withValues(alpha: isDark ? .20 : .10),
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

class _OuterGlassShadowPainter extends CustomPainter {
  const _OuterGlassShadowPainter({
    required this.radius,
    required this.color,
    required this.blurRadius,
    required this.offset,
  });

  final BorderRadius radius;
  final Color color;
  final double blurRadius;
  final Offset offset;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || color.a == 0) return;
    final rect = Offset.zero & size;
    final rrect = radius.toRRect(rect);
    final pad = blurRadius * 2 + offset.distance + 4;
    final outer = rect.inflate(pad);
    final clip = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(outer)
      ..addRRect(rrect);

    canvas.save();
    canvas.clipPath(clip);
    canvas.drawRRect(
      rrect.shift(offset),
      Paint()
        ..color = color
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, blurRadius * 0.55),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_OuterGlassShadowPainter oldDelegate) =>
      radius != oldDelegate.radius ||
      color != oldDelegate.color ||
      blurRadius != oldDelegate.blurRadius ||
      offset != oldDelegate.offset;
}

class _LiquidGlassRimPainter extends CustomPainter {
  const _LiquidGlassRimPainter({
    required this.radius,
    required this.accent,
    required this.intense,
    required this.isDark,
  });

  final BorderRadius radius;
  final Color accent;
  final bool intense;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    final rimRect = rect.deflate(.55);
    final rimRRect = radius.toRRect(rimRect);

    // Crisp single-pixel specular edge line (avoid washing the glass interior).
    final topAlpha = intense ? (isDark ? .46 : .86) : (isDark ? .30 : .68);
    final midAlpha = isDark ? .05 : .14;
    final accentAlpha = intense ? (isDark ? .30 : .22) : (isDark ? .18 : .14);
    final bottomAlpha = intense ? (isDark ? .26 : .52) : (isDark ? .16 : .34);

    final rimPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = intense ? 1.15 : 1.0
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: <Color>[
          Colors.white.withValues(alpha: topAlpha),
          Colors.white.withValues(alpha: midAlpha),
          accent.withValues(alpha: accentAlpha),
          Colors.white.withValues(alpha: bottomAlpha),
        ],
        stops: const [0.0, 0.34, 0.72, 1.0],
      ).createShader(rect);
    canvas.drawRRect(rimRRect, rimPaint);
  }

  @override
  bool shouldRepaint(_LiquidGlassRimPainter oldDelegate) =>
      radius != oldDelegate.radius ||
      accent != oldDelegate.accent ||
      intense != oldDelegate.intense ||
      isDark != oldDelegate.isDark;
}
