import 'package:core_domain/core_domain.dart';
import 'package:design_system/src/tokens/app_tokens.dart';
import 'package:material_ui/material_ui.dart';

class AppTheme {
  const AppTheme._();

  static const PageTransitionsTheme reducedMotionTransitions =
      PageTransitionsTheme(
        builders: {
          TargetPlatform.android: _InstantPageTransitions(),
          TargetPlatform.iOS: _InstantPageTransitions(),
          TargetPlatform.fuchsia: _InstantPageTransitions(),
          TargetPlatform.linux: _InstantPageTransitions(),
          TargetPlatform.macOS: _InstantPageTransitions(),
          TargetPlatform.windows: _InstantPageTransitions(),
        },
      );

  static final PageTransitionsTheme _pageTransitions = PageTransitionsTheme(
    builders: {
      ...const PageTransitionsTheme().builders,
      TargetPlatform.fuchsia: const _LegadoDesktopPageTransitions(),
      TargetPlatform.linux: const _LegadoDesktopPageTransitions(),
      TargetPlatform.macOS: const _LegadoDesktopPageTransitions(),
      TargetPlatform.windows: const _LegadoDesktopPageTransitions(),
    },
  );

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
    final isDark =
        preset == ThemePreset.inkDark ||
        (preset == ThemePreset.system && platformBrightness == Brightness.dark);
    final tokens = resolveTokens(
      preset,
      accent,
      platformBrightness: platformBrightness,
    );
    final brightness = isDark ? Brightness.dark : Brightness.light;

    final accentSurface = Color.alphaBlend(
      tokens.accentSoft,
      tokens.cardSurface,
    );
    final colorScheme = ColorScheme(
      brightness: brightness,
      primary: tokens.accent,
      onPrimary: isDark ? const Color(0xFF0D0E10) : Colors.white,
      primaryContainer: accentSurface,
      onPrimaryContainer: tokens.accent,
      secondary: tokens.inkSecondary,
      onSecondary: tokens.cardSurface,
      secondaryContainer: tokens.cardSurfaceSubtle,
      onSecondaryContainer: tokens.inkPrimary,
      error: isDark ? const Color(0xFFF0A39D) : const Color(0xFFA63028),
      onError: isDark ? const Color(0xFF2A1412) : Colors.white,
      surface: tokens.cardSurface,
      onSurface: tokens.inkPrimary,
      onSurfaceVariant: tokens.inkSecondary,
      surfaceContainerLowest: tokens.cardSurface,
      surfaceContainerLow: tokens.cardSurfaceSubtle,
      surfaceContainer: tokens.cardSurfaceSubtle,
      surfaceContainerHigh: accentSurface,
      surfaceContainerHighest: accentSurface,
      outline: tokens.inkMuted,
      outlineVariant: tokens.hairlineBorder,
      surfaceTint: tokens.accent,
    );

    return ThemeData(
      useMaterial3: true,
      pageTransitionsTheme: _pageTransitions,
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
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: tokens.cardSurface,
        contentTextStyle: TextStyle(
          color: tokens.inkPrimary,
          fontSize: 13,
          fontWeight: FontWeight.w500,
        ),
        actionTextColor: tokens.accent,
        disabledActionTextColor: tokens.inkMuted,
        closeIconColor: tokens.inkSecondary,
        elevation: 4,
        insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(tokens.radiusPill),
          side: BorderSide(
            color: tokens.hairlineBorder,
            width: tokens.hairlineWidth,
          ),
        ),
      ),
      tooltipTheme: TooltipThemeData(
        textStyle: TextStyle(
          color: tokens.inkPrimary,
          fontSize: 12,
          fontWeight: FontWeight.w500,
        ),
        decoration: BoxDecoration(
          color: tokens.cardSurface,
          borderRadius: BorderRadius.circular(tokens.radiusPill),
          border: Border.all(
            color: tokens.hairlineBorder,
            width: tokens.hairlineWidth,
          ),
          boxShadow: [
            BoxShadow(
              color: tokens.shadowColor,
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        margin: const EdgeInsets.symmetric(horizontal: 12),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: tokens.cardSurface,
        surfaceTintColor: Colors.transparent,
        shadowColor: tokens.shadowColor,
        elevation: 6,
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
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: tokens.accent,
        selectionColor: tokens.accent.withValues(alpha: 0.28),
        selectionHandleColor: tokens.accent,
      ),
      inputDecorationTheme: InputDecorationThemeData(
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(tokens.radiusPill),
        ),
        hintStyle: TextStyle(color: tokens.inkMuted),
        labelStyle: TextStyle(color: tokens.inkSecondary),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          side: BorderSide(color: tokens.hairlineBorder),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(tokens.radiusPill),
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(tokens.radiusPill),
          ),
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: tokens.accent,
        linearTrackColor: tokens.hairlineBorder,
      ),
      iconTheme: IconThemeData(color: tokens.inkPrimary, size: 20),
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
        headlineMedium: TextStyle(
          color: tokens.inkPrimary,
          fontSize: 28,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.45,
          height: 1.22,
        ),
        headlineSmall: TextStyle(
          color: tokens.inkPrimary,
          fontSize: 22,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.3,
        ),
        titleLarge: TextStyle(
          color: tokens.inkPrimary,
          fontSize: 22,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.25,
          height: 1.28,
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
        bodySmall: TextStyle(color: tokens.inkMuted, fontSize: 12, height: 1.4),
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

class _InstantPageTransitions extends PageTransitionsBuilder {
  const _InstantPageTransitions();

  @override
  Duration get transitionDuration => Duration.zero;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => child;
}

class _LegadoDesktopPageTransitions extends PageTransitionsBuilder {
  const _LegadoDesktopPageTransitions();

  @override
  Duration get transitionDuration => const Duration(milliseconds: 240);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 185);

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final progress = animation.drive(CurveTween(curve: Curves.easeOutCubic));
    return ClipRect(
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.045),
          end: Offset.zero,
        ).animate(progress),
        child: ColoredBox(
          color: Theme.of(context).scaffoldBackgroundColor,
          child: child,
        ),
      ),
    );
  }
}
