import 'dart:ui' show lerpDouble;

import 'package:core_domain/core_domain.dart';
import 'package:design_system/src/tokens/reader_tokens.dart';
import 'package:material_ui/material_ui.dart';

/// Shared dimensions for app chrome. Reader text follows the book settings.
abstract final class AppMetrics {
  static const pageTitle = 28.0;
  static const sectionTitle = 22.0;
  static const groupTitle = 16.0;
  static const body = 15.0;
  static const caption = 12.0;
  static const cardInset = 16.0;
  static const compactRadius = 12.0;
  static const cardRadius = 18.0;
  static const tapTarget = 44.0;
}

@immutable
class AppTokens extends ThemeExtension<AppTokens> {
  const AppTokens({
    this.appStyle = AppStyle.classic,
    this.surfaceHighlight,
    required this.canvasBg,
    required this.cardSurface,
    required this.cardSurfaceSubtle,
    required this.hairlineBorder,
    required this.inkPrimary,
    required this.inkSecondary,
    required this.inkMuted,
    required this.accent,
    required this.accentSoft,
    required this.shadowColor,
    this.hairlineWidth = 0.75,
    this.radiusCard = AppMetrics.cardRadius,
    this.radiusDock = 26.0,
    this.radiusPill = AppMetrics.compactRadius,
    this.highlightPalette = ReaderHighlightPalette.paperLight,
    this.pageCurl = ReaderPageCurlTokens.paperLight,
  });

  final AppStyle appStyle;
  final Color? surfaceHighlight;

