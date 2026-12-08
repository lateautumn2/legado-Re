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

enum BookshelfSort {
  recentRead,
  recentAdded,
  titleAsc,
}

enum PageTurnMode {
  simulation,
  cover,
  slide,
  scroll,
  none,
}

enum ReaderTitleAlignment {
  left,
  center,
}

enum ReaderMenuSliderMode {
  chapter,
  page,
}

T _enumByName<T extends Enum>(List<T> values, Object? raw, T fallback) {
  if (raw is String) {
    for (final item in values) {
      if (item.name == raw) {
        return item;
      }
    }
  }
  return fallback;
}

double _asDouble(Object? raw, double fallback) {
  if (raw is num) {
    return raw.toDouble();
  }
  return fallback;
}

int _asInt(Object? raw, int fallback) {
  if (raw is num) {
    return raw.toInt();
  }
  return fallback;
}

bool _asBool(Object? raw, bool fallback) {
  if (raw is bool) {
    return raw;
  }
  return fallback;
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
    this.hideStatusBar = false,
    this.keepScreenOn = false,
    this.showProgress = true,
    this.titleAlignment = ReaderTitleAlignment.left,
    this.volumeKeyPageTurn = false,
    this.autoTurnSeconds = 5,
    this.menuSliderMode = ReaderMenuSliderMode.chapter,
  });

  factory ReaderSettings.fromJson(Map<String, Object?> json) {
    final parsedAutoTurn = _asInt(json['autoTurnSeconds'], 5);
    return ReaderSettings(
      fontSize: _asDouble(json['fontSize'], 18.0),
      lineHeight: _asDouble(json['lineHeight'], 1.65),
      paragraphSpacing: _asDouble(json['paragraphSpacing'], 12.0),
      horizontalPadding: _asDouble(json['horizontalPadding'], 22.0),
      pageTurnMode: _enumByName(
        PageTurnMode.values,
        json['pageTurnMode'],
        PageTurnMode.cover,
      ),
      traditionalChinese: _asBool(json['traditionalChinese'], false),
      twoColumnOnWideScreen: _asBool(json['twoColumnOnWideScreen'], true),
      hideStatusBar: _asBool(json['hideStatusBar'], false),
      keepScreenOn: _asBool(json['keepScreenOn'], false),
      showProgress: _asBool(json['showProgress'], true),
      titleAlignment: _enumByName(
        ReaderTitleAlignment.values,
        json['titleAlignment'],
        ReaderTitleAlignment.left,
      ),
      volumeKeyPageTurn: _asBool(json['volumeKeyPageTurn'], false),
      autoTurnSeconds: parsedAutoTurn >= 0 ? parsedAutoTurn : 5,
      menuSliderMode: _enumByName(
        ReaderMenuSliderMode.values,
        json['menuSliderMode'],
        ReaderMenuSliderMode.chapter,
      ),
    );
  }

  final double fontSize;
  final double lineHeight;
  final double paragraphSpacing;
  final double horizontalPadding;
  final PageTurnMode pageTurnMode;
  final bool traditionalChinese;
  final bool twoColumnOnWideScreen;
  final bool hideStatusBar;
  final bool keepScreenOn;
  final bool showProgress;
  final ReaderTitleAlignment titleAlignment;
  final bool volumeKeyPageTurn;
  final int autoTurnSeconds;
  final ReaderMenuSliderMode menuSliderMode;

  Map<String, Object?> toJson() => <String, Object?>{
        'fontSize': fontSize,
        'lineHeight': lineHeight,
        'paragraphSpacing': paragraphSpacing,
        'horizontalPadding': horizontalPadding,
        'pageTurnMode': pageTurnMode.name,
        'traditionalChinese': traditionalChinese,
        'twoColumnOnWideScreen': twoColumnOnWideScreen,
        'hideStatusBar': hideStatusBar,
        'keepScreenOn': keepScreenOn,
        'showProgress': showProgress,
        'titleAlignment': titleAlignment.name,
        'volumeKeyPageTurn': volumeKeyPageTurn,
        'autoTurnSeconds': autoTurnSeconds,
        'menuSliderMode': menuSliderMode.name,
      };

  ReaderSettings copyWith({
    double? fontSize,
    double? lineHeight,
    double? paragraphSpacing,
    double? horizontalPadding,
    PageTurnMode? pageTurnMode,
    bool? traditionalChinese,
    bool? twoColumnOnWideScreen,
    bool? hideStatusBar,
    bool? keepScreenOn,
    bool? showProgress,
    ReaderTitleAlignment? titleAlignment,
    bool? volumeKeyPageTurn,
    int? autoTurnSeconds,
    ReaderMenuSliderMode? menuSliderMode,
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
      hideStatusBar: hideStatusBar ?? this.hideStatusBar,
      keepScreenOn: keepScreenOn ?? this.keepScreenOn,
      showProgress: showProgress ?? this.showProgress,
      titleAlignment: titleAlignment ?? this.titleAlignment,
      volumeKeyPageTurn: volumeKeyPageTurn ?? this.volumeKeyPageTurn,
      autoTurnSeconds: autoTurnSeconds ?? this.autoTurnSeconds,
      menuSliderMode: menuSliderMode ?? this.menuSliderMode,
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
            other.twoColumnOnWideScreen == twoColumnOnWideScreen &&
            other.hideStatusBar == hideStatusBar &&
            other.keepScreenOn == keepScreenOn &&
            other.showProgress == showProgress &&
            other.titleAlignment == titleAlignment &&
            other.volumeKeyPageTurn == volumeKeyPageTurn &&
            other.autoTurnSeconds == autoTurnSeconds &&
            other.menuSliderMode == menuSliderMode;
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
        hideStatusBar,
        keepScreenOn,
        showProgress,
        titleAlignment,
        volumeKeyPageTurn,
        autoTurnSeconds,
        menuSliderMode,
      );
}

