import 'dart:convert';

enum TtsEngineType {
  system('原生'),
  readAloud('大声朗读'),
  mimo('Mimo');

  const TtsEngineType(this.label);

  final String label;
}

enum ReadAloudMode {
  edgeWebSocket('Edge 直连'),
  httpTemplate('HTTP 模板'),
  openAiSpeech('OpenAI / 本地');

  const ReadAloudMode(this.label);

  final String label;
}

class TtsProfile {
  const TtsProfile({
    required this.id,
    required this.name,
    required this.engine,
    this.readAloudMode = ReadAloudMode.edgeWebSocket,
    this.voice = '',
    this.voiceLocale = 'zh-CN',
    this.pitch = '+0Hz',
    this.speechRate = 1.0,
    this.baseUrl = '',
    this.apiKey = '',
    this.model = '',
    this.stylePrompt = '',
    this.audioFormat = 'mp3',
    this.urlTemplate = '',
    this.headersJson = '',
    this.contentType = '',
    this.concurrentRate = '0',
  });

  /// Parses standard Legado `HttpTTS` JSON (single object `{...}` or array
  /// `[{...}, ...]`) into `TtsProfile` entries.
  static List<TtsProfile> parseLegadoHttpTtsJson(String rawJson) {
    var trimmed = rawJson.trim();
    if (trimmed.startsWith('\uFEFF')) {
      trimmed = trimmed.substring(1).trim();
    }
    if (trimmed.isEmpty) {
      throw const FormatException('在线 TTS 规则内容为空');
    }
    final decoded = jsonDecode(trimmed);
    final List<Object?> items;
    if (decoded is List) {
      items = decoded;
    } else if (decoded is Map) {
      items = <Object?>[decoded];
    } else {
      throw const FormatException('规则须为 JSON 对象或数组');
    }

    final result = <TtsProfile>[];
    for (var i = 0; i < items.length; i++) {
      final item = items[i];
      if (item is! Map) continue;
      final map = <String, Object?>{};
      for (final entry in item.entries) {
        if (entry.key is String) {
          map[entry.key as String] = entry.value;
        }
      }
      final url = _string(map['url']).trim();
      if (url.isEmpty) continue;
      final name = _nonEmpty(map['name'], '在线TTS #${result.length + 1}');
      final rawId = map['id']?.toString().trim() ?? '';
      final id = rawId.isNotEmpty
          ? 'legado_tts_$rawId'
          : 'legado_tts_${name.hashCode}_${url.hashCode}';

      String headersJson = '';
      final rawHeader = map['header'] ?? map['headers'];
      if (rawHeader is String) {
        headersJson = rawHeader.trim();
      } else if (rawHeader is Map) {
        headersJson = jsonEncode(rawHeader);
      }

      result.add(
        TtsProfile(
          id: id,
          name: name,
          engine: TtsEngineType.readAloud,
          readAloudMode: ReadAloudMode.httpTemplate,
          urlTemplate: url,
          headersJson: headersJson,
          contentType: _string(map['contentType']).trim(),
          concurrentRate: map['concurrentRate']?.toString().trim() ?? '0',
        ),
      );
    }
    return result;
  }

  factory TtsProfile.fromJson(Object? raw) {
    if (raw is! Map) {
      return const TtsProfile(
        id: 'system_default',
        name: '原生-系统语音',
        engine: TtsEngineType.system,
      );
    }
    final json = <String, Object?>{};
    for (final entry in raw.entries) {
      if (entry.key is String) {
        json[entry.key as String] = entry.value;
      }
    }
    final engine = _enum(
      TtsEngineType.values,
      json['engine'],
      TtsEngineType.readAloud,
    );
    return TtsProfile(
      id: _nonEmpty(
        json['id'],
        '${engine.name}_${_string(json['voice'], 'default')}',
      ),
      name: _nonEmpty(json['name'], engine.label),
      engine: engine,
      readAloudMode: _enum(
        ReadAloudMode.values,
        json['readAloudMode'],
        ReadAloudMode.edgeWebSocket,
      ),
      voice: _string(json['voice']),
      voiceLocale: _string(json['voiceLocale'], 'zh-CN'),
      pitch: _nonEmpty(json['pitch'], '+0Hz'),
      speechRate: _double(json['speechRate'], 1.0).clamp(0.5, 2.5),
      baseUrl: _string(json['baseUrl']),
      apiKey: _string(json['apiKey']),
      model: _string(json['model']),
      stylePrompt: _string(json['stylePrompt']),
      audioFormat: json['audioFormat'] == 'wav' ? 'wav' : 'mp3',
      urlTemplate: _string(json['urlTemplate']),
      headersJson: _string(json['headersJson']),
      contentType: _string(json['contentType']),
      concurrentRate: _nonEmpty(json['concurrentRate'], '0'),
    );
  }

