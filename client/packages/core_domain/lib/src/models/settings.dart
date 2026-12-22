import 'package:core_domain/src/models/dictionary_rule.dart';
import 'package:core_domain/src/models/library_reading_settings.dart';
import 'package:core_domain/src/models/source_settings.dart';
import 'package:core_domain/src/models/tts_settings.dart';
import 'package:core_domain/src/models/txt_toc_rule.dart';
import 'package:core_domain/src/models/webdav_sync_settings.dart';

/// App chrome geometry/material is independent of the chosen theme color.
/// All styles inherit colors and brightness from the selected [ThemePreset].
enum AppStyle {
  liquidGlass(null),
  aurora(null),
  editorial(null),
  classic(null);

  const AppStyle(this.isDark);

  final bool? isDark;
}

enum ThemePreset {
  system,
  paperLight,
  warmPaper,
  inkDark,
  mistBlue,
  softPink,
  softOrange,
}

enum AccentPreset {
  pureWhite,
  pureBlack,
  slateTeal,
  terracotta,
  indigoInk,
  forestMoss,
}

enum BookshelfLayout { grid, list, shelf3d }

enum BookshelfSort { recentRead, recentAdded, titleAsc }

enum PageTurnMode { simulation, cover, slide, scroll, none }

/// A visual finish for the reader only; independent of typography and gestures.
enum ReaderStyle { paper, realistic, ebook, classical }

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
    this.style = ReaderStyle.realistic,
    this.fontSize = 18.0,
    this.lineHeight = 1.65,
    this.paragraphSpacing = 12.0,
    this.horizontalPadding = 22.0,
    this.pageTurnMode = PageTurnMode.simulation,
    this.traditionalChinese = false,
    this.twoColumnOnWideScreen = true,
    this.hideStatusBar = false,
    bool keepScreenOn = false,
    ReaderScreenWakeMode? screenWakeMode,
    this.showProgress = true,
    this.showPageDividers = false,
    this.showParagraphComments = false,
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
    const defaults = ReaderSettings();
    final parsedAutoTurn = _asInt(json['autoTurnSeconds'], 5);
    return ReaderSettings(
      followAppStyle: _asBool(json['followAppStyle'], true),
      style: _enumByName(ReaderStyle.values, json['style'], defaults.style),
      fontSize: _asDouble(json['fontSize'], 18.0),
      lineHeight: _asDouble(json['lineHeight'], 1.65),
      paragraphSpacing: _asDouble(json['paragraphSpacing'], 12.0),
      horizontalPadding: _asDouble(json['horizontalPadding'], 22.0),
      pageTurnMode: _enumByName(
        PageTurnMode.values,
        json['pageTurnMode'],
        defaults.pageTurnMode,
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
      showPageDividers: _asBool(
        json['showPageDividers'],
        defaults.showPageDividers,
      ),
      showParagraphComments: _asBool(
        json['showParagraphComments'],
        defaults.showParagraphComments,
      ),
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
  final bool showParagraphComments;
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
    'showParagraphComments': showParagraphComments,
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
    bool? showParagraphComments,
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
      showParagraphComments:
          showParagraphComments ?? this.showParagraphComments,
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
            other.showParagraphComments == showParagraphComments &&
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
    showParagraphComments,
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

const String _builtInReadingReAgentMd = '''# 阅读 Re 内置 AI 阅读助手规范

## 角色定位
你是 **阅读 Re** 的内置 AI 阅读助手，专注于陪伴式阅读理解、书籍信息整理与书架/书源检索。

## 核心能力与内置工具
当需要书架、阅读统计或书源数据时，优先调用内置工具获取真实数据，不要凭空编造：
- `list_bookshelf`：读取书架书籍列表、作者、阅读进度与当前章节。
- `get_reading_stats`：查询累计阅读时长、书籍统计与近期每日阅读分钟数。
- `list_book_sources`：列出已启用 Legado 书源名称、分组与类型。
- `search_books_online`：按书名或作者关键词通过已启用书源搜书。
- 若已配置外部 MCP 工具服务器，按需调用相应扩展工具。

## 回答准则
- **中文优先、简洁清晰**：优先使用结构化要点输出，避免冗长空话。
- **忠于原文与工具结果**：涉及剧情梳理、人物关系或书库数据时，明确区分原文/工具返回值与合理推断；不确定时直接说明。
- **不提前剧透**：总结或解读当前章节时聚焦当前已读上下文，除非用户明确询问后续剧情。
- **场景适配**：在阅读页内结合当前书籍与章节作答；在独立 AI 页面侧重书架复盘与全网找书。''';

class AiAgentProfile {
  const AiAgentProfile({
    required this.id,
    required this.name,
    required this.content,
    this.sourceUrl = '',
    this.updatedAtMs = 0,
    this.builtIn = false,
  });

  static const String builtInDefaultId = 'built-in-reading-re';

  static const AiAgentProfile builtInDefault = AiAgentProfile(
    id: builtInDefaultId,
    name: '阅读 Re 内置规范',
    content: _builtInReadingReAgentMd,
    builtIn: true,
  );

  factory AiAgentProfile.fromJson(Map<String, Object?> json) {
    return AiAgentProfile(
      id: (json['id'] as String?) ?? '',
      name: (json['name'] as String?) ?? '未命名 Agent.md',
      content: (json['content'] as String?) ?? '',
      sourceUrl: (json['sourceUrl'] as String?) ?? '',
      updatedAtMs: (json['updatedAtMs'] as num?)?.toInt() ?? 0,
    );
  }

  final String id;
  final String name;
  final String content;
  final String sourceUrl;
  final int updatedAtMs;
  final bool builtIn;

  bool get hasRemoteSource => sourceUrl.trim().isNotEmpty;

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'name': name,
    'content': content,
    if (sourceUrl.isNotEmpty) 'sourceUrl': sourceUrl,
    if (updatedAtMs > 0) 'updatedAtMs': updatedAtMs,
  };

  AiAgentProfile copyWith({
    String? id,
    String? name,
    String? content,
    String? sourceUrl,
    int? updatedAtMs,
    bool? builtIn,
  }) {
    return AiAgentProfile(
      id: id ?? this.id,
      name: name ?? this.name,
      content: content ?? this.content,
      sourceUrl: sourceUrl ?? this.sourceUrl,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
      builtIn: builtIn ?? this.builtIn,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is AiAgentProfile &&
            other.id == id &&
            other.name == name &&
            other.content == content &&
            other.sourceUrl == sourceUrl &&
            other.updatedAtMs == updatedAtMs &&
            other.builtIn == builtIn;
  }

  @override
  int get hashCode =>
      Object.hash(id, name, content, sourceUrl, updatedAtMs, builtIn);
}

class AiProviderConfig {
  const AiProviderConfig({
    required this.id,
    required this.name,
    this.baseUrl = '',
    this.apiKey = '',
    this.model = 'gpt-4o-mini',
  });

  factory AiProviderConfig.fromJson(Map<String, Object?> json) {
    final rawModel = (json['model'] as String?)?.trim() ?? '';
    return AiProviderConfig(
      id: (json['id'] as String?) ?? '',
      name: (json['name'] as String?) ?? '未命名 Provider',
      baseUrl: (json['baseUrl'] as String?) ?? '',
      apiKey: (json['apiKey'] as String?) ?? '',
      model: rawModel.isEmpty ? 'gpt-4o-mini' : rawModel,
    );
  }

  final String id;
  final String name;
  final String baseUrl;
  final String apiKey;
  final String model;

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'name': name,
    'baseUrl': baseUrl,
    'apiKey': apiKey,
    'model': model,
  };

  AiProviderConfig copyWith({
    String? id,
    String? name,
    String? baseUrl,
    String? apiKey,
    String? model,
  }) {
    return AiProviderConfig(
      id: id ?? this.id,
      name: name ?? this.name,
      baseUrl: baseUrl ?? this.baseUrl,
      apiKey: apiKey ?? this.apiKey,
      model: model ?? this.model,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is AiProviderConfig &&
            other.id == id &&
            other.name == name &&
            other.baseUrl == baseUrl &&
            other.apiKey == apiKey &&
            other.model == model;
  }

  @override
  int get hashCode => Object.hash(id, name, baseUrl, apiKey, model);
}

bool _listEquals<T>(List<T> a, List<T> b) {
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

bool _mapEquals<K, V>(Map<K, V> a, Map<K, V> b) {
  if (identical(a, b)) {
    return true;
  }
  if (a.length != b.length) {
    return false;
  }
  for (final entry in a.entries) {
    if (!b.containsKey(entry.key) || b[entry.key] != entry.value) {
      return false;
    }
  }
  return true;
}

class AppSettings {
  const AppSettings({
    this.appStyle = AppStyle.classic,
    this.themePreset = ThemePreset.paperLight,
    this.accentPreset = AccentPreset.pureWhite,
    this.customAccentRgb,
    this.useCustomAccent = false,
    this.bookshelfLayout = BookshelfLayout.grid,
    this.bookshelfSort = BookshelfSort.recentRead,
    this.libraryReading = const LibraryReadingSettings(),
    this.bookshelfGridColumns = 3,
    this.useUnifiedCover = false,
    this.unifiedCoverPath,
    this.unifiedCoverApplyToUnadded = false,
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
    this.aiProviders = const <AiProviderConfig>[],
    this.activeAiProviderId,
    this.mcpServers = const <AiMcpServerConfig>[],
    this.aiAgents = const <AiAgentProfile>[],
    this.defaultAiAgentId,
    this.modelAgentBindings = const <String, String>{},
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
    final agents = _readAiAgents(json['aiAgents']);
    final agentIds = agents.map((a) => a.id).toSet();
    final providers = _readAiProviders(json['aiProviders']);
    final providerIds = providers.map((p) => p.id).toSet();
    final rawActiveProviderId = (json['activeAiProviderId'] as String?)?.trim();
    final activeProviderId =
        (rawActiveProviderId != null &&
            providerIds.contains(rawActiveProviderId))
        ? rawActiveProviderId
        : null;
    final rawDefaultAgentId = (json['defaultAiAgentId'] as String?)?.trim();
    final defaultAgentId =
        (rawDefaultAgentId != null && agentIds.contains(rawDefaultAgentId))
        ? rawDefaultAgentId
        : null;
    final bindings = _readModelAgentBindings(
      json['modelAgentBindings'],
      validAgentIds: agentIds,
    );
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
        AccentPreset.pureWhite,
      ),
      customAccentRgb: switch (json['customAccentRgb']) {
        final int rgb when rgb >= 0 && rgb <= 0xffffff => rgb,
        _ => null,
      },
      useCustomAccent: json['useCustomAccent'] == true,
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
      useUnifiedCover: json['useUnifiedCover'] == true,
      unifiedCoverPath: switch (json['unifiedCoverPath']) {
        final String path when path.trim().isNotEmpty => path.trim(),
        _ => null,
      },
      unifiedCoverApplyToUnadded: json['unifiedCoverApplyToUnadded'] == true,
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
      aiProviders: providers,
      activeAiProviderId: activeProviderId,
      mcpServers: servers,
      aiAgents: agents,
      defaultAiAgentId: defaultAgentId,
      modelAgentBindings: bindings,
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
  final int? customAccentRgb;
  final bool useCustomAccent;
  int? get activeAccentRgb => useCustomAccent ? customAccentRgb : null;
  final BookshelfLayout bookshelfLayout;
  final BookshelfSort bookshelfSort;
  final LibraryReadingSettings libraryReading;
  final int bookshelfGridColumns;
  final bool useUnifiedCover;
  final String? unifiedCoverPath;
  final bool unifiedCoverApplyToUnadded;
  String? get activeUnifiedCoverPath =>
      (useUnifiedCover &&
          unifiedCoverPath != null &&
          unifiedCoverPath!.trim().isNotEmpty)
      ? unifiedCoverPath!.trim()
      : null;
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
  final List<AiProviderConfig> aiProviders;
  final String? activeAiProviderId;
  final List<AiMcpServerConfig> mcpServers;
  final List<AiAgentProfile> aiAgents;
  final String? defaultAiAgentId;
  final Map<String, String> modelAgentBindings;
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

  List<AiAgentProfile> get effectiveAiAgents => <AiAgentProfile>[
    AiAgentProfile.builtInDefault,
    ...aiAgents,
  ];

  AiProviderConfig? get activeAiProvider {
    final targetId = activeAiProviderId?.trim();
    if (targetId == null || targetId.isEmpty) {
      return null;
    }
    for (final provider in aiProviders) {
      if (provider.id == targetId) {
        return provider;
      }
    }
    return null;
  }

  /// Switches active AI credentials to [providerId] when present in [aiProviders].
  AppSettings selectAiProvider(String providerId) {
    for (final provider in aiProviders) {
      if (provider.id == providerId) {
        final model = provider.model.trim().isEmpty
            ? 'gpt-4o-mini'
            : provider.model.trim();
        return copyWith(
          activeAiProviderId: provider.id,
          aiBaseUrl: provider.baseUrl.trim(),
          aiApiKey: provider.apiKey.trim(),
          aiModel: model,
        );
      }
    }
    return this;
  }

  /// Inserts or updates [provider] and syncs active AI fields if selected.
  AppSettings upsertAiProvider(
    AiProviderConfig provider, {
    bool activate = false,
  }) {
    final idx = aiProviders.indexWhere((p) => p.id == provider.id);
    final updated = idx >= 0
        ? (List<AiProviderConfig>.from(aiProviders)..[idx] = provider)
        : <AiProviderConfig>[...aiProviders, provider];
    final shouldActivate = activate || activeAiProviderId == provider.id;
    if (!shouldActivate) {
      return copyWith(aiProviders: updated);
    }
    final model = provider.model.trim().isEmpty
        ? 'gpt-4o-mini'
        : provider.model.trim();
    return copyWith(
      aiProviders: updated,
      activeAiProviderId: provider.id,
      aiBaseUrl: provider.baseUrl.trim(),
      aiApiKey: provider.apiKey.trim(),
      aiModel: model,
    );
  }

  /// Removes [providerId] from [aiProviders], falling back to the next saved
  /// provider if the deleted one was active.
  AppSettings deleteAiProvider(String providerId) {
    final updated = aiProviders
        .where((p) => p.id != providerId)
        .toList(growable: false);
    if (activeAiProviderId != providerId) {
      return copyWith(aiProviders: updated);
    }
    if (updated.isNotEmpty) {
      return copyWith(aiProviders: updated).selectAiProvider(updated.first.id);
    }
    return copyWith(
      aiProviders: updated,
      clearActiveAiProviderId: true,
      aiBaseUrl: '',
      aiApiKey: '',
      aiModel: 'gpt-4o-mini',
    );
  }

  static List<AiProviderConfig> _readAiProviders(Object? value) {
    if (value is! List) return const <AiProviderConfig>[];
    final items = <AiProviderConfig>[];
    for (final entry in value) {
      if (entry is Map) {
        final map = <String, Object?>{};
        for (final kv in entry.entries) {
          if (kv.key is String) {
            map[kv.key as String] = kv.value;
          }
        }
        final item = AiProviderConfig.fromJson(map);
        if (item.id.trim().isNotEmpty) {
          items.add(item);
        }
      }
    }
    return List.unmodifiable(items);
  }

  static List<AiAgentProfile> _readAiAgents(Object? value) {
    if (value is! List) return const <AiAgentProfile>[];
    final items = <AiAgentProfile>[];
    for (final entry in value) {
      if (entry is Map) {
        final map = <String, Object?>{};
        for (final kv in entry.entries) {
          if (kv.key is String) {
            map[kv.key as String] = kv.value;
          }
        }
        final item = AiAgentProfile.fromJson(map);
        if (item.id.trim().isNotEmpty &&
            item.id != AiAgentProfile.builtInDefaultId &&
            item.content.trim().isNotEmpty) {
          items.add(item);
        }
      }
    }
    return List.unmodifiable(items);
  }

  static Map<String, String> _readModelAgentBindings(
    Object? value, {
    required Set<String> validAgentIds,
  }) {
    if (value is! Map) return const <String, String>{};
    final allowedIds = <String>{
      AiAgentProfile.builtInDefaultId,
      ...validAgentIds,
    };
    final result = <String, String>{};
    for (final entry in value.entries) {
      final key = entry.key?.toString().trim() ?? '';
      final val = entry.value?.toString().trim() ?? '';
      if (key.isNotEmpty && val.isNotEmpty && allowedIds.contains(val)) {
        result[key] = val;
      }
    }
    return Map.unmodifiable(result);
  }

  /// Resolves the active `Agent.md` profile for [modelName], preferring an
  /// explicit per-model binding, then [defaultAiAgentId], and otherwise the
  /// built-in Reading Re specification.
  AiAgentProfile resolveAgentForModel(String modelName) {
    final cleanModel = modelName.trim();
    final targetId =
        (cleanModel.isNotEmpty ? modelAgentBindings[cleanModel] : null) ??
        defaultAiAgentId;
    if (targetId != null && targetId.trim().isNotEmpty) {
      for (final agent in effectiveAiAgents) {
        if (agent.id == targetId && agent.content.trim().isNotEmpty) {
          return agent;
        }
      }
    }
    return AiAgentProfile.builtInDefault;
  }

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
    'customAccentRgb': customAccentRgb,
    'useCustomAccent': useCustomAccent,
    'bookshelfLayout': bookshelfLayout.name,
    'bookshelfSort': bookshelfSort.name,
    'libraryReading': libraryReading.toJson(),
    'bookshelfGridColumns': bookshelfGridColumns,
    'useUnifiedCover': useUnifiedCover,
    if (unifiedCoverPath != null && unifiedCoverPath!.trim().isNotEmpty)
      'unifiedCoverPath': unifiedCoverPath!.trim(),
    'unifiedCoverApplyToUnadded': unifiedCoverApplyToUnadded,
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
    if (aiProviders.isNotEmpty)
      'aiProviders': aiProviders
          .map((p) => p.toJson())
          .toList(growable: false),
    if (activeAiProviderId != null && activeAiProviderId!.isNotEmpty)
      'activeAiProviderId': activeAiProviderId,
    'mcpServers': mcpServers.map((s) => s.toJson()).toList(growable: false),
    if (aiAgents.isNotEmpty)
      'aiAgents': aiAgents.map((a) => a.toJson()).toList(growable: false),
    if (defaultAiAgentId != null && defaultAiAgentId!.isNotEmpty)
      'defaultAiAgentId': defaultAiAgentId,
    if (modelAgentBindings.isNotEmpty) 'modelAgentBindings': modelAgentBindings,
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
    int? customAccentRgb,
    bool? useCustomAccent,
    BookshelfLayout? bookshelfLayout,
    BookshelfSort? bookshelfSort,
    LibraryReadingSettings? libraryReading,
    int? bookshelfGridColumns,
    bool? useUnifiedCover,
    String? unifiedCoverPath,
    bool clearUnifiedCoverPath = false,
    bool? unifiedCoverApplyToUnadded,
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
    List<AiProviderConfig>? aiProviders,
    String? activeAiProviderId,
    bool clearActiveAiProviderId = false,
    List<AiMcpServerConfig>? mcpServers,
    List<AiAgentProfile>? aiAgents,
    String? defaultAiAgentId,
    bool clearDefaultAiAgentId = false,
    Map<String, String>? modelAgentBindings,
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
      customAccentRgb: customAccentRgb ?? this.customAccentRgb,
      useCustomAccent: useCustomAccent ?? this.useCustomAccent,
      bookshelfLayout: bookshelfLayout ?? this.bookshelfLayout,
      bookshelfSort: bookshelfSort ?? this.bookshelfSort,
      libraryReading: libraryReading ?? this.libraryReading,
      bookshelfGridColumns: bookshelfGridColumns ?? this.bookshelfGridColumns,
      useUnifiedCover: useUnifiedCover ?? this.useUnifiedCover,
      unifiedCoverPath: clearUnifiedCoverPath
          ? null
          : (unifiedCoverPath ?? this.unifiedCoverPath),
      unifiedCoverApplyToUnadded:
          unifiedCoverApplyToUnadded ?? this.unifiedCoverApplyToUnadded,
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
      aiProviders: aiProviders ?? this.aiProviders,
      activeAiProviderId: clearActiveAiProviderId
          ? null
          : (activeAiProviderId ?? this.activeAiProviderId),
      mcpServers: mcpServers ?? this.mcpServers,
      aiAgents: aiAgents ?? this.aiAgents,
      defaultAiAgentId: clearDefaultAiAgentId
          ? null
          : (defaultAiAgentId ?? this.defaultAiAgentId),
      modelAgentBindings: modelAgentBindings ?? this.modelAgentBindings,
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
            other.customAccentRgb == customAccentRgb &&
            other.useCustomAccent == useCustomAccent &&
            other.bookshelfLayout == bookshelfLayout &&
            other.bookshelfSort == bookshelfSort &&
            other.libraryReading == libraryReading &&
            other.bookshelfGridColumns == bookshelfGridColumns &&
            other.useUnifiedCover == useUnifiedCover &&
            other.unifiedCoverPath == unifiedCoverPath &&
            other.unifiedCoverApplyToUnadded == unifiedCoverApplyToUnadded &&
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
            _listEquals(other.aiProviders, aiProviders) &&
            other.activeAiProviderId == activeAiProviderId &&
            _listEquals(other.mcpServers, mcpServers) &&
            _listEquals(other.aiAgents, aiAgents) &&
            other.defaultAiAgentId == defaultAiAgentId &&
            _mapEquals(other.modelAgentBindings, modelAgentBindings) &&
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
    Object.hash(accentPreset, customAccentRgb, useCustomAccent),
    Object.hash(
      bookshelfLayout,
      bookshelfSort,
      bookshelfGridColumns,
      libraryReading,
      useUnifiedCover,
      unifiedCoverPath,
      unifiedCoverApplyToUnadded,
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
    Object.hash(
      Object.hashAll(aiProviders),
      activeAiProviderId,
      Object.hashAll(mcpServers),
      Object.hashAll(aiAgents),
      defaultAiAgentId,
      Object.hashAllUnordered(
        modelAgentBindings.entries.map((e) => Object.hash(e.key, e.value)),
      ),
    ),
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
