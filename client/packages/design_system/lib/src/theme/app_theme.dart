import 'package:core_domain/core_domain.dart';
import 'package:design_system/src/theme/app_component_style.dart';
import 'package:design_system/src/theme/app_motion.dart';
import 'package:design_system/src/theme/app_style_palette.dart';
import 'package:design_system/src/tokens/app_tokens.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:material_ui/material_ui.dart';

class AppTheme {
  const AppTheme._();

  static SystemUiOverlayStyle systemOverlayStyleFor(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    return SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarDividerColor: Colors.transparent,
      statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
      statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
      systemNavigationBarIconBrightness:
          isDark ? Brightness.light : Brightness.dark,
      systemStatusBarContrastEnforced: false,
      systemNavigationBarContrastEnforced: false,
    );
  }

  static SystemUiOverlayStyle systemOverlayStyleForBackground(Color color) =>
      systemOverlayStyleFor(ThemeData.estimateBrightnessForColor(color));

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

  static final PageTransitionsTheme _pageTransitions =
      AppMotion.pageTransitions;

  static AppTokens resolveTokens(
    ThemePreset preset,
    AccentPreset accent, {
    int? customAccentRgb,
    AppStyle appStyle = AppStyle.classic,
    Brightness? platformBrightness,
  }) {
    final dark =
        appStyle.isDark ??
        (preset == ThemePreset.inkDark ||
            (preset == ThemePreset.system &&
                platformBrightness == Brightness.dark));
    if (appStyle != AppStyle.classic) return stylePalette(appStyle);
    final tokens = switch (preset) {
      ThemePreset.system =>
        dark ? AppTokens.inkDark(accent) : AppTokens.paperLight(accent),
      ThemePreset.paperLight => AppTokens.paperLight(accent),
      ThemePreset.warmPaper => AppTokens.warmPaper(accent),
      ThemePreset.inkDark => AppTokens.inkDark(accent),
    };
    if (customAccentRgb == null) return tokens;
    final color = readableAccent(
      Color(0xff000000 | customAccentRgb),
      tokens.canvasBg,
    );
    return tokens.copyWith(
      accent: color,
      accentSoft: color.withValues(alpha: tokens.accentSoft.a),
    );
  }

  // Preserve hue and adjust lightness only for low contrast.
  static Color readableAccent(Color color, Color background) {
    final surface = background.computeLuminance();
    final dark = surface < .18;
    bool readable(Color candidate) {
      final ink = candidate.computeLuminance();
      return dark
          ? (ink + .05) >= 4.5 * (surface + .05)
          : (surface + .05) >= 4.5 * (ink + .05);
    }

    if (readable(color)) return color;
    final hsl = HSLColor.fromColor(color);
    var good = dark ? 1.0 : 0.0;
    var bad = hsl.lightness;
    for (var i = 0; i < 10; i++) {
      final middle = (good + bad) / 2;
      if (readable(hsl.withLightness(middle).toColor())) {
        good = middle;
      } else {
        bad = middle;
      }
    }
    return hsl.withLightness(good).toColor();
  }

  static ThemeData build(
    ThemePreset preset,
    AccentPreset accent, {
    int? customAccentRgb,
    AppStyle appStyle = AppStyle.classic,
    Brightness? platformBrightness,
  }) {
    final isDark =
        appStyle.isDark ??
        (preset == ThemePreset.inkDark ||
            (preset == ThemePreset.system &&
                platformBrightness == Brightness.dark));
    final tokens = resolveTokens(
      preset,
      accent,
      customAccentRgb: customAccentRgb,
      appStyle: appStyle,
      platformBrightness: platformBrightness,
    );
    final brightness = isDark ? Brightness.dark : Brightness.light;
    final finish = AppComponentStyle.forStyle(appStyle);
    final controlRadius = finish.radius(tokens, AppSurfaceRole.pill);
    final cardShape = shapeFor(finish, tokens, AppSurfaceRole.card);
    final sheetShape = shapeFor(finish, tokens, AppSurfaceRole.sheet);
    final controlShape = RoundedRectangleBorder(borderRadius: controlRadius);
    final inputShape = OutlineInputBorder(
      borderRadius: finish.radius(tokens, AppSurfaceRole.input),
      borderSide: BorderSide.none,
    );
    final titleTracking = switch (appStyle) {
      AppStyle.editorial => 1.2,
      AppStyle.liquidGlass => .4,
      _ => 0.0,
    };

    final accentSurface = finish.selectionFill(tokens);
    final colorScheme = ColorScheme(
      brightness: brightness,
      primary: tokens.accent,
      onPrimary: isDark ? const Color(0xFF0D0E10) : Colors.white,
      primaryContainer: accentSurface,
      onPrimaryContainer: finish.selectionInk(tokens),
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

    final headingFont = appStyle == AppStyle.editorial ? 'serif' : null;
    const headingWeight = FontWeight.w600;
    return ThemeData(
      useMaterial3: true,
      pageTransitionsTheme: _pageTransitions,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: tokens.canvasBg,
      dividerColor: tokens.hairlineBorder,
      // Shader-free feedback is consistent on mobile and desktop renderers.
      splashFactory: InkRipple.splashFactory,
      splashColor: tokens.accent.withValues(alpha: .18),
      highlightColor: tokens.accent.withValues(alpha: .09),
      hoverColor: tokens.accent.withValues(alpha: .055),
      focusColor: tokens.accent.withValues(alpha: .12),
      cardTheme: CardThemeData(
        color: tokens.cardSurface,
        elevation: appStyle == AppStyle.aurora ? 4 : 0,
        surfaceTintColor: Colors.transparent,
        shape: cardShape,
      ),
      listTileTheme: ListTileThemeData(
        dense: false,
        minTileHeight: finish.rowHeight,
        contentPadding: EdgeInsets.symmetric(horizontal: finish.rowGutter),
        shape: RoundedRectangleBorder(
          borderRadius: finish.radius(tokens, AppSurfaceRole.row),
        ),
        selectedTileColor: accentSurface,
        selectedColor: finish.selectionInk(tokens),
        tileColor: finish.separateRows ? tokens.cardSurfaceSubtle : null,
        titleTextStyle: TextStyle(
          fontFamily: headingFont,
          color: tokens.inkPrimary,
          fontSize: 14,
          fontWeight: headingWeight,
        ),
        iconColor: tokens.inkSecondary,
      ),
      popupMenuTheme: PopupMenuThemeData(
        shape: shapeFor(finish, tokens, AppSurfaceRole.menu),
        color: tokens.cardSurface,
        surfaceTintColor: Colors.transparent,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: tokens.cardSurface,
        shape: sheetShape,
        surfaceTintColor: Colors.transparent,
      ),
      chipTheme: ChipThemeData(
        shape: controlShape,
        side: BorderSide.none,
        backgroundColor: tokens.cardSurfaceSubtle,
        selectedColor: accentSurface,
        showCheckmark: true,
        padding: EdgeInsets.symmetric(horizontal: finish.optionGap + 3),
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
          borderRadius: controlRadius,
          side: finish.frameSide(tokens, AppSurfaceRole.menu),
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
          borderRadius: controlRadius,
          border: finish.frame(tokens, AppSurfaceRole.menu),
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
        elevation: appStyle == AppStyle.aurora
            ? 14
            : finish.ruled
            ? 0
            : 6,
        shape: appStyle == AppStyle.classic ? cardShape : sheetShape,
        insetPadding: EdgeInsets.symmetric(
          horizontal: finish.sheetInset + 6,
          vertical: 20,
        ),
        titleTextStyle: TextStyle(
          color: tokens.inkPrimary,
          fontFamily: headingFont,
          fontWeight: headingWeight,
          fontSize: 20,
          letterSpacing: titleTracking,
        ),
        contentTextStyle: TextStyle(
          color: tokens.inkSecondary,
          fontSize: 14,
          height: 1.45,
        ),
        barrierColor: Colors.black.withValues(
          alpha: appStyle == AppStyle.aurora ? .54 : .40,
        ),
      ),
      appBarTheme: AppBarTheme(
        titleTextStyle: TextStyle(
          color: tokens.inkPrimary,
          fontFamily: headingFont,
          fontSize: 19,
          fontWeight: headingWeight,
          letterSpacing: titleTracking,
        ),
        systemOverlayStyle: systemOverlayStyleFor(brightness),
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
        border: inputShape,
        enabledBorder: inputShape,
        focusedBorder: inputShape.copyWith(
          borderSide: BorderSide(color: tokens.accent, width: 1.5),
        ),
        filled: true,
        fillColor: tokens.cardSurfaceSubtle,
        hintStyle: TextStyle(color: tokens.inkMuted),
        labelStyle: TextStyle(color: tokens.inkSecondary),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          side: BorderSide(color: tokens.hairlineBorder),
          shape: controlShape,
          textStyle: TextStyle(
            fontFamily: headingFont,
            fontWeight: headingWeight,
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: controlShape,
          elevation: appStyle == AppStyle.aurora ? 4 : 0,
          textStyle: TextStyle(
            fontFamily: headingFont,
            fontWeight: headingWeight,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(shape: controlShape),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: tokens.accent,
        linearTrackColor: tokens.hairlineBorder,
        linearMinHeight: switch (appStyle) {
          AppStyle.aurora => 8,
          AppStyle.editorial => 3,
          _ => 5,
        },
        borderRadius:
            appStyle == AppStyle.editorial ? BorderRadius.zero : controlRadius,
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
              trackOutlineColor: WidgetStatePropertyAll<Color>(
                tokens.hairlineBorder,
              ),
              trackOutlineWidth: WidgetStatePropertyAll<double>(
                tokens.hairlineWidth,
              ),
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
          fontFamily: headingFont,
          color: tokens.inkPrimary,
          fontSize: AppMetrics.pageTitle,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.45,
          height: 1.22,
        ),
        headlineSmall: TextStyle(
          fontFamily: headingFont,
          color: tokens.inkPrimary,
          fontSize: AppMetrics.sectionTitle,
          fontWeight: headingWeight,
          letterSpacing: -0.3,
        ),
        titleLarge: TextStyle(
          fontFamily: headingFont,
          color: tokens.inkPrimary,
          fontSize: AppMetrics.sectionTitle,
          fontWeight: headingWeight,
          letterSpacing: -0.25,
          height: 1.28,
        ),
        titleMedium: TextStyle(
          fontFamily: headingFont,
          color: tokens.inkPrimary,
          fontSize: AppMetrics.groupTitle,
          fontWeight: headingWeight,
          letterSpacing: -0.1,
        ),
        titleSmall: TextStyle(
          color: tokens.inkPrimary,
          fontSize: 14,
          fontWeight: headingWeight,
          fontFamily: headingFont,
        ),
        bodyMedium: TextStyle(
          color: tokens.inkSecondary,
          fontSize: AppMetrics.body,
          height: 1.5,
        ),
        bodySmall: TextStyle(
          color: tokens.inkMuted,
          fontSize: AppMetrics.caption,
          height: 1.4,
        ),
        labelMedium: TextStyle(
          color: tokens.inkSecondary,
          fontSize: AppMetrics.caption,
          fontWeight: FontWeight.w500,
        ),
      ),
      extensions: <ThemeExtension<dynamic>>[tokens],
    );
  }

  static RoundedRectangleBorder shapeFor(
    AppComponentStyle finish,
    AppTokens tokens,
    AppSurfaceRole role,
  ) => RoundedRectangleBorder(
    borderRadius: finish.radius(tokens, role),
    side: finish.frameSide(tokens, role),
  );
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