  final String id;
  final String name;
  final TtsEngineType engine;
  final ReadAloudMode readAloudMode;
  final String voice;
  final String voiceLocale;
  final String pitch;
  final double speechRate;
  final String baseUrl;
  final String apiKey;
  final String model;
  final String stylePrompt;
  final String audioFormat;
  final String urlTemplate;
  final String headersJson;
  final String contentType;
  final String concurrentRate;

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'name': name,
    'engine': engine.name,
    'readAloudMode': readAloudMode.name,
    'voice': voice,
    'voiceLocale': voiceLocale,
    'pitch': pitch,
    'speechRate': speechRate,
    'baseUrl': baseUrl,
    'apiKey': apiKey,
    'model': model,
    'stylePrompt': stylePrompt,
    'audioFormat': audioFormat,
    'urlTemplate': urlTemplate,
    'headersJson': headersJson,
    'contentType': contentType,
    'concurrentRate': concurrentRate,
  };

  TtsProfile copyWith({
    String? id,
    String? name,
    TtsEngineType? engine,
    ReadAloudMode? readAloudMode,
    String? voice,
    String? voiceLocale,
    String? pitch,
    double? speechRate,
    String? baseUrl,
    String? apiKey,
    String? model,
    String? stylePrompt,
    String? audioFormat,
    String? urlTemplate,
    String? headersJson,
    String? contentType,
    String? concurrentRate,
  }) {
    return TtsProfile(
      id: id ?? this.id,
      name: name ?? this.name,
      engine: engine ?? this.engine,
      readAloudMode: readAloudMode ?? this.readAloudMode,
      voice: voice ?? this.voice,
      voiceLocale: voiceLocale ?? this.voiceLocale,
      pitch: pitch ?? this.pitch,
      speechRate: (speechRate ?? this.speechRate).clamp(0.5, 2.5),
      baseUrl: baseUrl ?? this.baseUrl,
      apiKey: apiKey ?? this.apiKey,
      model: model ?? this.model,
      stylePrompt: stylePrompt ?? this.stylePrompt,
      audioFormat: audioFormat ?? this.audioFormat,
      urlTemplate: urlTemplate ?? this.urlTemplate,
      headersJson: headersJson ?? this.headersJson,
      contentType: contentType ?? this.contentType,
      concurrentRate: concurrentRate ?? this.concurrentRate,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is TtsProfile &&
            other.id == id &&
            other.name == name &&
            other.engine == engine &&
            other.readAloudMode == readAloudMode &&
            other.voice == voice &&
            other.voiceLocale == voiceLocale &&
            other.pitch == pitch &&
            other.speechRate == speechRate &&
            other.baseUrl == baseUrl &&
            other.apiKey == apiKey &&
            other.model == model &&
            other.stylePrompt == stylePrompt &&
            other.audioFormat == audioFormat &&
            other.urlTemplate == urlTemplate &&
            other.headersJson == headersJson &&
            other.contentType == contentType &&
            other.concurrentRate == concurrentRate;
  }

  @override
  int get hashCode => Object.hash(
    id,
    name,
    engine,
    readAloudMode,
    voice,
    voiceLocale,
    pitch,
    speechRate,
    baseUrl,
    apiKey,
    model,
    stylePrompt,
    audioFormat,
    urlTemplate,
    headersJson,
    contentType,
    concurrentRate,
  );
}