class AiMcpServerConfig {
  const AiMcpServerConfig({
    required this.id,
    required this.name,
    required this.endpoint,
    this.enabled = true,
    this.authHeader = '',
  });

  factory AiMcpServerConfig.fromJson(Map<String, Object?> json) {
    return AiMcpServerConfig(
      id: (json['id'] as String?) ?? '',
      name: (json['name'] as String?) ?? 'MCP 服务',
      endpoint: (json['endpoint'] as String?) ?? '',
      enabled: (json['enabled'] as bool?) ?? true,
      authHeader: (json['authHeader'] as String?) ?? '',
    );
  }

  final String id;
  final String name;
  final String endpoint;
  final bool enabled;
  final String authHeader;

  Map<String, Object?> toJson() => <String, Object?>{
        'id': id,
        'name': name,
        'endpoint': endpoint,
        'enabled': enabled,
        'authHeader': authHeader,
      };

  AiMcpServerConfig copyWith({
    String? id,
    String? name,
    String? endpoint,
    bool? enabled,
    String? authHeader,
  }) {
    return AiMcpServerConfig(
      id: id ?? this.id,
      name: name ?? this.name,
      endpoint: endpoint ?? this.endpoint,
      enabled: enabled ?? this.enabled,
      authHeader: authHeader ?? this.authHeader,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is AiMcpServerConfig &&
            other.id == id &&
            other.name == name &&
            other.endpoint == endpoint &&
            other.enabled == enabled &&
            other.authHeader == authHeader;
  }

  @override
  int get hashCode => Object.hash(id, name, endpoint, enabled, authHeader);
}

bool _mcpListEquals(List<AiMcpServerConfig> a, List<AiMcpServerConfig> b) {
  if (identical(a, b)) {
    return true;
  }
  if (a.length != b.length) {
    return false;
  }
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) {
      return false;
    }
  }
  return true;
}

class AppSettings {
  const AppSettings({
    this.themePreset = ThemePreset.paperLight,
    this.accentPreset = AccentPreset.slateTeal,
    this.bookshelfLayout = BookshelfLayout.grid,
    this.bookshelfSort = BookshelfSort.recentRead,
    this.bookshelfGridColumns = 3,
    this.preloadChapterCount = 3,
    this.enableReplaceRules = true,
    this.autoChangeSource = true,
    this.remoteParserEndpoint = '',
    this.webDavUrl = '',
    this.webDavAccount = '',
    this.webDavPassword = '',
    this.aiAssistantEnabled = true,
    this.aiBaseUrl = '',
    this.aiApiKey = '',
    this.aiModel = 'gpt-4o-mini',
    this.mcpServers = const <AiMcpServerConfig>[],
    this.dailyReadGoalMinutes = 30,
    this.reader = const ReaderSettings(),
  });

