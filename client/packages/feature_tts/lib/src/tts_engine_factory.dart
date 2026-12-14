import 'dart:convert';

import 'package:core_domain/core_domain.dart';
import 'package:core_network/core_network.dart';
import 'package:feature_tts/src/mimo_tts_engine.dart';
import 'package:feature_tts/src/read_aloud_edge_engine.dart';
import 'package:feature_tts/src/system_tts_engine.dart';
import 'package:feature_tts/src/tts_engine_port.dart';

typedef TtsVoiceOption = ({String id, String label});

typedef TtsVoiceCatalogItem = ({
  String id,
  String displayName,
  String profileName,
  String gender,
  String description,
});

typedef LocalTtsPreset = ({
  String label,
  String baseUrl,
  String model,
  String voice,
  String note,
});

const List<TtsVoiceCatalogItem> edgeChineseVoiceCatalog = <TtsVoiceCatalogItem>[
  (
    id: 'zh-CN-XiaoxiaoNeural',
    displayName: '晓晓 (女声)',
    profileName: '大声朗读-晓晓(女声)',
    gender: 'female',
    description: '普通话 · zh-CN-XiaoxiaoNeural — 默认推荐女声，温柔明亮，阅读通用场景',
  ),
  (
    id: 'zh-CN-XiaoyiNeural',
    displayName: '晓伊 (女声)',
    profileName: '大声朗读-晓伊(女声)',
    gender: 'female',
    description: '普通话 · zh-CN-XiaoyiNeural — 成熟知性女声',
  ),
  (
    id: 'zh-CN-YunxiNeural',
    displayName: '云希 (男声)',
    profileName: '大声朗读-云希(男声)',
    gender: 'male',
    description: '普通话 · zh-CN-YunxiNeural — 男声推荐，温润青年感，叙事自然',
  ),
  (
    id: 'zh-CN-YunyangNeural',
    displayName: '云扬 (男声)',
    profileName: '大声朗读-云扬(男声)',
    gender: 'male',
    description: '普通话 · zh-CN-YunyangNeural — 标准新闻播报腔，咬字清晰',
  ),
  (
    id: 'zh-CN-YunjianNeural',
    displayName: '云健 (男声)',
    profileName: '大声朗读-云健(男声)',
    gender: 'male',
    description: '普通话 · zh-CN-YunjianNeural — 稳健成熟男声',
  ),
  (
    id: 'zh-CN-YunxiaNeural',
    displayName: '云夏 (男声)',
    profileName: '大声朗读-云夏(男声)',
    gender: 'male',
    description: '普通话 · zh-CN-YunxiaNeural — 活泼少年音色',
  ),
  (
    id: 'zh-CN-XiaomoNeural',
    displayName: '晓墨 (女声)',
    profileName: '大声朗读-晓墨(女声)',
    gender: 'female',
    description: '普通话 · zh-CN-XiaomoNeural — 情感细腻，适合小说叙事',
  ),
  (
    id: 'zh-CN-XiaoqiuNeural',
    displayName: '晓秋 (女声)',
    profileName: '大声朗读-晓秋(女声)',
    gender: 'female',
    description: '普通话 · zh-CN-XiaoqiuNeural — 温和知性，适合慢读散文',
  ),
  (
    id: 'zh-CN-XiaohanNeural',
    displayName: '晓涵 (女声)',
    profileName: '大声朗读-晓涵(女声)',
    gender: 'female',
    description: '普通话 · zh-CN-XiaohanNeural — 抒情甜美，情感表现丰富',
  ),
  (
    id: 'zh-CN-YunfengNeural',
    displayName: '云枫 (男声)',
    profileName: '大声朗读-云枫(男声)',
    gender: 'male',
    description: '普通话 · zh-CN-YunfengNeural — 沉稳醇厚男声',
  ),
  (
    id: 'zh-CN-liaoning-XiaobeiNeural',
    displayName: '晓北 (东北话)',
    profileName: '大声朗读-晓北(东北话)',
    gender: 'female',
    description: '方言 · zh-CN-liaoning-XiaobeiNeural — 轻松生动东北方言音色',
  ),
];

const List<TtsVoiceCatalogItem> mimoVoiceCatalog = <TtsVoiceCatalogItem>[
  (
    id: 'mimo_default',
    displayName: 'MiMo 默认',
    profileName: 'MiMo-默认',
    gender: 'neutral',
    description: 'mimo_default — 小米 MiMo 默认音色，支持风格提示词控制',
  ),
  (
    id: '冰糖',
    displayName: '冰糖 (女声)',
    profileName: 'MiMo-冰糖',
    gender: 'female',
    description: '预设音色 · 冰糖 — 清亮甜美声线',
  ),
  (
    id: '茉莉',
    displayName: '茉莉 (女声)',
    profileName: 'MiMo-茉莉',
    gender: 'female',
    description: '预设音色 · 茉莉 — 温柔舒缓声线',
  ),
  (
    id: '苏打',
    displayName: '苏打',
    profileName: 'MiMo-苏打',
    gender: 'neutral',
    description: '预设音色 · 苏打 — 轻快明朗声线',
  ),
  (
    id: '白桦',
    displayName: '白桦 (男声)',
    profileName: 'MiMo-白桦',
    gender: 'male',
    description: '预设音色 · 白桦 — 沉稳温暖男声',
  ),
  (
    id: 'Mia',
    displayName: 'Mia',
    profileName: 'MiMo-Mia',
    gender: 'female',
    description: '预设音色 · Mia — 自然流畅双语女声',
  ),
  (
    id: 'Chloe',
    displayName: 'Chloe',
    profileName: 'MiMo-Chloe',
    gender: 'female',
    description: '预设音色 · Chloe — 知性清晰声线',
  ),
  (
    id: 'Milo',
    displayName: 'Milo',
    profileName: 'MiMo-Milo',
    gender: 'male',
    description: '预设音色 · Milo — 温和青年男声',
  ),
  (
    id: 'Dean',
    displayName: 'Dean',
    profileName: 'MiMo-Dean',
    gender: 'male',
    description: '预设音色 · Dean — 稳重旁白男声',
  ),
];

