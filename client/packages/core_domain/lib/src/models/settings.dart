import 'package:core_domain/src/models/dictionary_rule.dart';
import 'package:core_domain/src/models/library_reading_settings.dart';
import 'package:core_domain/src/models/source_settings.dart';
import 'package:core_domain/src/models/tts_settings.dart';
import 'package:core_domain/src/models/txt_toc_rule.dart';
import 'package:core_domain/src/models/webdav_sync_settings.dart';

/// App chrome is independent of the paper the reader is using.
/// Classic follows the existing paper/ink and accent preferences.
enum AppStyle {
  liquidGlass(true),
  aurora(true),
  editorial(true),
  classic(null);

  const AppStyle(this.isDark);

  final bool? isDark;
}

enum ThemePreset { system, paperLight, warmPaper, inkDark }

enum AccentPreset { slateTeal, terracotta, indigoInk, forestMoss }

enum BookshelfLayout { grid, list }

enum BookshelfSort { recentRead, recentAdded, titleAsc }

enum PageTurnMode { simulation, cover, slide, scroll, none }

/// A visual finish for the reader only; independent of typography and gestures.
enum ReaderStyle { paper, realistic, ebook }

enum ReaderScreenWakeMode {
  system(null),
  oneMinute(Duration(minutes: 1)),
  twoMinutes(Duration(minutes: 2)),
  fiveMinutes(Duration(minutes: 5)),
  tenMinutes(Duration(minutes: 10)),
  always(null);

  const ReaderScreenWakeMode(this.duration);

  final Duration? duration;
}

enum ReaderTitleAlignment { left, center }

enum ReaderAutoTurnMode { timed, sweep }

