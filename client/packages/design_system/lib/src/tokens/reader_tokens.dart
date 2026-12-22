import 'package:material_ui/material_ui.dart';

/// Single highlight color preset (fill + underline + swatch dot).
@immutable
class ReaderHighlightSwatch {
  const ReaderHighlightSwatch({
    required this.index,
    required this.name,
    required this.key,
    required this.fill,
    required this.underline,
    required this.swatch,
  });

  final int index;
  final String name;
  final String key;
  final Color fill;
  final Color underline;
  final Color swatch;

  static ReaderHighlightSwatch lerp(
    ReaderHighlightSwatch a,
    ReaderHighlightSwatch b,
    double t,
  ) {
    return ReaderHighlightSwatch(
      index: t < 0.5 ? a.index : b.index,
      name: t < 0.5 ? a.name : b.name,
      key: t < 0.5 ? a.key : b.key,
      fill: Color.lerp(a.fill, b.fill, t) ?? a.fill,
      underline: Color.lerp(a.underline, b.underline, t) ?? a.underline,
      swatch: Color.lerp(a.swatch, b.swatch, t) ?? a.swatch,
    );
  }
}

/// 4-color low-saturation editorial highlight palette per reading theme.
@immutable
class ReaderHighlightPalette {
  const ReaderHighlightPalette({required this.swatches});

  final List<ReaderHighlightSwatch> swatches;

  ReaderHighlightSwatch byIndex(int index) {
    if (swatches.isEmpty) {
      return paperLight.swatches.first;
    }
    return swatches[index.clamp(0, swatches.length - 1)];
  }

  static const ReaderHighlightPalette paperLight = ReaderHighlightPalette(
    swatches: <ReaderHighlightSwatch>[
      ReaderHighlightSwatch(
        index: 0,
        name: '琥珀黄',
        key: 'amber',
        fill: Color(0x3DD9A538),
        underline: Color(0xFFC68A1E),
        swatch: Color(0xFFD9A538),
      ),
      ReaderHighlightSwatch(
        index: 1,
        name: '青黛绿',
        key: 'celadon',
        fill: Color(0x333F8F7D),
        underline: Color(0xFF2F7D6D),
        swatch: Color(0xFF3F8F7D),
      ),
      ReaderHighlightSwatch(
        index: 2,
        name: '陶土红',
        key: 'terracotta',
        fill: Color(0x33C4664D),
        underline: Color(0xFFB8563B),
        swatch: Color(0xFFC4664D),
      ),
      ReaderHighlightSwatch(
        index: 3,
        name: '靛蓝紫',
        key: 'indigo',
        fill: Color(0x336272B8),
        underline: Color(0xFF4E5FA8),
        swatch: Color(0xFF6272B8),
      ),
    ],
  );

  static const ReaderHighlightPalette warmPaper = ReaderHighlightPalette(
    swatches: <ReaderHighlightSwatch>[
      ReaderHighlightSwatch(
        index: 0,
        name: '琥珀黄',
        key: 'amber',
        fill: Color(0x3DD1982A),
        underline: Color(0xFFB87D18),
        swatch: Color(0xFFD1982A),
      ),
      ReaderHighlightSwatch(
        index: 1,
        name: '青黛绿',
        key: 'celadon',
        fill: Color(0x33378673),
        underline: Color(0xFF2C7463),
        swatch: Color(0xFF378673),
      ),
      ReaderHighlightSwatch(
        index: 2,
        name: '陶土红',
        key: 'terracotta',
        fill: Color(0x36BE5E44),
        underline: Color(0xFFAD4F35),
        swatch: Color(0xFFBE5E44),
      ),
      ReaderHighlightSwatch(
        index: 3,
        name: '靛蓝紫',
        key: 'indigo',
        fill: Color(0x335B6AAE),
        underline: Color(0xFF48589E),
        swatch: Color(0xFF5B6AAE),
      ),
    ],
  );