const List<TtsVoiceOption> edgePresetVoices = <TtsVoiceOption>[
  (id: 'zh-CN-XiaoxiaoNeural', label: '晓晓 (女声·自然)'),
  (id: 'zh-CN-YunxiNeural', label: '云希 (男声·旁白)'),
  (id: 'zh-CN-YunjianNeural', label: '云健 (男声·沉稳)'),
  (id: 'zh-CN-XiaoyiNeural', label: '晓伊 (女声·轻快)'),
  (id: 'zh-CN-YunxiaNeural', label: '云夏 (少年音)'),
  (id: 'zh-CN-liaoning-XiaobeiNeural', label: '晓北 (东北方言)'),
];

const List<String> mimoPresetModels = <String>[
  'mimo-v2.5-tts',
  'mimo-v2-tts',
  'mimo-v2.5-tts-voicedesign',
];

const List<TtsVoiceOption> mimoPresetVoices = <TtsVoiceOption>[
  (id: 'mimo_default', label: '默认'),
  (id: '冰糖', label: '冰糖'),
  (id: '茉莉', label: '茉莉'),
  (id: '苏打', label: '苏打'),
  (id: '白桦', label: '白桦'),
  (id: 'Mia', label: 'Mia'),
  (id: 'Chloe', label: 'Chloe'),
  (id: 'Milo', label: 'Milo'),
  (id: 'Dean', label: 'Dean'),
];

const List<LocalTtsPreset> localOpenAiTtsPresets = <LocalTtsPreset>[
  (
    label: 'Kokoro-FastAPI',
    baseUrl: 'http://127.0.0.1:8880/v1',
    model: 'kokoro',
    voice: 'zf_xiaoxiao',
    note: '82M 轻量开源模型，中英自然，CPU 即可实时',
  ),
  (
    label: 'Speaches / Piper',
    baseUrl: 'http://127.0.0.1:8000/v1',
    model: 'speaches-ai/Kokoro-82M-v1.0-ONNX',
    voice: 'zf_xiaobei',
    note: 'OpenAI 兼容本地网关，支持 Kokoro / Piper',
  ),
  (
    label: 'CosyVoice / ChatTTS 网关',
    baseUrl: 'http://127.0.0.1:9880/v1',
    model: 'tts-1',
    voice: '中文女',
    note: '本地显卡/PC 服务端部署，情感与克隆表现强',
  ),
];

Map<String, String> parseTtsHeadersJson(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return const <String, String>{};
  try {
    final decoded = jsonDecode(trimmed);
    if (decoded is! Map) return const <String, String>{};
    final result = <String, String>{};
    for (final entry in decoded.entries) {
      if (entry.key != null && entry.value != null) {
        final k = entry.key.toString().trim();
        if (k.isNotEmpty) {
          result[k] = entry.value.toString();
        }
      }
    }
    return result;
  } catch (_) {
    return const <String, String>{};
  }
}

TtsEnginePort createTtsEngine(
  TtsSettings settings, {
  HttpClientPort? httpClient,
}) {
  switch (settings.engine) {
    case TtsEngineType.system:
      return SystemTtsEngine(
        voiceName: settings.systemVoiceName,
        voiceLocale: settings.systemVoiceLocale,
        pitch: settings.systemPitch,
      );
    case TtsEngineType.readAloud:
      switch (settings.readAloudMode) {
        case ReadAloudMode.edgeWebSocket:
          return ReadAloudEdgeEngine(
            voice: settings.edgeVoice,
            pitch: settings.edgePitch,
          );
        case ReadAloudMode.httpTemplate:
          return HttpTtsEngine(
            urlTemplate: settings.httpUrlTemplate,
            headers: parseTtsHeadersJson(settings.httpHeadersJson),
            contentType: settings.httpContentType,
            openAiSpeechMode: false,
            httpClient: httpClient,
          );
        case ReadAloudMode.openAiSpeech:
          return HttpTtsEngine(
            urlTemplate: settings.openAiBaseUrl,
            openAiSpeechMode: true,
            openAiApiKey: settings.openAiApiKey,
            openAiModel: settings.openAiModel,
            openAiVoice: settings.openAiVoice,
            httpClient: httpClient,
          );
      }
    case TtsEngineType.mimo:
      return MimoTtsEngine(
        baseUrl: settings.mimoBaseUrl,
        apiKey: settings.mimoApiKey,
        model: settings.mimoModel,
        voice: settings.mimoVoice,
        stylePrompt: settings.mimoStylePrompt,
        audioFormat: settings.mimoAudioFormat,
        httpClient: httpClient,
      );
  }
}
