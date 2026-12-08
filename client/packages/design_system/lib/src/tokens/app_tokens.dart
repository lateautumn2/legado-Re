import 'dart:ui' show lerpDouble;

import 'package:core_domain/core_domain.dart';
import 'package:design_system/src/tokens/reader_tokens.dart';
import 'package:material_ui/material_ui.dart';

@immutable
class AppTokens extends ThemeExtension<AppTokens> {
  const AppTokens({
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
    this.radiusCard = 18.0,
    this.radiusDock = 26.0,
    this.radiusPill = 12.0,
    this.highlightPalette = ReaderHighlightPalette.paperLight,
    this.pageCurl = ReaderPageCurlTokens.paperLight,
  });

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
      case AccentPreset.slateTeal:
        return isDark ? const Color(0xFF5FA8A0) : const Color(0xFF2B6B65);
      case AccentPreset.terracotta:
        return isDark ? const Color(0xFFD98A6C) : const Color(0xFFB55D3D);
      case AccentPreset.indigoInk:
        return isDark ? const Color(0xFF8396E0) : const Color(0xFF3E4E88);
      case AccentPreset.forestMoss:
        return isDark ? const Color(0xFF7FA880) : const Color(0xFF426B45);
    }
  }

  factory AppTokens.paperLight(AccentPreset accentPreset) {
    final accent = accentSwatchColor(accentPreset, isDark: false);
    return AppTokens(
      canvasBg: const Color(0xFFF5F4F0),
      cardSurface: const Color(0xFFFFFFFF),
      cardSurfaceSubtle: const Color(0xFFF9F8F5),
      hairlineBorder: const Color(0xFFE6E4DD),
      inkPrimary: const Color(0xFF17171A),
      inkSecondary: const Color(0xFF54545C),
      inkMuted: const Color(0xFF8E8E98),
      accent: accent,
      accentSoft: accent.withValues(alpha: 0.10),
      shadowColor: const Color(0x0C17171A),
      highlightPalette: ReaderHighlightPalette.paperLight,
      pageCurl: ReaderPageCurlTokens.paperLight,
    );
  }

  factory AppTokens.warmPaper(AccentPreset accentPreset) {
    final accent = accentSwatchColor(accentPreset, isDark: false);
    return AppTokens(
      canvasBg: const Color(0xFFEFE8DC),
      cardSurface: const Color(0xFFFAF6EE),
      cardSurfaceSubtle: const Color(0xFFF4EDE0),
      hairlineBorder: const Color(0xFFDFD5C3),
      inkPrimary: const Color(0xFF241E17),
      inkSecondary: const Color(0xFF5D5245),
      inkMuted: const Color(0xFF8F8271),
      accent: accent,
      accentSoft: accent.withValues(alpha: 0.11),
      shadowColor: const Color(0x0F241E17),
      highlightPalette: ReaderHighlightPalette.warmPaper,
      pageCurl: ReaderPageCurlTokens.warmPaper,
    );
  }

  factory AppTokens.inkDark(AccentPreset accentPreset) {
    final accent = accentSwatchColor(accentPreset, isDark: true);
    return AppTokens(
      canvasBg: const Color(0xFF0B0C0F),
      cardSurface: const Color(0xFF15171C),
      cardSurfaceSubtle: const Color(0xFF1B1E25),
      hairlineBorder: const Color(0xFF262A34),
      inkPrimary: const Color(0xFFEEF0F4),
      inkSecondary: const Color(0xFFA2A8B5),
      inkMuted: const Color(0xFF6A7282),
      accent: accent,
      accentSoft: accent.withValues(alpha: 0.16),
      shadowColor: const Color(0x4D000000),
      highlightPalette: ReaderHighlightPalette.inkDark,
      pageCurl: ReaderPageCurlTokens.inkDark,
    );
  }

  @override
  AppTokens copyWith({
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
      canvasBg: Color.lerp(canvasBg, other.canvasBg, t) ?? canvasBg,
      cardSurface: Color.lerp(cardSurface, other.cardSurface, t) ?? cardSurface,
      cardSurfaceSubtle:
          Color.lerp(cardSurfaceSubtle, other.cardSurfaceSubtle, t) ??
              cardSurfaceSubtle,
      hairlineBorder: Color.lerp(hairlineBorder, other.hairlineBorder, t) ??
          hairlineBorder,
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