enum ReaderMenuSliderMode { chapter, page }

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
    this.followAppStyle = true,
    this.style = ReaderStyle.paper,
    this.fontSize = 18.0,
    this.lineHeight = 1.65,
    this.paragraphSpacing = 12.0,
    this.horizontalPadding = 22.0,
    this.pageTurnMode = PageTurnMode.cover,
    this.traditionalChinese = false,
    this.twoColumnOnWideScreen = true,
    this.hideStatusBar = false,
    bool keepScreenOn = false,
    ReaderScreenWakeMode? screenWakeMode,
    this.showProgress = true,
    this.showPageDividers = true,
    this.titleAlignment = ReaderTitleAlignment.left,
    this.volumeKeyPageTurn = false,
    this.autoTurnSeconds = 5,
    this.autoTurnMode = ReaderAutoTurnMode.timed,
    this.menuSliderMode = ReaderMenuSliderMode.chapter,
  }) : screenWakeMode =
           screenWakeMode ??
           (keepScreenOn
               ? ReaderScreenWakeMode.always
               : ReaderScreenWakeMode.system);

  factory ReaderSettings.fromJson(Map<String, Object?> json) {
    final parsedAutoTurn = _asInt(json['autoTurnSeconds'], 5);
    return ReaderSettings(
      followAppStyle: _asBool(json['followAppStyle'], true),
      style: _enumByName(ReaderStyle.values, json['style'], ReaderStyle.paper),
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
      screenWakeMode: _enumByName(
        ReaderScreenWakeMode.values,
        json['screenWakeMode'],
        _asBool(json['keepScreenOn'], false)
            ? ReaderScreenWakeMode.always
            : ReaderScreenWakeMode.system,
      ),
      showProgress: _asBool(json['showProgress'], true),
      showPageDividers: _asBool(json['showPageDividers'], true),
      titleAlignment: _enumByName(
        ReaderTitleAlignment.values,
        json['titleAlignment'],
        ReaderTitleAlignment.left,
      ),
      volumeKeyPageTurn: _asBool(json['volumeKeyPageTurn'], false),
      autoTurnSeconds: parsedAutoTurn > 0 ? parsedAutoTurn : 5,
      autoTurnMode: _enumByName(
        ReaderAutoTurnMode.values,
        json['autoTurnMode'],
        ReaderAutoTurnMode.timed,
      ),
      menuSliderMode: _enumByName(
        ReaderMenuSliderMode.values,
        json['menuSliderMode'],
        ReaderMenuSliderMode.chapter,
      ),
    );
  }

  final bool followAppStyle;
  final ReaderStyle style;
  final double fontSize;
  final double lineHeight;
  final double paragraphSpacing;
  final double horizontalPadding;
  final PageTurnMode pageTurnMode;
  final bool traditionalChinese;
  final bool twoColumnOnWideScreen;
  final bool hideStatusBar;
  final ReaderScreenWakeMode screenWakeMode;
  bool get keepScreenOn => screenWakeMode == ReaderScreenWakeMode.always;
  final bool showProgress;
  final bool showPageDividers;
  final ReaderTitleAlignment titleAlignment;
  final bool volumeKeyPageTurn;
  final int autoTurnSeconds;

  // Older settings may carry zero from a mode that bundled interval and state.
  int get effectiveAutoTurnSeconds => autoTurnSeconds > 0 ? autoTurnSeconds : 5;
  final ReaderAutoTurnMode autoTurnMode;
  final ReaderMenuSliderMode menuSliderMode;

  Map<String, Object?> toJson() => <String, Object?>{
    'followAppStyle': followAppStyle,
    'style': style.name,
    'fontSize': fontSize,
    'lineHeight': lineHeight,
    'paragraphSpacing': paragraphSpacing,
    'horizontalPadding': horizontalPadding,
    'pageTurnMode': pageTurnMode.name,
    'traditionalChinese': traditionalChinese,
    'twoColumnOnWideScreen': twoColumnOnWideScreen,
    'hideStatusBar': hideStatusBar,
    'keepScreenOn': keepScreenOn,
    'screenWakeMode': screenWakeMode.name,
    'showProgress': showProgress,
    'showPageDividers': showPageDividers,
    'titleAlignment': titleAlignment.name,
    'volumeKeyPageTurn': volumeKeyPageTurn,
    'autoTurnSeconds': autoTurnSeconds,
    'autoTurnMode': autoTurnMode.name,
    'menuSliderMode': menuSliderMode.name,
  };

  ReaderSettings copyWith({
    bool? followAppStyle,
    ReaderStyle? style,
    double? fontSize,
    double? lineHeight,
    double? paragraphSpacing,
    double? horizontalPadding,
    PageTurnMode? pageTurnMode,
    bool? traditionalChinese,
    bool? twoColumnOnWideScreen,
    bool? hideStatusBar,
    bool? keepScreenOn,
    ReaderScreenWakeMode? screenWakeMode,
    bool? showProgress,
    bool? showPageDividers,
    ReaderTitleAlignment? titleAlignment,
    bool? volumeKeyPageTurn,
    int? autoTurnSeconds,
    ReaderAutoTurnMode? autoTurnMode,
    ReaderMenuSliderMode? menuSliderMode,
  }) {
    return ReaderSettings(
      followAppStyle: followAppStyle ?? this.followAppStyle,
      style: style ?? this.style,
      fontSize: fontSize ?? this.fontSize,
      lineHeight: lineHeight ?? this.lineHeight,
      paragraphSpacing: paragraphSpacing ?? this.paragraphSpacing,
      horizontalPadding: horizontalPadding ?? this.horizontalPadding,
      pageTurnMode: pageTurnMode ?? this.pageTurnMode,
      traditionalChinese: traditionalChinese ?? this.traditionalChinese,
      twoColumnOnWideScreen:
          twoColumnOnWideScreen ?? this.twoColumnOnWideScreen,
      hideStatusBar: hideStatusBar ?? this.hideStatusBar,
      screenWakeMode:
          screenWakeMode ??
          (keepScreenOn == null
              ? this.screenWakeMode
              : keepScreenOn
              ? ReaderScreenWakeMode.always
              : ReaderScreenWakeMode.system),
      showProgress: showProgress ?? this.showProgress,
      showPageDividers: showPageDividers ?? this.showPageDividers,
      titleAlignment: titleAlignment ?? this.titleAlignment,
      volumeKeyPageTurn: volumeKeyPageTurn ?? this.volumeKeyPageTurn,
      autoTurnSeconds: autoTurnSeconds ?? this.autoTurnSeconds,
      autoTurnMode: autoTurnMode ?? this.autoTurnMode,
      menuSliderMode: menuSliderMode ?? this.menuSliderMode,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is ReaderSettings &&
            other.followAppStyle == followAppStyle &&
            other.style == style &&
            other.fontSize == fontSize &&
            other.lineHeight == lineHeight &&
            other.paragraphSpacing == paragraphSpacing &&
            other.horizontalPadding == horizontalPadding &&
            other.pageTurnMode == pageTurnMode &&
            other.traditionalChinese == traditionalChinese &&
            other.twoColumnOnWideScreen == twoColumnOnWideScreen &&
            other.hideStatusBar == hideStatusBar &&
            other.screenWakeMode == screenWakeMode &&
            other.showProgress == showProgress &&
            other.showPageDividers == showPageDividers &&
            other.titleAlignment == titleAlignment &&
            other.volumeKeyPageTurn == volumeKeyPageTurn &&
            other.autoTurnSeconds == autoTurnSeconds &&
            other.autoTurnMode == autoTurnMode &&
            other.menuSliderMode == menuSliderMode;
  }

  @override
  int get hashCode => Object.hash(
    followAppStyle,
    style,
    fontSize,
    lineHeight,
    paragraphSpacing,
    horizontalPadding,
    pageTurnMode,
    traditionalChinese,
    twoColumnOnWideScreen,
    hideStatusBar,
    screenWakeMode,
    showProgress,
    showPageDividers,
    titleAlignment,
    volumeKeyPageTurn,
    autoTurnSeconds,
    autoTurnMode,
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
    this.appStyle = AppStyle.classic,
    this.themePreset = ThemePreset.paperLight,
    this.accentPreset = AccentPreset.slateTeal,
    this.bookshelfLayout = BookshelfLayout.grid,
    this.bookshelfSort = BookshelfSort.recentRead,
    this.libraryReading = const LibraryReadingSettings(),
    this.bookshelfGridColumns = 3,
    this.preloadChapterCount = 3,
    this.enableReplaceRules = true,
    this.autoChangeSource = true,
    this.sourceSettings = const SourceSettings(),
    this.remoteParserEndpoint = '',
    this.webDavUrl = '',
    this.webDavAccount = '',
    this.webDavPassword = '',
    this.webDavSync = const WebDavSyncSettings(),
    this.aiAssistantEnabled = true,
    this.aiBaseUrl = '',
    this.aiApiKey = '',
    this.aiModel = 'gpt-4o-mini',
    this.mcpServers = const <AiMcpServerConfig>[],
    this.dailyReadGoalMinutes = 30,
    this.reader = const ReaderSettings(),
    this.tts = const TtsSettings(),
    this.txtTocRules,
    this.dictionaryRules,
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
      appStyle: _parseAppStyle(json['appStyle']),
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
      libraryReading: LibraryReadingSettings.fromJson(json['libraryReading']),
      preloadChapterCount: (json['preloadChapterCount'] as num?)?.toInt() ?? 3,
      enableReplaceRules: (json['enableReplaceRules'] as bool?) ?? true,
      autoChangeSource: (json['autoChangeSource'] as bool?) ?? true,
      sourceSettings: SourceSettings.fromJson(json['sourceSettings']),
      remoteParserEndpoint: (json['remoteParserEndpoint'] as String?) ?? '',
      webDavUrl: (json['webDavUrl'] as String?) ?? '',
      webDavAccount: (json['webDavAccount'] as String?) ?? '',
      webDavPassword: (json['webDavPassword'] as String?) ?? '',
      webDavSync: WebDavSyncSettings.fromJson(json['webDavSync']),
      aiAssistantEnabled: (json['aiAssistantEnabled'] as bool?) ?? true,
      aiBaseUrl: (json['aiBaseUrl'] as String?) ?? '',
      aiApiKey: (json['aiApiKey'] as String?) ?? '',
      aiModel: (json['aiModel'] as String?) ?? 'gpt-4o-mini',
      mcpServers: servers,
      txtTocRules: _readTxtTocRules(json['txtTocRules']),
      dictionaryRules: _readDictionaryRules(json['dictionaryRules']),
      dailyReadGoalMinutes:
          (json['dailyReadGoalMinutes'] as num?)?.toInt() ?? 30,
      reader: readerMap.isEmpty
          ? const ReaderSettings()
          : ReaderSettings.fromJson(readerMap),
      tts: TtsSettings.fromJson(json['tts']),
    );
  }

  static AppStyle _parseAppStyle(Object? raw) {
    if (raw == 'floating') {
      return AppStyle.aurora;
    }
    return _enumByName(AppStyle.values, raw, AppStyle.classic);
  }

  final AppStyle appStyle;
  final ThemePreset themePreset;
  final AccentPreset accentPreset;
  final BookshelfLayout bookshelfLayout;
  final BookshelfSort bookshelfSort;
  final LibraryReadingSettings libraryReading;
  final int bookshelfGridColumns;
  final int preloadChapterCount;
  final bool enableReplaceRules;
  final bool autoChangeSource;
  final SourceSettings sourceSettings;
  final String remoteParserEndpoint;
  final String webDavUrl;
  final String webDavAccount;
  final String webDavPassword;
  final WebDavSyncSettings webDavSync;
  final bool aiAssistantEnabled;
  final String aiBaseUrl;
  final String aiApiKey;
  final String aiModel;
  final List<AiMcpServerConfig> mcpServers;
  final int dailyReadGoalMinutes;
  final ReaderSettings reader;
  final TtsSettings tts;

  // Null uses bundled defaults; an empty list means the user removed all rules.
  final List<TxtTocRule>? txtTocRules;
  List<TxtTocRule> get effectiveTxtTocRules =>
      txtTocRules ?? TxtTocRule.defaults;

  final List<DictionaryRule>? dictionaryRules;
  List<DictionaryRule> get effectiveDictionaryRules =>
      dictionaryRules ?? DictionaryRule.defaults;

  static List<DictionaryRule>? _readDictionaryRules(Object? value) {
    if (value is! List) return null;
    final rules = <DictionaryRule>[];
    for (final entry in value) {
      if (entry is Map<String, dynamic>) {
        try {
          rules.add(DictionaryRule.fromJson(entry));
        } on FormatException {
          // Skip malformed entries without dropping the other settings.
        }
      }
    }
    return DictionaryRule.upgradeSavedDefaults(rules);
  }

  static List<TxtTocRule>? _readTxtTocRules(Object? value) {
    if (value is! List) return null;
    final rules = <TxtTocRule>[];
    for (final row in value) {
      if (row is! Map<String, Object?>) continue;
      try {
        rules.add(TxtTocRule.fromJson(row));
      } on FormatException {
        // Preserve the rest of the settings if one saved rule is invalid.
      }
    }
    return List.unmodifiable(rules);
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'appStyle': appStyle.name,
    'themePreset': themePreset.name,
    'accentPreset': accentPreset.name,
    'bookshelfLayout': bookshelfLayout.name,
    'bookshelfSort': bookshelfSort.name,
    'libraryReading': libraryReading.toJson(),
    'bookshelfGridColumns': bookshelfGridColumns,
    'preloadChapterCount': preloadChapterCount,
    'enableReplaceRules': enableReplaceRules,
    'autoChangeSource': autoChangeSource,
    'sourceSettings': sourceSettings.toJson(),
    'remoteParserEndpoint': remoteParserEndpoint,
    'webDavUrl': webDavUrl,
    'webDavAccount': webDavAccount,
    'webDavPassword': webDavPassword,
    'webDavSync': webDavSync.toJson(),
    'aiAssistantEnabled': aiAssistantEnabled,
    'aiBaseUrl': aiBaseUrl,
    'aiApiKey': aiApiKey,
    'aiModel': aiModel,
    'mcpServers': mcpServers.map((s) => s.toJson()).toList(growable: false),
    'dailyReadGoalMinutes': dailyReadGoalMinutes,
    'reader': reader.toJson(),
    'tts': tts.toJson(),
    if (txtTocRules != null)
      'txtTocRules': txtTocRules!.map((rule) => rule.toJson()).toList(),
    if (dictionaryRules != null)
      'dictionaryRules': dictionaryRules!.map((rule) => rule.toJson()).toList(),
  };

  AppSettings copyWith({
    AppStyle? appStyle,
    ThemePreset? themePreset,
    AccentPreset? accentPreset,
    BookshelfLayout? bookshelfLayout,
    BookshelfSort? bookshelfSort,
    LibraryReadingSettings? libraryReading,
    int? bookshelfGridColumns,
    int? preloadChapterCount,
    bool? enableReplaceRules,
    bool? autoChangeSource,
    SourceSettings? sourceSettings,
    String? remoteParserEndpoint,
    String? webDavUrl,
    String? webDavAccount,
    String? webDavPassword,
    WebDavSyncSettings? webDavSync,
    bool? aiAssistantEnabled,
    String? aiBaseUrl,
    String? aiApiKey,
    String? aiModel,
    List<AiMcpServerConfig>? mcpServers,
    int? dailyReadGoalMinutes,
    ReaderSettings? reader,
    TtsSettings? tts,
    List<TxtTocRule>? txtTocRules,
    List<DictionaryRule>? dictionaryRules,
  }) {
    return AppSettings(
      appStyle: appStyle ?? this.appStyle,
      themePreset: themePreset ?? this.themePreset,
      accentPreset: accentPreset ?? this.accentPreset,
      bookshelfLayout: bookshelfLayout ?? this.bookshelfLayout,
      bookshelfSort: bookshelfSort ?? this.bookshelfSort,
      libraryReading: libraryReading ?? this.libraryReading,
      bookshelfGridColumns: bookshelfGridColumns ?? this.bookshelfGridColumns,
      preloadChapterCount: preloadChapterCount ?? this.preloadChapterCount,
      enableReplaceRules: enableReplaceRules ?? this.enableReplaceRules,
      autoChangeSource: autoChangeSource ?? this.autoChangeSource,
      sourceSettings: sourceSettings ?? this.sourceSettings,
      remoteParserEndpoint: remoteParserEndpoint ?? this.remoteParserEndpoint,
      webDavUrl: webDavUrl ?? this.webDavUrl,
      webDavAccount: webDavAccount ?? this.webDavAccount,
      webDavPassword: webDavPassword ?? this.webDavPassword,
      webDavSync: webDavSync ?? this.webDavSync,
      aiAssistantEnabled: aiAssistantEnabled ?? this.aiAssistantEnabled,
      aiBaseUrl: aiBaseUrl ?? this.aiBaseUrl,
      aiApiKey: aiApiKey ?? this.aiApiKey,
      aiModel: aiModel ?? this.aiModel,
      mcpServers: mcpServers ?? this.mcpServers,
      dailyReadGoalMinutes: dailyReadGoalMinutes ?? this.dailyReadGoalMinutes,
      reader: reader ?? this.reader,
      tts: tts ?? this.tts,
      txtTocRules: txtTocRules ?? this.txtTocRules,
      dictionaryRules: dictionaryRules ?? this.dictionaryRules,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is AppSettings &&
            other.appStyle == appStyle &&
            other.themePreset == themePreset &&
            other.accentPreset == accentPreset &&
            other.bookshelfLayout == bookshelfLayout &&
            other.bookshelfSort == bookshelfSort &&
            other.libraryReading == libraryReading &&
            other.bookshelfGridColumns == bookshelfGridColumns &&
            other.preloadChapterCount == preloadChapterCount &&
            other.enableReplaceRules == enableReplaceRules &&
            other.autoChangeSource == autoChangeSource &&
            other.sourceSettings == sourceSettings &&
            other.remoteParserEndpoint == remoteParserEndpoint &&
            other.webDavUrl == webDavUrl &&
            other.webDavAccount == webDavAccount &&
            other.webDavPassword == webDavPassword &&
            other.webDavSync == webDavSync &&
            other.aiAssistantEnabled == aiAssistantEnabled &&
            other.aiBaseUrl == aiBaseUrl &&
            other.aiApiKey == aiApiKey &&
            other.aiModel == aiModel &&
            _mcpListEquals(other.mcpServers, mcpServers) &&
            other.dailyReadGoalMinutes == dailyReadGoalMinutes &&
            other.reader == reader &&
            other.tts == tts &&
            _ruleListsEqual(other.txtTocRules, txtTocRules) &&
            _ruleListsEqual(other.dictionaryRules, dictionaryRules);
  }

  @override
  int get hashCode => Object.hash(
    appStyle,
    themePreset,
    accentPreset,
    Object.hash(
      bookshelfLayout,
      bookshelfSort,
      bookshelfGridColumns,
      libraryReading,
    ),
    preloadChapterCount,
    enableReplaceRules,
    autoChangeSource,
    Object.hash(remoteParserEndpoint, sourceSettings),
    webDavUrl,
    webDavAccount,
    Object.hash(webDavPassword, webDavSync),
    aiAssistantEnabled,
    aiBaseUrl,
    aiApiKey,
    aiModel,
    Object.hashAll(mcpServers),
    dailyReadGoalMinutes,
    Object.hash(reader, tts),
    Object.hash(
      txtTocRules == null ? null : Object.hashAll(txtTocRules!),
      dictionaryRules == null ? null : Object.hashAll(dictionaryRules!),
    ),
  );
}

bool _ruleListsEqual<T>(List<T>? a, List<T>? b) {
  if (identical(a, b)) return true;
  if (a == null || b == null || a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