  factory AppSettings.fromJson(Map<String, Object?> json) {
    final rawReader = json['reader'];
    final readerMap = <String, Object?>{};
    if (rawReader is Map) {
      for (final entry in rawReader.entries) {
        if (entry.key is String) {
          readerMap[entry.key as String] = entry.value;
        }
      }
    }
    final servers = <AiMcpServerConfig>[];
    final rawMcp = json['mcpServers'];
    if (rawMcp is List) {
      for (final entry in rawMcp) {
        if (entry is Map) {
          final map = <String, Object?>{};
          for (final kv in entry.entries) {
            if (kv.key is String) {
              map[kv.key as String] = kv.value;
            }
          }
          final item = AiMcpServerConfig.fromJson(map);
          if (item.endpoint.trim().isNotEmpty) {
            servers.add(item);
          }
        }
      }
    }
    return AppSettings(
      themePreset: _enumByName(
        ThemePreset.values,
        json['themePreset'],
        ThemePreset.paperLight,
      ),
      accentPreset: _enumByName(
        AccentPreset.values,
        json['accentPreset'],
        AccentPreset.slateTeal,
      ),
      bookshelfLayout: _enumByName(
        BookshelfLayout.values,
        json['bookshelfLayout'],
        BookshelfLayout.grid,
      ),
      bookshelfSort: _enumByName(
        BookshelfSort.values,
        json['bookshelfSort'],
        BookshelfSort.recentRead,
      ),
      bookshelfGridColumns:
          (json['bookshelfGridColumns'] as num?)?.toInt().clamp(2, 5) ?? 3,
      preloadChapterCount: (json['preloadChapterCount'] as num?)?.toInt() ?? 3,
      enableReplaceRules: (json['enableReplaceRules'] as bool?) ?? true,
      autoChangeSource: (json['autoChangeSource'] as bool?) ?? true,
      remoteParserEndpoint:
          (json['remoteParserEndpoint'] as String?) ?? '',
      webDavUrl: (json['webDavUrl'] as String?) ?? '',
      webDavAccount: (json['webDavAccount'] as String?) ?? '',
      webDavPassword: (json['webDavPassword'] as String?) ?? '',
      aiAssistantEnabled: (json['aiAssistantEnabled'] as bool?) ?? true,
      aiBaseUrl: (json['aiBaseUrl'] as String?) ?? '',
      aiApiKey: (json['aiApiKey'] as String?) ?? '',
      aiModel: (json['aiModel'] as String?) ?? 'gpt-4o-mini',
      mcpServers: servers,
      dailyReadGoalMinutes:
          (json['dailyReadGoalMinutes'] as num?)?.toInt() ?? 30,
      reader: readerMap.isEmpty
          ? const ReaderSettings()
          : ReaderSettings.fromJson(readerMap),
    );
  }

  final ThemePreset themePreset;
  final AccentPreset accentPreset;
  final BookshelfLayout bookshelfLayout;
  final BookshelfSort bookshelfSort;
  final int bookshelfGridColumns;
  final int preloadChapterCount;
  final bool enableReplaceRules;
  final bool autoChangeSource;
  final String remoteParserEndpoint;
  final String webDavUrl;
  final String webDavAccount;
  final String webDavPassword;
  final bool aiAssistantEnabled;
  final String aiBaseUrl;
  final String aiApiKey;
  final String aiModel;
  final List<AiMcpServerConfig> mcpServers;
  final int dailyReadGoalMinutes;
  final ReaderSettings reader;