class TtsSettings {
  const TtsSettings({
    this.engine = TtsEngineType.system,
    this.speechRate = 1.0,
    this.systemVoiceName = '',
    this.systemVoiceLocale = 'zh-CN',
    this.systemPitch = 1.0,
    this.readAloudMode = ReadAloudMode.edgeWebSocket,
    this.edgeVoice = defaultEdgeVoice,
    this.edgePitch = '+0Hz',
    this.httpUrlTemplate = '',
    this.httpHeadersJson = '',
    this.httpContentType = '',
    this.openAiBaseUrl = defaultLocalOpenAiBaseUrl,
    this.openAiApiKey = '',
    this.openAiModel = defaultLocalOpenAiModel,
    this.openAiVoice = defaultLocalOpenAiVoice,
    this.mimoBaseUrl = defaultMimoBaseUrl,
    this.mimoApiKey = '',
    this.mimoModel = defaultMimoModel,
    this.mimoVoice = defaultMimoVoice,
    this.mimoStylePrompt = defaultMimoStylePrompt,
    this.mimoAudioFormat = 'mp3',
    this.profiles = const <TtsProfile>[],
    this.activeProfileId = '',
    this.profilesCustomized = false,
    this.cacheSegments = defaultCacheSegments,
    this.autoPageTurn = true,
    this.backgroundPlay = true,
    this.allowSimultaneousPlay = false,
  });

  static const int defaultCacheSegments = 15;

  static const String defaultEdgeVoice = 'zh-CN-XiaoxiaoNeural';
  static const String defaultLocalOpenAiBaseUrl = 'http://127.0.0.1:8880/v1';
  static const String defaultLocalOpenAiModel = 'kokoro';
  static const String defaultLocalOpenAiVoice = 'zf_xiaoxiao';
  static const String defaultMimoBaseUrl = 'https://api.xiaomimimo.com/v1';
  static const String defaultMimoModel = 'mimo-v2.5-tts';
  static const String defaultMimoVoice = 'mimo_default';
  static const String defaultMimoStylePrompt = '自然流畅、清晰沉稳的有声书旁白语气。';

  static const List<TtsProfile> builtInDefaultProfiles = <TtsProfile>[
    TtsProfile(
      id: 'edge_zh-CN-XiaoxiaoNeural',
      name: '大声朗读-晓晓(女声)',
      engine: TtsEngineType.readAloud,
      readAloudMode: ReadAloudMode.edgeWebSocket,
      voice: defaultEdgeVoice,
      pitch: '+0Hz',
    ),
    TtsProfile(
      id: 'system_default',
      name: '原生-系统语音',
      engine: TtsEngineType.system,
      voiceLocale: 'zh-CN',
      pitch: '1.0',
    ),
  ];

  List<TtsProfile> get effectiveProfiles =>
      profilesCustomized ? profiles : builtInDefaultProfiles;

  bool isProfileActive(TtsProfile profile) {
    if (activeProfileId.isNotEmpty) {
      return profile.id == activeProfileId;
    }
    return profile.engine == engine &&
        (engine != TtsEngineType.readAloud ||
            profile.readAloudMode == readAloudMode);
  }

  TtsSettings applyProfile(
    TtsProfile profile, {
    List<TtsProfile>? updatedProfiles,
    bool? customized,
  }) {
    final nextProfiles = updatedProfiles ?? profiles;
    final nextCustomized = customized ?? profilesCustomized;
    switch (profile.engine) {
      case TtsEngineType.system:
        final parsedPitch = double.tryParse(profile.pitch) ?? systemPitch;
        return copyWith(
          engine: TtsEngineType.system,
          speechRate: profile.speechRate,
          systemVoiceName: profile.voice,
          systemVoiceLocale: profile.voiceLocale.isEmpty
              ? systemVoiceLocale
              : profile.voiceLocale,
          systemPitch: parsedPitch,
          profiles: nextProfiles,
          activeProfileId: profile.id,
          profilesCustomized: nextCustomized,
        );
      case TtsEngineType.readAloud:
        switch (profile.readAloudMode) {
          case ReadAloudMode.edgeWebSocket:
            return copyWith(
              engine: TtsEngineType.readAloud,
              readAloudMode: ReadAloudMode.edgeWebSocket,
              speechRate: profile.speechRate,
              edgeVoice: profile.voice.isEmpty ? edgeVoice : profile.voice,
              edgePitch: profile.pitch.isEmpty ? edgePitch : profile.pitch,
              profiles: nextProfiles,
              activeProfileId: profile.id,
              profilesCustomized: nextCustomized,
            );
          case ReadAloudMode.httpTemplate:
            return copyWith(
              engine: TtsEngineType.readAloud,
              readAloudMode: ReadAloudMode.httpTemplate,
              speechRate: profile.speechRate,
              httpUrlTemplate: profile.urlTemplate,
              httpHeadersJson: profile.headersJson,
              httpContentType: profile.contentType,
              profiles: nextProfiles,
              activeProfileId: profile.id,
              profilesCustomized: nextCustomized,
            );
          case ReadAloudMode.openAiSpeech:
            return copyWith(
              engine: TtsEngineType.readAloud,
              readAloudMode: ReadAloudMode.openAiSpeech,
              speechRate: profile.speechRate,
              openAiBaseUrl: profile.baseUrl.isEmpty
                  ? openAiBaseUrl
                  : profile.baseUrl,
              openAiApiKey: profile.apiKey,
              openAiModel: profile.model.isEmpty ? openAiModel : profile.model,
              openAiVoice: profile.voice.isEmpty ? openAiVoice : profile.voice,
              profiles: nextProfiles,
              activeProfileId: profile.id,
              profilesCustomized: nextCustomized,
            );
        }
      case TtsEngineType.mimo:
        return copyWith(
          engine: TtsEngineType.mimo,
          speechRate: profile.speechRate,
          mimoBaseUrl: profile.baseUrl.isEmpty ? mimoBaseUrl : profile.baseUrl,
          mimoApiKey: profile.apiKey,
          mimoModel: profile.model.isEmpty ? mimoModel : profile.model,
          mimoVoice: profile.voice.isEmpty ? mimoVoice : profile.voice,
          mimoStylePrompt: profile.stylePrompt,
          mimoAudioFormat: profile.audioFormat,
          profiles: nextProfiles,
          activeProfileId: profile.id,
          profilesCustomized: nextCustomized,
        );
    }
  }

