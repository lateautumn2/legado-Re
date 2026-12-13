import 'package:core_domain/core_domain.dart';
import 'package:design_system/src/theme/app_style_palette.dart';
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
    AppStyle.material => const AppComponentStyle._(
      AppStyle.material,
      56,
      14,
      6,
      Icons.radio_button_checked,
      Icons.arrow_forward_rounded,
      false,
      16,
    ),
    AppStyle.aurora => const AppComponentStyle._(
      AppStyle.aurora,
      52,
      12,
      10,
      Icons.auto_awesome_rounded,
      Icons.arrow_forward_ios_rounded,
      false,
      18,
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
    AppStyle.floating => const AppComponentStyle._(
      AppStyle.floating,
      54,
      14,
      12,
      Icons.adjust_rounded,
      Icons.north_east_rounded,
      false,
      22,
    ),
    AppStyle.geometric => const AppComponentStyle._(
      AppStyle.geometric,
      48,
      12,
      6,
      Icons.stop_rounded,
      Icons.arrow_right_rounded,
      false,
      16,
    ),
    AppStyle.daylight => const AppComponentStyle._(
      AppStyle.daylight,
      50,
      12,
      0,
      Icons.done_all_rounded,
      Icons.chevron_right_rounded,
      false,
      18,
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

  /// Only editorial columns and white indexes need rules between rows.
  /// Group dividers, active tabs and page furniture are independent decisions.
  bool get ruled => style == AppStyle.editorial || style == AppStyle.daylight;
  bool get underlinedTabs => ruled || style == AppStyle.classic;
  bool get separateRows => style == AppStyle.floating;
  bool get containedIcons => switch (style) {
    AppStyle.liquidGlass || AppStyle.aurora || AppStyle.classic => true,
    _ => false,
  };
  double get pageGutter => sheetInset;
  double get cardGap => switch (style) {
    AppStyle.floating => 18,
    AppStyle.geometric => 8,
    AppStyle.aurora || AppStyle.liquidGlass => 14,
    _ => 12,
  };

  Color selectionFill(AppTokens tokens) {
    if (style == AppStyle.material) {
      return materialStyleColors.secondaryContainer;
    }
    final tint = switch (style) {
      AppStyle.floating => .18,
      AppStyle.aurora || AppStyle.liquidGlass => .15,
      AppStyle.geometric => .16,
      AppStyle.editorial => .13,
      _ => .095,
    };
    return Color.alphaBlend(
      tokens.accent.withValues(alpha: tint),
      tokens.cardSurface,
    );
  }

  Color selectionInk(AppTokens tokens) => style == AppStyle.material
      ? materialStyleColors.onSecondaryContainer
      : tokens.accent;

  BorderRadius radius(
    AppTokens tokens,
    AppSurfaceRole role, [
    double? override,
  ]) {
    if (override != null) return BorderRadius.circular(override);
    final base = switch (role) {
      AppSurfaceRole.pill || AppSurfaceRole.input => tokens.radiusPill,
      AppSurfaceRole.row => tokens.radiusCard.clamp(0.0, 16.0),
      AppSurfaceRole.sheet when style == AppStyle.material => 28.0,
      AppSurfaceRole.sheet when style == AppStyle.classic => tokens.radiusDock,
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
      AppStyle.liquidGlass => BorderSide(
        color: tokens.accent.withValues(alpha: .22),
        width: tokens.hairlineWidth,
      ),
      AppStyle.classic => BorderSide(
        color: tokens.hairlineBorder,
        width: tokens.hairlineWidth,
      ),
      _ => BorderSide.none,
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
    final fill =
        color ??
        (selected
            ? selectionFill(tokens)
            : switch (role) {
                AppSurfaceRole.row when !separateRows => Colors.transparent,
                AppSurfaceRole.input ||
                AppSurfaceRole.pill ||
                AppSurfaceRole.row => tokens.cardSurfaceSubtle,
                AppSurfaceRole.menu when style == AppStyle.material =>
                  materialStyleColors.surfaceContainer,
                _ => tokens.cardSurface,
              });
    // Never put the glass sheen, Arc wash or ambient shadow on nested controls.
    final wash = compact || selected || color != null
        ? null
        : switch (style) {
            AppStyle.liquidGlass => tokens.surfaceGradient,
            AppStyle.aurora => LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                tokens.surfaceHighlight ?? fill,
                fill,
                Color.alphaBlend(tokens.accent.withValues(alpha: .08), fill),
              ],
            ),
            _ => null,
          };
    final shadow = !elevated || compact
        ? null
        : switch (style) {
            AppStyle.floating => BoxShadow(
              color: tokens.shadowColor,
              blurRadius: 22,
              spreadRadius: -5,
              offset: const Offset(0, 10),
            ),
            AppStyle.material ||
            AppStyle.editorial ||
            AppStyle.geometric when role == AppSurfaceRole.card => null,
            _ => BoxShadow(
              color: tokens.shadowColor,
              blurRadius: 14,
              spreadRadius: -4,
              offset: const Offset(0, 5),
            ),
          };
    return BoxDecoration(
      color: fill,
      gradient: wash,
      borderRadius: this.radius(tokens, role, radius),
      border: borderColor == null
          ? frame(tokens, role)
          : Border.all(color: borderColor, width: tokens.hairlineWidth),
      boxShadow: shadow == null ? null : [shadow],
    );
  }

  /// A single narrow reflection on floating glass, never on individual rows.
  Widget adorn(AppTokens tokens, AppSurfaceRole role, Widget child) {
    if (style != AppStyle.liquidGlass ||
        _compact(role) ||
        role == AppSurfaceRole.card) {
      return child;
    }
    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        borderRadius: radius(tokens, role),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x12FFFFFF), Color(0x00FFFFFF)],
          stops: [0, .16],
        ),
      ),
      child: child,
    );
  }

  BoxDecoration tabDecoration(AppTokens tokens) =>
      decoration(tokens, AppSurfaceRole.pill, selected: true, elevated: false);
}
