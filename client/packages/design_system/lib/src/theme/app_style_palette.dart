import 'package:core_domain/core_domain.dart';
import 'package:design_system/src/tokens/app_tokens.dart';
import 'package:design_system/src/tokens/reader_tokens.dart';
import 'package:material_ui/material_ui.dart';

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

  return switch (style) {
    AppStyle.liquidGlass => finish(
      canvas: 0xFF070B12,
      card: 0xFF141C28,
      subtle: 0xFF1D2738,
      border: 0xFF4C5E78,
      primary: 0xFFF5F8FF,
      secondary: 0xFFC8D5E8,
      muted: 0xFFA7B8D0,
      accent: 0xFF66D4FF,
      radius: 22,
      pill: 24,
      stroke: .95,
      shadow: 0x5802060D,
      highlight: 0xFF28354A,
    ),
    AppStyle.aurora => finish(
      canvas: 0xFF1C192B,
      card: 0xFF29253D,
      subtle: 0xFF36314D,
      border: 0xFF564F6C,
      primary: 0xFFFBF6FE,
      secondary: 0xFFD1C7DE,
      muted: 0xFFBCB0CD,
      accent: 0xFFFFC2AE,
      radius: 24,
      pill: 22,
      stroke: .85,
      shadow: 0x5A100B20,
      highlight: 0xFF3E3656,
    ),
    AppStyle.editorial => finish(
      canvas: 0xFF191714,
      card: 0xFF24211C,
      subtle: 0xFF312D26,
      border: 0xFF524C41,
      primary: 0xFFFBF2E3,
      secondary: 0xFFD7CDBB,
      muted: 0xFFC1B6A3,
      accent: 0xFFEECA86,
      radius: 4,
      pill: 4,
      stroke: .75,
      shadow: 0x2C0D0B05,
    ),
    AppStyle.classic => throw ArgumentError('Classic uses the reader palette'),
  };
}