  static const ReaderHighlightPalette inkDark = ReaderHighlightPalette(
    swatches: <ReaderHighlightSwatch>[
      ReaderHighlightSwatch(
        index: 0,
        name: '琥珀黄',
        key: 'amber',
        fill: Color(0x38E5B44E),
        underline: Color(0xFFE0AE46),
        swatch: Color(0xFFE5B44E),
      ),
      ReaderHighlightSwatch(
        index: 1,
        name: '青黛绿',
        key: 'celadon',
        fill: Color(0x385FA8A0),
        underline: Color(0xFF65B4AA),
        swatch: Color(0xFF5FA8A0),
      ),
      ReaderHighlightSwatch(
        index: 2,
        name: '陶土红',
        key: 'terracotta',
        fill: Color(0x3BD98A6C),
        underline: Color(0xFFD98A6C),
        swatch: Color(0xFFD98A6C),
      ),
      ReaderHighlightSwatch(
        index: 3,
        name: '靛蓝紫',
        key: 'indigo',
        fill: Color(0x3D8396E0),
        underline: Color(0xFF879AE2),
        swatch: Color(0xFF8396E0),
      ),
    ],
  );

  static ReaderHighlightPalette lerp(
    ReaderHighlightPalette a,
    ReaderHighlightPalette b,
    double t,
  ) {
    final len = a.swatches.length < b.swatches.length
        ? a.swatches.length
        : b.swatches.length;
    return ReaderHighlightPalette(
      swatches: List<ReaderHighlightSwatch>.generate(
        len,
        (i) => ReaderHighlightSwatch.lerp(a.swatches[i], b.swatches[i], t),
        growable: false,
      ),
    );
  }
}

/// Opaque paper back, crease highlight, and cast shadow tokens for simulation curl.
@immutable
class ReaderPageCurlTokens {
  const ReaderPageCurlTokens({
    required this.pageBgOpaque,
    required this.backBase,
    required this.backFold,
    required this.creaseHighlight,
    required this.shadowCast,
    required this.shadowInner,
  });

  final Color pageBgOpaque;
  final Color backBase;
  final Color backFold;
  final Color creaseHighlight;
  final Color shadowCast;
  final Color shadowInner;

  static const ReaderPageCurlTokens paperLight = ReaderPageCurlTokens(
    pageBgOpaque: Color(0xFFF7F7F7),
    backBase: Color(0xFFEFEFEF),
    backFold: Color(0xFFDFDFDF),
    creaseHighlight: Color(0xB8FFFFFF),
    shadowCast: Color(0x33000000),
    shadowInner: Color(0x14000000),
  );

  static const ReaderPageCurlTokens warmPaper = ReaderPageCurlTokens(
    pageBgOpaque: Color(0xFFEFE8DC),
    backBase: Color(0xFFE5DBC9),
    backFold: Color(0xFFD6C9B3),
    creaseHighlight: Color(0xA6FFFAF0),
    shadowCast: Color(0x3D241E17),
    shadowInner: Color(0x1A241E17),
  );

  static const ReaderPageCurlTokens inkDark = ReaderPageCurlTokens(
    pageBgOpaque: Color(0xFF000000),
    backBase: Color(0xFF141414),
    backFold: Color(0xFF202020),
    creaseHighlight: Color(0x24FFFFFF),
    shadowCast: Color(0x9E000000),
    shadowInner: Color(0x5C000000),
  );

  static ReaderPageCurlTokens lerp(
    ReaderPageCurlTokens a,
    ReaderPageCurlTokens b,
    double t,
  ) {
    return ReaderPageCurlTokens(
      pageBgOpaque:
          Color.lerp(a.pageBgOpaque, b.pageBgOpaque, t) ?? a.pageBgOpaque,
      backBase: Color.lerp(a.backBase, b.backBase, t) ?? a.backBase,
      backFold: Color.lerp(a.backFold, b.backFold, t) ?? a.backFold,
      creaseHighlight:
          Color.lerp(a.creaseHighlight, b.creaseHighlight, t) ??
              a.creaseHighlight,
      shadowCast: Color.lerp(a.shadowCast, b.shadowCast, t) ?? a.shadowCast,
      shadowInner:
          Color.lerp(a.shadowInner, b.shadowInner, t) ?? a.shadowInner,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ReaderPageCurlTokens &&
        other.pageBgOpaque == pageBgOpaque &&
        other.backBase == backBase &&
        other.backFold == backFold &&
        other.creaseHighlight == creaseHighlight &&
        other.shadowCast == shadowCast &&
        other.shadowInner == shadowInner;
  }

  @override
  int get hashCode => Object.hash(
        pageBgOpaque,
        backBase,
        backFold,
        creaseHighlight,
        shadowCast,
        shadowInner,
      );
}
