import 'dart:ui' show lerpDouble;

import 'package:core_domain/core_domain.dart';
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
    this.hairlineWidth = 0.85,
    this.radiusCard = 18.0,
    this.radiusDock = 26.0,
    this.radiusPill = 12.0,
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

  static Color _resolveAccent(AccentPreset preset, {required bool isDark}) {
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
    final accent = _resolveAccent(accentPreset, isDark: false);
    return AppTokens(
      canvasBg: const Color(0xFFF6F6F3),
      cardSurface: const Color(0xFFFFFFFF),
      cardSurfaceSubtle: const Color(0xFFFBFBFA),
      hairlineBorder: const Color(0xFFE4E4DF),
      inkPrimary: const Color(0xFF18181B),
      inkSecondary: const Color(0xFF52525B),
      inkMuted: const Color(0xFF8C8C94),
      accent: accent,
      accentSoft: accent.withValues(alpha: 0.10),
      shadowColor: const Color(0x0D18181B),
    );
  }

  factory AppTokens.warmPaper(AccentPreset accentPreset) {
    final accent = _resolveAccent(accentPreset, isDark: false);
    return AppTokens(
      canvasBg: const Color(0xFFF3EDE2),
      cardSurface: const Color(0xFFFAF6EE),
      cardSurfaceSubtle: const Color(0xFFF5EFE4),
      hairlineBorder: const Color(0xFFE2D9C9),
      inkPrimary: const Color(0xFF262019),
      inkSecondary: const Color(0xFF5C5245),
      inkMuted: const Color(0xFF8E8272),
      accent: accent,
      accentSoft: accent.withValues(alpha: 0.11),
      shadowColor: const Color(0x10262019),
    );
  }

  factory AppTokens.inkDark(AccentPreset accentPreset) {
    final accent = _resolveAccent(accentPreset, isDark: true);
    return AppTokens(
      canvasBg: const Color(0xFF0D0E10),
      cardSurface: const Color(0xFF15171A),
      cardSurfaceSubtle: const Color(0xFF1B1E23),
      hairlineBorder: const Color(0xFF262930),
      inkPrimary: const Color(0xFFECEEF2),
      inkSecondary: const Color(0xFFA3A9B5),
      inkMuted: const Color(0xFF6B7280),
      accent: accent,
      accentSoft: accent.withValues(alpha: 0.16),
      shadowColor: const Color(0x3D000000),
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
    );
  }
}

extension AppTokensBuildContext on BuildContext {
  AppTokens get tokens =>
      Theme.of(this).extension<AppTokens>() ??
      AppTokens.paperLight(AccentPreset.slateTeal);
}