  /// A painted highlight rather than a live blur on every scrolling card.
  LinearGradient? get surfaceGradient => surfaceHighlight == null
      ? null
      : LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [surfaceHighlight!, cardSurface, cardSurfaceSubtle],
          stops: const [0, .58, 1],
        );

  final Color canvasBg;
  final Color cardSurface;
  final Color cardSurfaceSubtle;
  final Color hairlineBorder;
  final Color inkPrimary;
  final Color inkSecondary;
  final Color inkMuted;
  final Color accent;
  final Color accentSoft;
  final Color shadowColor;
  final double hairlineWidth;
  final double radiusCard;
  final double radiusDock;
  final double radiusPill;
  final ReaderHighlightPalette highlightPalette;
  final ReaderPageCurlTokens pageCurl;

  static Color accentSwatchColor(AccentPreset preset, {required bool isDark}) {
    switch (preset) {
      case AccentPreset.pureWhite:
        return isDark ? const Color(0xFFFFFFFF) : const Color(0xFF4F545A);
      case AccentPreset.pureBlack:
        return isDark ? const Color(0xFFB5BAC0) : const Color(0xFF000000);
      case AccentPreset.slateTeal:
        return isDark ? const Color(0xFF81C1B3) : const Color(0xFF315F57);
      case AccentPreset.terracotta:
        return isDark ? const Color(0xFFE4A28B) : const Color(0xFF994F3A);
      case AccentPreset.indigoInk:
        return isDark ? const Color(0xFFA3B2E7) : const Color(0xFF465784);
      case AccentPreset.forestMoss:
        return isDark ? const Color(0xFFA2C69B) : const Color(0xFF456645);
    }
  }

  factory AppTokens.paperLight([AccentPreset accentPreset = AccentPreset.pureWhite]) {
    const accent = Color(0xFF34567A);
    return AppTokens(
      canvasBg: const Color(0xFFF5F8FC),
      cardSurface: const Color(0xFFFFFFFF),
      cardSurfaceSubtle: const Color(0xFFEBF1F8),
      hairlineBorder: const Color(0xFFDFE6F0),
      inkPrimary: const Color(0xFF141E30),
      inkSecondary: const Color(0xFF425068),
      inkMuted: const Color(0xFF506179),
      accent: accent,
      accentSoft: accent.withValues(alpha: 0.10),
      shadowColor: const Color(0x12152A59),
      highlightPalette: ReaderHighlightPalette.paperLight,
      pageCurl: ReaderPageCurlTokens.paperLight,
    );
  }

  factory AppTokens.warmPaper([AccentPreset accentPreset = AccentPreset.pureWhite]) {
    const accent = Color(0xFF7A5532);
    return AppTokens(
      canvasBg: const Color(0xFFEFE8DC),
      cardSurface: const Color(0xFFFAF6EE),
      cardSurfaceSubtle: const Color(0xFFF4EDE0),
      hairlineBorder: const Color(0xFFE2D8C9),
      inkPrimary: const Color(0xFF241E17),
      inkSecondary: const Color(0xFF5D5245),
      inkMuted: const Color(0xFF706252),
      accent: accent,
      accentSoft: accent.withValues(alpha: 0.11),
      shadowColor: const Color(0x11241E17),
      highlightPalette: ReaderHighlightPalette.warmPaper,
      pageCurl: ReaderPageCurlTokens.warmPaper,
    );
  }

  factory AppTokens.inkDark([AccentPreset accentPreset = AccentPreset.pureWhite]) {
    const accent = Color(0xFFA9C7C1);
    return AppTokens(
      canvasBg: const Color(0xFF0B0C0F),
      cardSurface: const Color(0xFF171A1C),
      cardSurfaceSubtle: const Color(0xFF202525),
      hairlineBorder: const Color(0xFF333A36),
      inkPrimary: const Color(0xFFEEF0E9),
      inkSecondary: const Color(0xFFBCC6BE),
      inkMuted: const Color(0xFFA1AAA5),
      accent: accent,
      accentSoft: accent.withValues(alpha: 0.16),
      shadowColor: const Color(0x4D000000),
      highlightPalette: ReaderHighlightPalette.inkDark,
      pageCurl: ReaderPageCurlTokens.inkDark,
    );
  }

  factory AppTokens.mistBlue([AccentPreset accentPreset = AccentPreset.pureWhite]) {
    const accent = Color(0xFF2D5D88);
    const canvas = Color(0xFFE8F0F6);
    const card = Color(0xFFF6FAFD);
    return AppTokens(
      canvasBg: canvas,
      cardSurface: card,
      cardSurfaceSubtle: const Color(0xFFDFEAF3),
      hairlineBorder: const Color(0xFFCBD9E6),
      inkPrimary: const Color(0xFF162536),
      inkSecondary: const Color(0xFF3B5066),
      inkMuted: const Color(0xFF4D647C),
      accent: accent,
      accentSoft: accent.withValues(alpha: 0.11),
      shadowColor: const Color(0x14162536),
      highlightPalette: ReaderHighlightPalette.paperLight,
      pageCurl: const ReaderPageCurlTokens(
        pageBgOpaque: canvas,
        backBase: card,
        backFold: Color(0xFFD5E2ED),
        creaseHighlight: Color(0x5CFFFFFF),
        shadowCast: Color(0x3F162536),
        shadowInner: Color(0x1B162536),
      ),
    );
  }

  factory AppTokens.softPink([AccentPreset accentPreset = AccentPreset.pureWhite]) {
    const accent = Color(0xFF8F3F58);
    const canvas = Color(0xFFF7ECEF);
    const card = Color(0xFFFDF7F8);
    return AppTokens(
      canvasBg: canvas,
      cardSurface: card,
      cardSurfaceSubtle: const Color(0xFFF2E2E7),
      hairlineBorder: const Color(0xFFE5CFD6),
      inkPrimary: const Color(0xFF331E25),
      inkSecondary: const Color(0xFF61414B),
      inkMuted: const Color(0xFF734F5B),
      accent: accent,
      accentSoft: accent.withValues(alpha: 0.11),
      shadowColor: const Color(0x14331E25),
      highlightPalette: ReaderHighlightPalette.warmPaper,
      pageCurl: const ReaderPageCurlTokens(
        pageBgOpaque: canvas,
        backBase: card,
        backFold: Color(0xFFEAD4DA),
        creaseHighlight: Color(0x5CFFFFFF),
        shadowCast: Color(0x3F331E25),
        shadowInner: Color(0x1B331E25),
      ),
    );
  }

  factory AppTokens.softOrange([AccentPreset accentPreset = AccentPreset.pureWhite]) {
    const accent = Color(0xFF995314);
    const canvas = Color(0xFFF9EFE2);
    const card = Color(0xFFFFF9F1);
    return AppTokens(
      canvasBg: canvas,
      cardSurface: card,
      cardSurfaceSubtle: const Color(0xFFF3E4D0),
      hairlineBorder: const Color(0xFFE6D1B6),
      inkPrimary: const Color(0xFF352312),
      inkSecondary: const Color(0xFF66482D),
      inkMuted: const Color(0xFF735336),
      accent: accent,
      accentSoft: accent.withValues(alpha: 0.11),
      shadowColor: const Color(0x14352312),
      highlightPalette: ReaderHighlightPalette.warmPaper,
      pageCurl: const ReaderPageCurlTokens(
        pageBgOpaque: canvas,
        backBase: card,
        backFold: Color(0xFFEBD6BA),
        creaseHighlight: Color(0x5CFFFFFF),
        shadowCast: Color(0x3F352312),
        shadowInner: Color(0x1B352312),
      ),
    );
  }

  @override
  AppTokens copyWith({
    AppStyle? appStyle,
    Color? surfaceHighlight,
    Color? canvasBg,
    Color? cardSurface,
    Color? cardSurfaceSubtle,
    Color? hairlineBorder,
    Color? inkPrimary,
    Color? inkSecondary,
    Color? inkMuted,
    Color? accent,
    Color? accentSoft,
    Color? shadowColor,
    double? hairlineWidth,
    double? radiusCard,
    double? radiusDock,
    double? radiusPill,
    ReaderHighlightPalette? highlightPalette,
    ReaderPageCurlTokens? pageCurl,
  }) {
    return AppTokens(
      appStyle: appStyle ?? this.appStyle,
      surfaceHighlight: surfaceHighlight ?? this.surfaceHighlight,
      canvasBg: canvasBg ?? this.canvasBg,
      cardSurface: cardSurface ?? this.cardSurface,
      cardSurfaceSubtle: cardSurfaceSubtle ?? this.cardSurfaceSubtle,
      hairlineBorder: hairlineBorder ?? this.hairlineBorder,
      inkPrimary: inkPrimary ?? this.inkPrimary,
      inkSecondary: inkSecondary ?? this.inkSecondary,
      inkMuted: inkMuted ?? this.inkMuted,
      accent: accent ?? this.accent,
      accentSoft: accentSoft ?? this.accentSoft,
      shadowColor: shadowColor ?? this.shadowColor,
      hairlineWidth: hairlineWidth ?? this.hairlineWidth,
      radiusCard: radiusCard ?? this.radiusCard,
      radiusDock: radiusDock ?? this.radiusDock,
      radiusPill: radiusPill ?? this.radiusPill,
      highlightPalette: highlightPalette ?? this.highlightPalette,
      pageCurl: pageCurl ?? this.pageCurl,
    );
  }

  @override
  AppTokens lerp(ThemeExtension<AppTokens>? other, double t) {
    if (other is! AppTokens) {
      return this;
    }
    return AppTokens(
      appStyle: t < .5 ? appStyle : other.appStyle,
      surfaceHighlight:
          surfaceHighlight == null && other.surfaceHighlight == null
          ? null
          : Color.lerp(
              surfaceHighlight ?? cardSurface,
              other.surfaceHighlight ?? other.cardSurface,
              t,
            ),
      canvasBg: Color.lerp(canvasBg, other.canvasBg, t) ?? canvasBg,
      cardSurface: Color.lerp(cardSurface, other.cardSurface, t) ?? cardSurface,
      cardSurfaceSubtle:
          Color.lerp(cardSurfaceSubtle, other.cardSurfaceSubtle, t) ??
          cardSurfaceSubtle,
      hairlineBorder:
          Color.lerp(hairlineBorder, other.hairlineBorder, t) ?? hairlineBorder,
      inkPrimary: Color.lerp(inkPrimary, other.inkPrimary, t) ?? inkPrimary,
      inkSecondary:
          Color.lerp(inkSecondary, other.inkSecondary, t) ?? inkSecondary,
      inkMuted: Color.lerp(inkMuted, other.inkMuted, t) ?? inkMuted,
      accent: Color.lerp(accent, other.accent, t) ?? accent,
      accentSoft: Color.lerp(accentSoft, other.accentSoft, t) ?? accentSoft,
      shadowColor: Color.lerp(shadowColor, other.shadowColor, t) ?? shadowColor,
      hairlineWidth:
          lerpDouble(hairlineWidth, other.hairlineWidth, t) ?? hairlineWidth,
      radiusCard: lerpDouble(radiusCard, other.radiusCard, t) ?? radiusCard,
      radiusDock: lerpDouble(radiusDock, other.radiusDock, t) ?? radiusDock,
      radiusPill: lerpDouble(radiusPill, other.radiusPill, t) ?? radiusPill,
      highlightPalette: ReaderHighlightPalette.lerp(
        highlightPalette,
        other.highlightPalette,
        t,
      ),
      pageCurl: ReaderPageCurlTokens.lerp(pageCurl, other.pageCurl, t),
    );
  }
}

extension AppTokensBuildContext on BuildContext {
  AppTokens get tokens =>
      Theme.of(this).extension<AppTokens>() ??
      AppTokens.paperLight(AccentPreset.slateTeal);
}
