import 'package:core_domain/core_domain.dart';
import 'package:design_system/src/tokens/app_tokens.dart';
import 'package:design_system/src/tokens/reader_tokens.dart';
import 'package:material_ui/material_ui.dart';

// One restrained seed; use the same generated roles for stock Material widgets
// and Re's custom controls. Do not generate a palette per row or preview.
final materialStyleColors = ColorScheme.fromSeed(
  seedColor: const Color(0xFF376759),
);

/// Named finishes are shared by the live preview and the app. Reading paper
/// and the user's custom accent remain untouched when a finish is applied.
AppTokens stylePalette(AppStyle style) {
  final dark = style.isDark ?? false;
  final base = dark
      ? AppTokens.inkDark(AccentPreset.slateTeal)
      : AppTokens.paperLight(AccentPreset.slateTeal);

  AppTokens finish({
    required int canvas,
    required int card,
    required int subtle,
    required int border,
    required int primary,
    required int secondary,
    required int muted,
    required int accent,
    required double radius,
    required double pill,
    int? highlight,
    double stroke = .8,
    int? shadow,
  }) => base.copyWith(
    appStyle: style,
    canvasBg: Color(canvas),
    cardSurface: Color(card),
    cardSurfaceSubtle: Color(subtle),
    surfaceHighlight: highlight == null ? null : Color(highlight),
    hairlineBorder: Color(border),
    inkPrimary: Color(primary),
    inkSecondary: Color(secondary),
    inkMuted: Color(muted),
    accent: Color(accent),
    accentSoft: Color(accent).withValues(alpha: dark ? .13 : .09),
    radiusCard: radius,
    radiusDock: radius + 6,
    radiusPill: pill,
    hairlineWidth: stroke,
    shadowColor: shadow == null ? base.shadowColor : Color(shadow),
    pageCurl: ReaderPageCurlTokens(
      pageBgOpaque: Color(canvas),
      backBase: Color(card),
      backFold: Color.lerp(Color(card), Color(primary), dark ? .14 : .09)!,
      creaseHighlight: Color(primary).withValues(alpha: dark ? .22 : .36),
      shadowCast: Colors.black.withValues(alpha: dark ? .62 : .25),
      shadowInner: Colors.black.withValues(alpha: dark ? .35 : .11),
    ),
  );

  final md = materialStyleColors;
  return switch (style) {
    AppStyle.liquidGlass => finish(
      canvas: 0xFF0F1726,
      card: 0xFF1D293E,
      subtle: 0xFF27364D,
      border: 0xFF485C74,
      primary: 0xFFF4F8FF,
      secondary: 0xFFBDCEE5,
      muted: 0xFFA7B9D3,
      accent: 0xFFA2D7FE,
      radius: 22,
      pill: 24,
      shadow: 0x44030C18,
      highlight: 0xFF2B3C56,
    ),
    AppStyle.material => finish(
      canvas: md.surface.toARGB32(),
      card: md.surfaceContainerLow.toARGB32(),
      subtle: md.surfaceContainerHigh.toARGB32(),
      border: md.outlineVariant.toARGB32(),
      primary: md.onSurface.toARGB32(),
      secondary: md.onSurfaceVariant.toARGB32(),
      muted: md.onSurfaceVariant.toARGB32(),
      accent: md.primary.toARGB32(),
      radius: 20,
      pill: 24,
      shadow: 0x160F2922,
    ),
    AppStyle.aurora => finish(
      canvas: 0xFF201E2E,
      card: 0xFF2D2A40,
      subtle: 0xFF3A354D,
      border: 0xFF554E69,
      primary: 0xFFFBF6FE,
      secondary: 0xFFCEC4DB,
      muted: 0xFFB8ADC9,
      accent: 0xFFFFBFAB,
      radius: 24,
      pill: 22,
      shadow: 0x38171229,
      highlight: 0xFF403755,
    ),
    AppStyle.editorial => finish(
      canvas: 0xFF1C1B18,
      card: 0xFF272520,
      subtle: 0xFF343129,
      border: 0xFF514C42,
      primary: 0xFFFBF2E3,
      secondary: 0xFFD5CBB9,
      muted: 0xFFBFB4A1,
      accent: 0xFFEBC482,
      radius: 4,
      pill: 4,
      shadow: 0x300F0D06,
    ),
    AppStyle.floating => finish(
      canvas: 0xFF101A23,
      card: 0xFF20313F,
      subtle: 0xFF2A4051,
      border: 0xFF405E70,
      primary: 0xFFF2F9FF,
      secondary: 0xFFC5DBE6,
      muted: 0xFFADC7D4,
      accent: 0xFF91DAED,
      radius: 18,
      pill: 14,
      shadow: 0x69060910,
    ),
    AppStyle.geometric => finish(
      canvas: 0xFF111215,
      card: 0xFF1E2024,
      subtle: 0xFF292C31,
      border: 0xFF464950,
      primary: 0xFFF9FAFC,
      secondary: 0xFFC5C9CE,
      muted: 0xFFA4AAB3,
      accent: 0xFFFF806D,
      radius: 4,
      pill: 4,
      shadow: 0x30010101,
    ),
    AppStyle.daylight => finish(
      canvas: 0xFFF6F8FC,
      card: 0xFFFFFFFF,
      subtle: 0xFFEDF2F9,
      border: 0xFFDCE3ED,
      primary: 0xFF141E30,
      secondary: 0xFF455269,
      muted: 0xFF52637B,
      accent: 0xFF1955B4,
      radius: 12,
      pill: 9,
      shadow: 0x10152A59,
    ),
    AppStyle.classic => throw ArgumentError('Classic uses the reader palette'),
  };
}