  factory TtsSettings.fromJson(Object? raw) {
    if (raw is! Map) return const TtsSettings();
    final json = <String, Object?>{};
    for (final entry in raw.entries) {
      if (entry.key is String) {
        json[entry.key as String] = entry.value;
      }
    }
    final rawProfiles = json['profiles'];
    final parsedProfiles = rawProfiles is List
        ? rawProfiles
              .map(TtsProfile.fromJson)
              .toList(growable: false)
        : const <TtsProfile>[];
    final hasCustomizedKey = json.containsKey('profilesCustomized');
    final customized = hasCustomizedKey
        ? json['profilesCustomized'] == true
        : parsedProfiles.isNotEmpty;
    return TtsSettings(
      engine: _enum(TtsEngineType.values, json['engine'], TtsEngineType.system),
      speechRate: _double(json['speechRate'], 1.0).clamp(0.5, 2.5),
      systemVoiceName: _string(json['systemVoiceName']),
      systemVoiceLocale: _string(json['systemVoiceLocale'], 'zh-CN'),
      systemPitch: _double(json['systemPitch'], 1.0).clamp(0.5, 2.0),
      readAloudMode: _enum(
        ReadAloudMode.values,
        json['readAloudMode'],
        ReadAloudMode.edgeWebSocket,
      ),
      edgeVoice: _nonEmpty(json['edgeVoice'], defaultEdgeVoice),
      edgePitch: _nonEmpty(json['edgePitch'], '+0Hz'),
      httpUrlTemplate: _string(json['httpUrlTemplate']),
      httpHeadersJson: _string(json['httpHeadersJson']),
      httpContentType: _string(json['httpContentType']),
      openAiBaseUrl: _string(json['openAiBaseUrl'], defaultLocalOpenAiBaseUrl),
      openAiApiKey: _string(json['openAiApiKey']),
      openAiModel: _nonEmpty(json['openAiModel'], defaultLocalOpenAiModel),
      openAiVoice: _nonEmpty(json['openAiVoice'], defaultLocalOpenAiVoice),
      mimoBaseUrl: _nonEmpty(json['mimoBaseUrl'], defaultMimoBaseUrl),
      mimoApiKey: _string(json['mimoApiKey']),
      mimoModel: _nonEmpty(json['mimoModel'], defaultMimoModel),
      mimoVoice: _nonEmpty(json['mimoVoice'], defaultMimoVoice),
      mimoStylePrompt: _string(
        json['mimoStylePrompt'],
        defaultMimoStylePrompt,
      ),
      mimoAudioFormat: json['mimoAudioFormat'] == 'wav' ? 'wav' : 'mp3',
      profiles: parsedProfiles,
      activeProfileId: _string(json['activeProfileId']),
      profilesCustomized: customized,
      cacheSegments: _int(
        json['cacheSegments'],
        defaultCacheSegments,
      ).clamp(0, 50),
      autoPageTurn: json['autoPageTurn'] != false,
      backgroundPlay: json['backgroundPlay'] != false,
      allowSimultaneousPlay: json['allowSimultaneousPlay'] == true,
    );
  }

