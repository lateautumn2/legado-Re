enum ThemePreset {
  system,
  paperLight,
  warmPaper,
  inkDark,
}

enum AccentPreset {
  slateTeal,
  terracotta,
  indigoInk,
  forestMoss,
}

enum BookshelfLayout {
  grid,
  list,
}

enum PageTurnMode {
  cover,
  slide,
  scroll,
  none,
}

class ReaderSettings {
  const ReaderSettings({
    this.fontSize = 18.0,
    this.lineHeight = 1.65,
    this.paragraphSpacing = 12.0,
    this.horizontalPadding = 22.0,
    this.pageTurnMode = PageTurnMode.cover,
    this.traditionalChinese = false,
    this.twoColumnOnWideScreen = true,
  });

  final double fontSize;
  final double lineHeight;
  final double paragraphSpacing;
  final double horizontalPadding;
  final PageTurnMode pageTurnMode;
  final bool traditionalChinese;
  final bool twoColumnOnWideScreen;

  ReaderSettings copyWith({
    double? fontSize,
    double? lineHeight,
    double? paragraphSpacing,
    double? horizontalPadding,
    PageTurnMode? pageTurnMode,
    bool? traditionalChinese,
    bool? twoColumnOnWideScreen,
  }) {
    return ReaderSettings(
      fontSize: fontSize ?? this.fontSize,
      lineHeight: lineHeight ?? this.lineHeight,
      paragraphSpacing: paragraphSpacing ?? this.paragraphSpacing,
      horizontalPadding: horizontalPadding ?? this.horizontalPadding,
      pageTurnMode: pageTurnMode ?? this.pageTurnMode,
      traditionalChinese: traditionalChinese ?? this.traditionalChinese,
      twoColumnOnWideScreen:
          twoColumnOnWideScreen ?? this.twoColumnOnWideScreen,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is ReaderSettings &&
            other.fontSize == fontSize &&
            other.lineHeight == lineHeight &&
            other.paragraphSpacing == paragraphSpacing &&
            other.horizontalPadding == horizontalPadding &&
            other.pageTurnMode == pageTurnMode &&
            other.traditionalChinese == traditionalChinese &&
            other.twoColumnOnWideScreen == twoColumnOnWideScreen;
  }

  @override
  int get hashCode => Object.hash(
        fontSize,
        lineHeight,
        paragraphSpacing,
        horizontalPadding,
        pageTurnMode,
        traditionalChinese,
        twoColumnOnWideScreen,
      );
}

class AppSettings {
  const AppSettings({
    this.themePreset = ThemePreset.paperLight,
    this.accentPreset = AccentPreset.slateTeal,
    this.bookshelfLayout = BookshelfLayout.grid,
    this.preloadChapterCount = 3,
    this.enableReplaceRules = true,
    this.autoChangeSource = true,
    this.remoteParserEndpoint = '',
    this.webDavUrl = '',
    this.aiModel = 'gpt-4o-mini',
    this.reader = const ReaderSettings(),
  });

  final ThemePreset themePreset;
  final AccentPreset accentPreset;
  final BookshelfLayout bookshelfLayout;
  final int preloadChapterCount;
  final bool enableReplaceRules;
  final bool autoChangeSource;
  final String remoteParserEndpoint;
  final String webDavUrl;
  final String aiModel;
  final ReaderSettings reader;

  AppSettings copyWith({
    ThemePreset? themePreset,
    AccentPreset? accentPreset,
    BookshelfLayout? bookshelfLayout,
    int? preloadChapterCount,
    bool? enableReplaceRules,
    bool? autoChangeSource,
    String? remoteParserEndpoint,
    String? webDavUrl,
    String? aiModel,
    ReaderSettings? reader,
  }) {
    return AppSettings(
      themePreset: themePreset ?? this.themePreset,
      accentPreset: accentPreset ?? this.accentPreset,
      bookshelfLayout: bookshelfLayout ?? this.bookshelfLayout,
      preloadChapterCount: preloadChapterCount ?? this.preloadChapterCount,
      enableReplaceRules: enableReplaceRules ?? this.enableReplaceRules,
      autoChangeSource: autoChangeSource ?? this.autoChangeSource,
      remoteParserEndpoint: remoteParserEndpoint ?? this.remoteParserEndpoint,
      webDavUrl: webDavUrl ?? this.webDavUrl,
      aiModel: aiModel ?? this.aiModel,
      reader: reader ?? this.reader,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is AppSettings &&
            other.themePreset == themePreset &&
            other.accentPreset == accentPreset &&
            other.bookshelfLayout == bookshelfLayout &&
            other.preloadChapterCount == preloadChapterCount &&
            other.enableReplaceRules == enableReplaceRules &&
            other.autoChangeSource == autoChangeSource &&
            other.remoteParserEndpoint == remoteParserEndpoint &&
            other.webDavUrl == webDavUrl &&
            other.aiModel == aiModel &&
            other.reader == reader;
  }

  @override
  int get hashCode => Object.hash(
        themePreset,
        accentPreset,
        bookshelfLayout,
        preloadChapterCount,
        enableReplaceRules,
        autoChangeSource,
        remoteParserEndpoint,
        webDavUrl,
        aiModel,
        reader,
      );
}
