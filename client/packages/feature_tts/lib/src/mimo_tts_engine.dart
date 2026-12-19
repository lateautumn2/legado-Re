import 'dart:async';
import 'dart:convert';

import 'package:audioplayers/audioplayers.dart';
import 'package:core_network/core_network.dart';
import 'package:feature_tts/src/tts_audio_helpers.dart';
import 'package:feature_tts/src/tts_engine_port.dart';
import 'package:flutter/services.dart';

/// Xiaomi MiMo TTS API engine (`mimo-v2.5-tts` / `mimo-v2-tts`).
class MimoTtsEngine
    implements TtsEnginePort, TtsPrefetchCapable, TtsAudioSessionCapable {
  MimoTtsEngine({
    required this.apiKey,
    this.baseUrl = 'https://api.xiaomimimo.com/v1',
    this.model = 'mimo-v2.5-tts',
    this.voice = 'mimo_default',
    this.stylePrompt = '',
    this.audioFormat = 'mp3',
    this.httpClient,
    AudioPlayer? player,
  }) : _injectedPlayer = player;

  final String apiKey;
  final String baseUrl;
  final String model;
  final String voice;
  final String stylePrompt;
  final String audioFormat;
  final HttpClientPort? httpClient;
  final AudioPlayer? _injectedPlayer;

  AudioPlayer? _ownedPlayer;
  VoidCallback? _onCompletion;
  ValueChanged<String>? _onError;
  StreamSubscription<void>? _completeSub;
  int _speakToken = 0;
  final TtsAudioByteCache _byteCache = TtsAudioByteCache();
  bool _backgroundPlay = true;
  bool _allowSimultaneousPlay = false;

  @override
  TtsEngineKind get kind => TtsEngineKind.mimoTts;

  @override
  void setCompletionHandler(VoidCallback? handler) {
    _onCompletion = handler;
  }

  @override
  void setErrorHandler(ValueChanged<String>? handler) {
    _onError = handler;
  }

  String _resolveEndpoint() {
    final trimmed = baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    final effective = trimmed.isEmpty ? 'https://api.xiaomimimo.com/v1' : trimmed;
    if (effective.endsWith('/chat/completions')) {
      return effective;
    }
    return '$effective/chat/completions';
  }

  NetworkRequest buildRequest(String text) {
    final style = stylePrompt.trim();
    final fmt = audioFormat == 'wav' ? 'wav' : 'mp3';
    final effectiveModel = model.trim().isEmpty ? 'mimo-v2.5-tts' : model.trim();
    final effectiveVoice = voice.trim().isEmpty ? 'mimo_default' : voice.trim();

    return NetworkRequest(
      url: _resolveEndpoint(),
      method: 'POST',
      headers: <String, String>{
        'Content-Type': 'application/json',
        'Authorization': 'Bearer ${apiKey.trim()}',
      },
      body: jsonEncode(<String, Object?>{
        'model': effectiveModel,
        'messages': <Map<String, String>>[
          if (style.isNotEmpty)
            <String, String>{'role': 'user', 'content': style},
          <String, String>{'role': 'assistant', 'content': text},
        ],
        'audio': <String, String>{
          'format': fmt,
          'voice': effectiveVoice,
        },
      }),
      timeout: const Duration(seconds: 30),
    );
  }

  static Uint8List decodeAudioFromCompletionJson(String body) {
    final decoded = jsonDecode(body);
    if (decoded is! Map) {
      throw const FormatException('Mimo 返回体格式无效');
    }
    final err = decoded['error'];
    if (err is Map && err['message'] != null) {
      throw StateError('Mimo 接口错误: ${err['message']}');
    }
    final choices = decoded['choices'];
    if (choices is! List || choices.isEmpty) {
      throw const FormatException('Mimo 响应缺少 choices');
    }
    final first = choices.first;
    final message = first is Map ? first['message'] : null;
    final audio = message is Map ? message['audio'] : null;
    final data = audio is Map ? audio['data'] : null;
    if (data is! String || data.trim().isEmpty) {
      throw const FormatException('Mimo 响应缺少音频数据 audio.data');
    }
    return base64Decode(data.trim());
  }

  DioHttpClient? _ownedHttpClient;

  Future<Uint8List> synthesize(String text) async {
    final normalized = normalizeTtsText(text);
    if (!hasSpeakableTtsText(normalized)) {
      return Uint8List(0);
    }
    if (apiKey.trim().isEmpty) {
      throw StateError('请先在 TTS 管理中配置 Mimo API Key');
    }
    final key = '$baseUrl|$model|$voice|$stylePrompt|$audioFormat|$normalized';
    return _byteCache.getOrLoad(key, () async {
      final client = httpClient ?? (_ownedHttpClient ??= DioHttpClient());
      final response = await client.send(buildRequest(normalized));
      if (!response.isSuccessful) {
        var detail = '状态码 ${response.statusCode}';
        try {
          final parsed = jsonDecode(response.body);
          if (parsed is Map && parsed['error'] is Map) {
            final msg = (parsed['error'] as Map)['message'];
            if (msg is String && msg.trim().isNotEmpty) {
              detail = msg.trim();
            }
          }
        } catch (_) {}
        throw StateError('Mimo 请求失败: $detail');
      }
      final bytes = decodeAudioFromCompletionJson(response.body);
      if (bytes.isEmpty) {
        throw StateError('Mimo 返回空音频');
      }
      return bytes;
    });
  }

  @override
  Future<void> prefetch(String text, {double rate = 1.0}) async {
    try {
      await synthesize(text);
    } catch (_) {}
  }

  @override
  Future<void> configureAudioSession({
    required bool backgroundPlay,
    required bool allowSimultaneousPlay,
  }) async {
    _backgroundPlay = backgroundPlay;
    _allowSimultaneousPlay = allowSimultaneousPlay;
    await applyTtsAudioContext(
      _injectedPlayer ?? _ownedPlayer,
      backgroundPlay: backgroundPlay,
      allowSimultaneousPlay: allowSimultaneousPlay,
    );
  }

  AudioPlayer? _ensurePlayer() {
    if (_injectedPlayer != null) {
      return _injectedPlayer;
    }
    if (_ownedPlayer != null) {
      return _ownedPlayer;
    }
    AudioPlayer? created;
    runZonedGuarded(
      () {
        created = AudioPlayer();
        _ownedPlayer = created;
      },
      (_, _) {
        // Ignore GlobalAudioScope channel error in headless tests.
      },
    );
    return created;
  }

  @override
  Future<void> speak(String text, {double rate = 1.0}) async {
    final token = ++_speakToken;
    final normalized = normalizeTtsText(text);
    if (!hasSpeakableTtsText(normalized)) {
      scheduleMicrotask(() {
        if (token == _speakToken) {
          _onCompletion?.call();
        }
      });
      return;
    }
    final player = _ensurePlayer();
    if (player == null) {
      return;
    }
    try {
      _completeSub ??= player.onPlayerComplete.listen((_) {
        _onCompletion?.call();
      });
      await applyTtsAudioContext(
        player,
        backgroundPlay: _backgroundPlay,
        allowSimultaneousPlay: _allowSimultaneousPlay,
      );
      final bytes = await synthesize(normalized);
      if (token != _speakToken) {
        return;
      }
      if (bytes.isEmpty) {
        _onCompletion?.call();
        return;
      }
      await player.setPlaybackRate(rate.clamp(0.5, 2.0));
      await player.play(BytesSource(bytes));
    } on MissingPluginException {
      // Ignore missing audio plugin in tests.
    } on PlatformException catch (error) {
      if (token == _speakToken) {
        _onError?.call('Mimo 音频播放失败: ${error.message ?? error.code}');
      }
    } catch (error) {
      if (token == _speakToken) {
        _onError?.call('$error');
      }
    }
  }

  @override
  Future<void> pause() async {
    _speakToken++;
    try {
      await _ownedPlayer?.pause();
      await _injectedPlayer?.pause();
    } on MissingPluginException {
      // Ignore missing audio plugin in tests.
    } catch (_) {}
  }

  @override
  Future<void> stop() async {
    _speakToken++;
    try {
      await _ownedPlayer?.stop();
      await _injectedPlayer?.stop();
    } on MissingPluginException {
      // Ignore missing audio plugin in tests.
    } catch (_) {}
  }

  @override
  Future<void> dispose() async {
    _speakToken++;
    _byteCache.clear();
    _onCompletion = null;
    _onError = null;
    await _completeSub?.cancel();
    _completeSub = null;
    try {
      await _ownedPlayer?.dispose();
    } on MissingPluginException {
      // Ignore missing audio plugin in tests.
    } catch (_) {}
    _ownedPlayer = null;
    _ownedHttpClient?.close(force: true);
    _ownedHttpClient = null;
  }
}