  Map<String, Object?> toJson() => <String, Object?>{
        'themePreset': themePreset.name,
        'accentPreset': accentPreset.name,
        'bookshelfLayout': bookshelfLayout.name,
        'bookshelfSort': bookshelfSort.name,
        'bookshelfGridColumns': bookshelfGridColumns,
        'preloadChapterCount': preloadChapterCount,
        'enableReplaceRules': enableReplaceRules,
        'autoChangeSource': autoChangeSource,
        'remoteParserEndpoint': remoteParserEndpoint,
        'webDavUrl': webDavUrl,
        'webDavAccount': webDavAccount,
        'webDavPassword': webDavPassword,
        'aiAssistantEnabled': aiAssistantEnabled,
        'aiBaseUrl': aiBaseUrl,
        'aiApiKey': aiApiKey,
        'aiModel': aiModel,
        'mcpServers': mcpServers.map((s) => s.toJson()).toList(growable: false),
        'dailyReadGoalMinutes': dailyReadGoalMinutes,
        'reader': reader.toJson(),
      };

  AppSettings copyWith({
    ThemePreset? themePreset,
    AccentPreset? accentPreset,
    BookshelfLayout? bookshelfLayout,
    BookshelfSort? bookshelfSort,
    int? bookshelfGridColumns,
    int? preloadChapterCount,
    bool? enableReplaceRules,
    bool? autoChangeSource,
    String? remoteParserEndpoint,
    String? webDavUrl,
    String? webDavAccount,
    String? webDavPassword,
    bool? aiAssistantEnabled,
    String? aiBaseUrl,
    String? aiApiKey,
    String? aiModel,
    List<AiMcpServerConfig>? mcpServers,
    int? dailyReadGoalMinutes,
    ReaderSettings? reader,
  }) {
    return AppSettings(
      themePreset: themePreset ?? this.themePreset,
      accentPreset: accentPreset ?? this.accentPreset,
      bookshelfLayout: bookshelfLayout ?? this.bookshelfLayout,
      bookshelfSort: bookshelfSort ?? this.bookshelfSort,
      bookshelfGridColumns:
          bookshelfGridColumns ?? this.bookshelfGridColumns,
      preloadChapterCount: preloadChapterCount ?? this.preloadChapterCount,
      enableReplaceRules: enableReplaceRules ?? this.enableReplaceRules,
      autoChangeSource: autoChangeSource ?? this.autoChangeSource,
      remoteParserEndpoint: remoteParserEndpoint ?? this.remoteParserEndpoint,
      webDavUrl: webDavUrl ?? this.webDavUrl,
      webDavAccount: webDavAccount ?? this.webDavAccount,
      webDavPassword: webDavPassword ?? this.webDavPassword,
      aiAssistantEnabled: aiAssistantEnabled ?? this.aiAssistantEnabled,
      aiBaseUrl: aiBaseUrl ?? this.aiBaseUrl,
      aiApiKey: aiApiKey ?? this.aiApiKey,
      aiModel: aiModel ?? this.aiModel,
      mcpServers: mcpServers ?? this.mcpServers,
      dailyReadGoalMinutes: dailyReadGoalMinutes ?? this.dailyReadGoalMinutes,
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
            other.bookshelfSort == bookshelfSort &&
            other.bookshelfGridColumns == bookshelfGridColumns &&
            other.preloadChapterCount == preloadChapterCount &&
            other.enableReplaceRules == enableReplaceRules &&
            other.autoChangeSource == autoChangeSource &&
            other.remoteParserEndpoint == remoteParserEndpoint &&
            other.webDavUrl == webDavUrl &&
            other.webDavAccount == webDavAccount &&
            other.webDavPassword == webDavPassword &&
            other.aiAssistantEnabled == aiAssistantEnabled &&
            other.aiBaseUrl == aiBaseUrl &&
            other.aiApiKey == aiApiKey &&
            other.aiModel == aiModel &&
            _mcpListEquals(other.mcpServers, mcpServers) &&
            other.dailyReadGoalMinutes == dailyReadGoalMinutes &&
            other.reader == reader;
  }

  @override
  int get hashCode => Object.hash(
        themePreset,
        accentPreset,
        bookshelfLayout,
        bookshelfSort,
        bookshelfGridColumns,
        preloadChapterCount,
        enableReplaceRules,
        autoChangeSource,
        remoteParserEndpoint,
        webDavUrl,
        webDavAccount,
        webDavPassword,
        aiAssistantEnabled,
        aiBaseUrl,
        aiApiKey,
        aiModel,
        Object.hashAll(mcpServers),
        dailyReadGoalMinutes,
        reader,
      );
}
