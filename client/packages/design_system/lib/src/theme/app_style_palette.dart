import 'package:core_domain/core_domain.dart';
import 'package:design_system/src/tokens/app_tokens.dart';
import 'package:material_ui/material_ui.dart';

/// Applies only structural/material attributes (radius, stroke, sheen) while
/// preserving every color from [base] so all app styles follow the theme color.
AppTokens applyAppStyleGeometry(AppTokens base, AppStyle style) {
  final isDark = ThemeData.estimateBrightnessForColor(base.canvasBg) ==
      Brightness.dark;
  return switch (style) {
    AppStyle.liquidGlass => base.copyWith(
      appStyle: style,
      surfaceHighlight: Color.lerp(
        base.cardSurface,
        Colors.white,
        isDark ? 0.12 : 0.65,
      ),
      radiusCard: 22,
      radiusDock: 28,
      radiusPill: 24,
      hairlineWidth: 0.95,
    ),
    AppStyle.aurora => base.copyWith(
      appStyle: style,
      surfaceHighlight: Color.lerp(
        base.cardSurface,
        base.accent,
        isDark ? 0.12 : 0.08,
      ),
      radiusCard: 24,
      radiusDock: 30,
      radiusPill: 22,
      hairlineWidth: 0.85,
    ),
    AppStyle.editorial => base.copyWith(
      appStyle: style,
      radiusCard: 4,
      radiusDock: 10,
      radiusPill: 4,
      hairlineWidth: 0.75,
    ),
    AppStyle.classic => base.copyWith(appStyle: style),
  };
}

/// Backward-compatible wrapper returning a styled palette from the default
/// dark/light theme colors without overriding colors.
AppTokens stylePalette(AppStyle style, {AppTokens? base}) {
  final tokens = base ?? AppTokens.paperLight();
  return applyAppStyleGeometry(tokens, style);
}