  final TtsEngineType engine;
  final double speechRate;
  final String systemVoiceName;
  final String systemVoiceLocale;
  final double systemPitch;
  final ReadAloudMode readAloudMode;
  final String edgeVoice;
  final String edgePitch;
  final String httpUrlTemplate;
  final String httpHeadersJson;
  final String httpContentType;
  final String openAiBaseUrl;
  final String openAiApiKey;
  final String openAiModel;
  final String openAiVoice;
  final String mimoBaseUrl;
  final String mimoApiKey;
  final String mimoModel;
  final String mimoVoice;
  final String mimoStylePrompt;
  final String mimoAudioFormat;
  final List<TtsProfile> profiles;
  final String activeProfileId;
  final bool profilesCustomized;
  final int cacheSegments;
  final bool autoPageTurn;
  final bool backgroundPlay;
  final bool allowSimultaneousPlay;

  Map<String, Object?> toJson() => <String, Object?>{
    'engine': engine.name,
    'speechRate': speechRate,
    'systemVoiceName': systemVoiceName,
    'systemVoiceLocale': systemVoiceLocale,
    'systemPitch': systemPitch,
    'readAloudMode': readAloudMode.name,
    'edgeVoice': edgeVoice,
    'edgePitch': edgePitch,
    'httpUrlTemplate': httpUrlTemplate,
    'httpHeadersJson': httpHeadersJson,
    'httpContentType': httpContentType,
    'openAiBaseUrl': openAiBaseUrl,
    'openAiApiKey': openAiApiKey,
    'openAiModel': openAiModel,
    'openAiVoice': openAiVoice,
    'mimoBaseUrl': mimoBaseUrl,
    'mimoApiKey': mimoApiKey,
    'mimoModel': mimoModel,
    'mimoVoice': mimoVoice,
    'mimoStylePrompt': mimoStylePrompt,
    'mimoAudioFormat': mimoAudioFormat,
    'profiles': profiles.map((p) => p.toJson()).toList(growable: false),
    'activeProfileId': activeProfileId,
    'profilesCustomized': profilesCustomized,
    'cacheSegments': cacheSegments,
    'autoPageTurn': autoPageTurn,
    'backgroundPlay': backgroundPlay,
    'allowSimultaneousPlay': allowSimultaneousPlay,
  };

