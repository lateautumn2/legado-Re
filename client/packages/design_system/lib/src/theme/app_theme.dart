import 'package:core_domain/core_domain.dart';
import 'package:design_system/src/tokens/app_tokens.dart';
import 'package:material_ui/material_ui.dart';

class AppTheme {
  const AppTheme._();

  static AppTokens resolveTokens(
    ThemePreset preset,
    AccentPreset accent, {
    Brightness? platformBrightness,
  }) {
    switch (preset) {
      case ThemePreset.system:
        return platformBrightness == Brightness.dark
            ? AppTokens.inkDark(accent)
            : AppTokens.paperLight(accent);
      case ThemePreset.paperLight:
        return AppTokens.paperLight(accent);
      case ThemePreset.warmPaper:
        return AppTokens.warmPaper(accent);
      case ThemePreset.inkDark:
        return AppTokens.inkDark(accent);
    }
  }

  static ThemeData build(
    ThemePreset preset,
    AccentPreset accent, {
    Brightness? platformBrightness,
  }) {
    final isDark = preset == ThemePreset.inkDark ||
        (preset == ThemePreset.system && platformBrightness == Brightness.dark);
    final tokens = resolveTokens(
      preset,
      accent,
      platformBrightness: platformBrightness,
    );
    final brightness = isDark ? Brightness.dark : Brightness.light;

    final colorScheme = ColorScheme(
      brightness: brightness,
      primary: tokens.accent,
      onPrimary: isDark ? const Color(0xFF0D0E10) : Colors.white,
      secondary: tokens.inkSecondary,
      onSecondary: tokens.cardSurface,
      error: isDark ? const Color(0xFFE57373) : const Color(0xFFB91C1C),
      onError: Colors.white,
      surface: tokens.cardSurface,
      onSurface: tokens.inkPrimary,
      outline: tokens.hairlineBorder,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: tokens.canvasBg,
      dividerColor: tokens.hairlineBorder,
      splashFactory: InkSparkle.splashFactory,
      cardTheme: CardThemeData(
        color: tokens.cardSurface,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(tokens.radiusCard),
          side: BorderSide(
            color: tokens.hairlineBorder,
            width: tokens.hairlineWidth,
          ),
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: tokens.inkPrimary,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      iconTheme: IconThemeData(
        color: tokens.inkPrimary,
        size: 20,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return isDark ? const Color(0xFF0D0E10) : Colors.white;
          }
          return tokens.inkMuted;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return tokens.accent;
          }
          return tokens.cardSurfaceSubtle;
        }),
        trackOutlineColor: WidgetStatePropertyAll<Color>(tokens.hairlineBorder),
        trackOutlineWidth: WidgetStatePropertyAll<double>(tokens.hairlineWidth),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: tokens.accent,
        inactiveTrackColor: tokens.hairlineBorder,
        thumbColor: tokens.accent,
        trackHeight: 2.0,
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6.5),
      ),
      textTheme: TextTheme(
        headlineSmall: TextStyle(
          color: tokens.inkPrimary,
          fontSize: 22,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.3,
        ),
        titleMedium: TextStyle(
          color: tokens.inkPrimary,
          fontSize: 16,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.1,
        ),
        titleSmall: TextStyle(
          color: tokens.inkPrimary,
          fontSize: 14,
          fontWeight: FontWeight.w500,
        ),
        bodyMedium: TextStyle(
          color: tokens.inkSecondary,
          fontSize: 14,
          height: 1.5,
        ),
        bodySmall: TextStyle(
          color: tokens.inkMuted,
          fontSize: 12,
          height: 1.4,
        ),
        labelMedium: TextStyle(
          color: tokens.inkSecondary,
          fontSize: 12,
          fontWeight: FontWeight.w500,
        ),
      ),
      extensions: <ThemeExtension<dynamic>>[tokens],
    );
  }
}