  TtsSettings copyWith({
    TtsEngineType? engine,
    double? speechRate,
    String? systemVoiceName,
    String? systemVoiceLocale,
    double? systemPitch,
    ReadAloudMode? readAloudMode,
    String? edgeVoice,
    String? edgePitch,
    String? httpUrlTemplate,
    String? httpHeadersJson,
    String? httpContentType,
    String? openAiBaseUrl,
    String? openAiApiKey,
    String? openAiModel,
    String? openAiVoice,
    String? mimoBaseUrl,
    String? mimoApiKey,
    String? mimoModel,
    String? mimoVoice,
    String? mimoStylePrompt,
    String? mimoAudioFormat,
    List<TtsProfile>? profiles,
    String? activeProfileId,
    bool? profilesCustomized,
    int? cacheSegments,
    bool? autoPageTurn,
    bool? backgroundPlay,
    bool? allowSimultaneousPlay,
  }) {
    return TtsSettings(
      engine: engine ?? this.engine,
      speechRate: (speechRate ?? this.speechRate).clamp(0.5, 2.5),
      systemVoiceName: systemVoiceName ?? this.systemVoiceName,
      systemVoiceLocale: systemVoiceLocale ?? this.systemVoiceLocale,
      systemPitch: (systemPitch ?? this.systemPitch).clamp(0.5, 2.0),
      readAloudMode: readAloudMode ?? this.readAloudMode,
      edgeVoice: edgeVoice ?? this.edgeVoice,
      edgePitch: edgePitch ?? this.edgePitch,
      httpUrlTemplate: httpUrlTemplate ?? this.httpUrlTemplate,
      httpHeadersJson: httpHeadersJson ?? this.httpHeadersJson,
      httpContentType: httpContentType ?? this.httpContentType,
      openAiBaseUrl: openAiBaseUrl ?? this.openAiBaseUrl,
      openAiApiKey: openAiApiKey ?? this.openAiApiKey,
      openAiModel: openAiModel ?? this.openAiModel,
      openAiVoice: openAiVoice ?? this.openAiVoice,
      mimoBaseUrl: mimoBaseUrl ?? this.mimoBaseUrl,
      mimoApiKey: mimoApiKey ?? this.mimoApiKey,
      mimoModel: mimoModel ?? this.mimoModel,
      mimoVoice: mimoVoice ?? this.mimoVoice,
      mimoStylePrompt: mimoStylePrompt ?? this.mimoStylePrompt,
      mimoAudioFormat: mimoAudioFormat ?? this.mimoAudioFormat,
      profiles: profiles ?? this.profiles,
      activeProfileId: activeProfileId ?? this.activeProfileId,
      profilesCustomized: profilesCustomized ?? this.profilesCustomized,
      cacheSegments: (cacheSegments ?? this.cacheSegments).clamp(0, 50),
      autoPageTurn: autoPageTurn ?? this.autoPageTurn,
      backgroundPlay: backgroundPlay ?? this.backgroundPlay,
      allowSimultaneousPlay:
          allowSimultaneousPlay ?? this.allowSimultaneousPlay,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is TtsSettings &&
            other.engine == engine &&
            other.speechRate == speechRate &&
            other.systemVoiceName == systemVoiceName &&
            other.systemVoiceLocale == systemVoiceLocale &&
            other.systemPitch == systemPitch &&
            other.readAloudMode == readAloudMode &&
            other.edgeVoice == edgeVoice &&
            other.edgePitch == edgePitch &&
            other.httpUrlTemplate == httpUrlTemplate &&
            other.httpHeadersJson == httpHeadersJson &&
            other.httpContentType == httpContentType &&
            other.openAiBaseUrl == openAiBaseUrl &&
            other.openAiApiKey == openAiApiKey &&
            other.openAiModel == openAiModel &&
            other.openAiVoice == openAiVoice &&
            other.mimoBaseUrl == mimoBaseUrl &&
            other.mimoApiKey == mimoApiKey &&
            other.mimoModel == mimoModel &&
            other.mimoVoice == mimoVoice &&
            other.mimoStylePrompt == mimoStylePrompt &&
            other.mimoAudioFormat == mimoAudioFormat &&
            other.activeProfileId == activeProfileId &&
            other.profilesCustomized == profilesCustomized &&
            other.cacheSegments == cacheSegments &&
            other.autoPageTurn == autoPageTurn &&
            other.backgroundPlay == backgroundPlay &&
            other.allowSimultaneousPlay == allowSimultaneousPlay &&
            _listEquals(other.profiles, profiles);
  }

  @override
  int get hashCode => Object.hash(
    engine,
    speechRate,
    systemVoiceName,
    systemVoiceLocale,
    systemPitch,
    readAloudMode,
    edgeVoice,
    edgePitch,
    httpUrlTemplate,
    httpHeadersJson,
    httpContentType,
    activeProfileId,
    profilesCustomized,
    Object.hashAll(profiles),
    Object.hash(
      openAiBaseUrl,
      openAiApiKey,
      openAiModel,
      openAiVoice,
      mimoBaseUrl,
      mimoApiKey,
      mimoModel,
      mimoVoice,
      mimoStylePrompt,
      mimoAudioFormat,
      cacheSegments,
      autoPageTurn,
      backgroundPlay,
      allowSimultaneousPlay,
    ),
  );
}

bool _listEquals<T>(List<T> a, List<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

T _enum<T extends Enum>(List<T> values, Object? raw, T fallback) {
  if (raw is String) {
    for (final item in values) {
      if (item.name == raw) return item;
    }
  }
  return fallback;
}

int _int(Object? raw, int fallback) =>
    raw is num ? raw.toInt() : fallback;

double _double(Object? raw, double fallback) =>
    raw is num ? raw.toDouble() : fallback;

String _string(Object? raw, [String fallback = '']) =>
    raw is String ? raw : fallback;

String _nonEmpty(Object? raw, String fallback) =>
    raw is String && raw.trim().isNotEmpty ? raw.trim() : fallback;
