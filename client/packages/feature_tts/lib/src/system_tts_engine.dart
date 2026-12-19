import 'dart:async';
import 'dart:convert';

import 'package:audioplayers/audioplayers.dart';
import 'package:core_network/core_network.dart';
import 'package:feature_tts/src/tts_audio_helpers.dart';
import 'package:feature_tts/src/tts_engine_port.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';

class SystemTtsEngine implements TtsEnginePort {
  SystemTtsEngine({
    FlutterTts? tts,
    this.voiceName = '',
    this.voiceLocale = 'zh-CN',
    this.pitch = 1.0,
  }) : _tts = tts ?? FlutterTts();

  final FlutterTts _tts;
  final String voiceName;
  final String voiceLocale;
  final double pitch;

  bool _initialized = false;
  VoidCallback? _onCompletion;
  ValueChanged<String>? _onError;
  int _speakToken = 0;

  @override
  TtsEngineKind get kind => TtsEngineKind.systemTts;

  @override
  void setCompletionHandler(VoidCallback? handler) {
    _onCompletion = handler;
  }

  @override
  void setErrorHandler(ValueChanged<String>? handler) {
    _onError = handler;
  }

  static Future<List<SystemVoiceInfo>> listSystemVoices([
    FlutterTts? tts,
  ]) async {
    final client = tts ?? FlutterTts();
    try {
      final raw = await client.getVoices;
      if (raw is! List) return const <SystemVoiceInfo>[];
      final voices = <SystemVoiceInfo>[];
      final seen = <String>{};
      for (final item in raw) {
        if (item is! Map) continue;
        final name = (item['name'] ?? '').toString().trim();
        final locale = (item['locale'] ?? '').toString().trim();
        if (name.isEmpty) continue;
        final key = '$locale|$name';
        if (seen.add(key)) {
          voices.add((name: name, locale: locale));
        }
      }
      voices.sort((a, b) {
        final aZh = a.locale.toLowerCase().startsWith('zh');
        final bZh = b.locale.toLowerCase().startsWith('zh');
        if (aZh != bZh) return aZh ? -1 : 1;
        final locCmp = a.locale.compareTo(b.locale);
        return locCmp != 0 ? locCmp : a.name.compareTo(b.name);
      });
      return voices;
    } on MissingPluginException {
      return const <SystemVoiceInfo>[];
    } on PlatformException {
      return const <SystemVoiceInfo>[];
    } catch (_) {
      return const <SystemVoiceInfo>[];
    }
  }

  Future<void> _ensureInitialized() async {
    if (_initialized) {
      return;
    }
    try {
      final targetLocale = voiceLocale.trim().isEmpty ? 'zh-CN' : voiceLocale;
      if (voiceName.trim().isNotEmpty) {
        await _tts.setVoice(<String, String>{
          'name': voiceName.trim(),
          'locale': targetLocale,
        });
      } else {
        await _tts.setLanguage(targetLocale);
      }
      await _tts.setPitch(pitch.clamp(0.5, 2.0));
      await _tts.setVolume(1.0);
      _tts.setCompletionHandler(() {
        _onCompletion?.call();
      });
      _tts.setErrorHandler((msg) {
        _onError?.call('原生 TTS 失败: $msg');
      });
      _initialized = true;
    } on MissingPluginException {
      _initialized = true;
      // Headless tests or unsupported desktop environments.
    } on PlatformException catch (error) {
      _onError?.call('原生 TTS 初始化失败: ${error.message ?? error.code}');
    } catch (_) {}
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
    await _ensureInitialized();
    if (token != _speakToken) {
      return;
    }
    final mappedRate = (rate * 0.5).clamp(0.15, 1.0);
    try {
      await _tts.setSpeechRate(mappedRate);
      await _tts.speak(normalized);
    } on MissingPluginException {
      // Ignore in widget tests where platform channel is not registered.
    } on PlatformException catch (error) {
      if (token == _speakToken) {
        _onError?.call('原生 TTS 播放失败: ${error.message ?? error.code}');
      }
    } catch (error) {
      if (token == _speakToken) {
        _onError?.call('原生 TTS 异常: $error');
      }
    }
  }

  @override
  Future<void> pause() async {
    _speakToken++;
    try {
      await _tts.pause();
    } on MissingPluginException {
      // Ignore missing plugin in headless tests.
    } on PlatformException {
      // Ignore platform pause errors.
    } catch (_) {}
  }

  @override
  Future<void> stop() async {
    _speakToken++;
    try {
      await _tts.stop();
    } on MissingPluginException {
      // Ignore missing plugin in headless tests.
    } on PlatformException {
      // Ignore platform stop errors.
    } catch (_) {}
  }

  @override
  Future<void> dispose() async {
    _speakToken++;
    _onCompletion = null;
    _onError = null;
    await stop();
  }
}

class HttpTtsEngine
    implements TtsEnginePort, TtsPrefetchCapable, TtsAudioSessionCapable {
  HttpTtsEngine({
    required this.urlTemplate,
    this.headers = const <String, String>{},
    this.contentType = '',
    this.openAiSpeechMode = false,
    this.openAiApiKey = '',
    this.openAiModel = 'kokoro',
    this.openAiVoice = 'zf_xiaoxiao',
    this.httpClient,
    AudioPlayer? player,
  }) : _injectedPlayer = player;

  final String urlTemplate;
  final Map<String, String> headers;
  final String contentType;
  final bool openAiSpeechMode;
  final String openAiApiKey;
  final String openAiModel;
  final String openAiVoice;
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
  TtsEngineKind get kind => TtsEngineKind.httpTts;

  @override
  void setCompletionHandler(VoidCallback? handler) {
    _onCompletion = handler;
  }

  @override
  void setErrorHandler(ValueChanged<String>? handler) {
    _onError = handler;
  }

  static final RegExp _encodedTextPattern = RegExp(
    r'\{\{\s*(?:java\.encodeURI|encodeURIComponent|encodeURI)\(\s*speakText\s*\)\s*\}\}',
  );
  static final RegExp _mustachePattern = RegExp(r'\{\{(.*?)\}\}');

  static String? _resolveMimeType(String rawContentType) {
    final lower = rawContentType.trim().toLowerCase();
    if (lower.isEmpty) return 'audio/mpeg';
    if (lower.contains('wav')) return 'audio/wav';
    if (lower.contains('ogg') || lower.contains('opus')) return 'audio/ogg';
    if (lower.contains('aac')) return 'audio/aac';
    if (lower.contains('flac')) return 'audio/flac';
    if (lower.contains('mp3') || lower.contains('mpeg')) return 'audio/mpeg';
    return null;
  }

  static String _substituteTemplate(
    String input, {
    required String text,
    required int speakSpeed,
    required bool encodeBareText,
    required bool jsonEscapeBareText,
  }) {
    var out = input.replaceAll(_encodedTextPattern, Uri.encodeComponent(text));
    final bareReplacement = encodeBareText
        ? Uri.encodeComponent(text)
        : jsonEscapeBareText
        ? _escapeJsonStringContent(text)
        : text;
    out = out.replaceAllMapped(_mustachePattern, (match) {
      final expr = (match.group(1) ?? '').trim();
      if (expr == 'speakText') {
        return bareReplacement;
      }
      if (expr == 'speakSpeed') {
        return speakSpeed.toString();
      }
      if (expr.contains('speakSpeed')) {
        final evaluated = _evalSpeakSpeedExpr(expr, speakSpeed);
        if (evaluated != null) {
          return evaluated;
        }
      }
      return match.group(0) ?? '';
    });
    return out;
  }

  static String _escapeJsonStringContent(String raw) {
    final encoded = jsonEncode(raw);
    return encoded.substring(1, encoded.length - 1);
  }

  static Object? _substituteBodyNode(
    Object? node, {
    required String text,
    required int speakSpeed,
  }) {
    if (node is String) {
      return _substituteTemplate(
        node,
        text: text,
        speakSpeed: speakSpeed,
        encodeBareText: false,
        jsonEscapeBareText: false,
      );
    }
    if (node is Map) {
      return <String, Object?>{
        for (final entry in node.entries)
          entry.key.toString(): _substituteBodyNode(
            entry.value,
            text: text,
            speakSpeed: speakSpeed,
          ),
      };
    }
    if (node is List) {
      return <Object?>[
        for (final item in node)
          _substituteBodyNode(item, text: text, speakSpeed: speakSpeed),
      ];
    }
    return node;
  }

  static String? _evalSpeakSpeedExpr(String rawExpr, int speakSpeed) {
    final normalized = rawExpr
        .replaceAll('Math.round', '')
        .replaceAll('parseInt', '')
        .replaceAll('speakSpeed', speakSpeed.toString())
        .replaceAll(' ', '');
    final parser = _ArithmeticExprParser(normalized);
    final value = parser.parse();
    if (value == null || value.isNaN || value.isInfinite) {
      return null;
    }
    if ((value - value.roundToDouble()).abs() < 1e-9) {
      return value.round().toString();
    }
    return value.toString();
  }

  NetworkRequest buildRequest(String text, {double rate = 1.0}) {
    if (openAiSpeechMode) {
      final trimmedBase = urlTemplate.trim().replaceAll(RegExp(r'/+$'), '');
      final endpoint = trimmedBase.endsWith('/audio/speech')
          ? trimmedBase
          : '$trimmedBase/audio/speech';
      final mergedHeaders = <String, String>{
        'Content-Type': 'application/json',
        if (openAiApiKey.trim().isNotEmpty)
          'Authorization': 'Bearer ${openAiApiKey.trim()}',
        ...headers,
      };
      return NetworkRequest(
        url: endpoint,
        method: 'POST',
        headers: mergedHeaders,
        body: jsonEncode(<String, Object?>{
          'model': openAiModel.trim().isEmpty ? 'kokoro' : openAiModel.trim(),
          'input': text,
          'voice': openAiVoice.trim().isEmpty
              ? 'zf_xiaoxiao'
              : openAiVoice.trim(),
          'speed': rate.clamp(0.5, 2.5),
          'response_format': 'mp3',
        }),
        timeout: const Duration(seconds: 30),
      );
    }

    final speakSpeed = (rate * 10).round();
    final raw = urlTemplate.trim();
    var rawUrlPart = raw;
    var method = 'GET';
    Object? rawBody;
    var charset = 'utf-8';
    final mergedHeaders = <String, String>{...headers};

    final optionMatch = RegExp(r',\s*\{').firstMatch(raw);
    if (optionMatch != null && optionMatch.start > 0) {
      final candidateUrl = raw.substring(0, optionMatch.start).trim();
      final optionJson = raw.substring(optionMatch.start + 1).trim();
      try {
        final decoded = jsonDecode(optionJson);
        if (decoded is Map) {
          rawUrlPart = candidateUrl;
          final m = decoded['method'];
          if (m is String && m.trim().isNotEmpty) {
            method = m.trim().toUpperCase();
          }
          if (decoded.containsKey('body')) {
            rawBody = decoded['body'];
          }
          final c = decoded['charset'];
          if (c is String && c.trim().isNotEmpty) {
            charset = c.trim();
          }
          final rawOptHeaders = decoded['headers'] ?? decoded['header'];
          if (rawOptHeaders is Map) {
            for (final entry in rawOptHeaders.entries) {
              if (entry.key is String && entry.value != null) {
                mergedHeaders[entry.key as String] = entry.value.toString();
              }
            }
          } else if (rawOptHeaders is String &&
              rawOptHeaders.trim().startsWith('{')) {
            final parsedH = jsonDecode(rawOptHeaders);
            if (parsedH is Map) {
              for (final entry in parsedH.entries) {
                if (entry.key is String && entry.value != null) {
                  mergedHeaders[entry.key as String] = entry.value.toString();
                }
              }
            }
          }
        }
      } catch (_) {
        // Keep raw template as URL if trailing JSON is not a valid option map.
      }
    }

    final resolvedUrl = _substituteTemplate(
      rawUrlPart,
      text: text,
      speakSpeed: speakSpeed,
      encodeBareText: true,
      jsonEscapeBareText: false,
    );

    Object? resolvedBody;
    if (rawBody is Map || rawBody is List) {
      mergedHeaders.putIfAbsent('Content-Type', () => 'application/json');
      resolvedBody = jsonEncode(
        _substituteBodyNode(rawBody, text: text, speakSpeed: speakSpeed),
      );
    } else if (rawBody is String) {
      final hasJsonCt = mergedHeaders.entries.any(
        (e) =>
            e.key.toLowerCase() == 'content-type' &&
            e.value.toLowerCase().contains('json'),
      );
      resolvedBody = _substituteTemplate(
        rawBody,
        text: text,
        speakSpeed: speakSpeed,
        encodeBareText: false,
        jsonEscapeBareText: hasJsonCt || rawBody.trimLeft().startsWith('{'),
      );
    } else {
      resolvedBody = rawBody;
    }

    return NetworkRequest(
      url: resolvedUrl,
      method: method,
      headers: mergedHeaders,
      body: resolvedBody,
      charset: charset,
      timeout: const Duration(seconds: 30),
    );
  }

  DioHttpClient? _ownedHttpClient;

  String _cacheKey(String normalized, double rate) =>
      '$urlTemplate|$headers|$contentType|$openAiSpeechMode|$openAiModel|$openAiVoice|${rate.toStringAsFixed(2)}|$normalized';

  Future<Uint8List> synthesize(String text, {double rate = 1.0}) async {
    final normalized = normalizeTtsText(text);
    if (!hasSpeakableTtsText(normalized)) {
      return Uint8List(0);
    }
    if (urlTemplate.trim().isEmpty) {
      throw StateError(openAiSpeechMode ? '请先填写本地/OpenAI TTS 接口地址' : '请先填写 HTTP TTS 接口模板');
    }
    final cacheKey = _cacheKey(normalized, rate);
    return _byteCache.getOrLoad(cacheKey, () async {
      final client = httpClient ?? (_ownedHttpClient ??= DioHttpClient());
      final request = buildRequest(normalized, rate: rate);
      final response = await client.send(request);
      if (!response.isSuccessful) {
        throw StateError('HTTP TTS 请求失败 (状态码 ${response.statusCode})');
      }
      final bytes = response.rawBytes.isNotEmpty
          ? Uint8List.fromList(response.rawBytes)
          : Uint8List.fromList(
              response.body.codeUnits.every((c) => c <= 0xFF)
                  ? latin1.encode(response.body)
                  : utf8.encode(response.body),
            );
      if (bytes.isEmpty) {
        throw StateError('HTTP TTS 返回空音频');
      }
      return bytes;
    });
  }

  @override
  Future<void> prefetch(String text, {double rate = 1.0}) async {
    try {
      await synthesize(text, rate: rate);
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
      final bytes = await synthesize(normalized, rate: rate);
      if (token != _speakToken) {
        return;
      }
      if (bytes.isEmpty) {
        _onCompletion?.call();
        return;
      }
      await player.play(
        BytesSource(bytes, mimeType: _resolveMimeType(contentType)),
      );
    } on MissingPluginException {
      // Ignore missing audio plugin in tests.
    } on PlatformException catch (error) {
      if (token == _speakToken) {
        _onError?.call('音频播放失败: ${error.message ?? error.code}');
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

class _ArithmeticExprParser {
  _ArithmeticExprParser(this.input);

  final String input;
  int _pos = 0;

  double? parse() {
    if (input.isEmpty) return null;
    final result = _parseExpr();
    if (result == null || _pos != input.length) return null;
    return result;
  }

  double? _parseExpr() {
    final first = _parseTerm();
    if (first == null) return null;
    var left = first;
    while (_pos < input.length) {
      final ch = input[_pos];
      if (ch != '+' && ch != '-') break;
      _pos++;
      final right = _parseTerm();
      if (right == null) return null;
      left = ch == '+' ? left + right : left - right;
    }
    return left;
  }

  double? _parseTerm() {
    final first = _parseFactor();
    if (first == null) return null;
    var left = first;
    while (_pos < input.length) {
      final ch = input[_pos];
      if (ch != '*' && ch != '/' && ch != '%') break;
      _pos++;
      final right = _parseFactor();
      if (right == null) return null;
      if (ch == '*') {
        left *= right;
      } else if (ch == '/') {
        if (right == 0) return null;
        left /= right;
      } else {
        if (right == 0) return null;
        left %= right;
      }
    }
    return left;
  }

  double? _parseFactor() {
    if (_pos >= input.length) return null;
    final ch = input[_pos];
    if (ch == '+' || ch == '-') {
      _pos++;
      final v = _parseFactor();
      if (v == null) return null;
      return ch == '-' ? -v : v;
    }
    if (ch == '(') {
      _pos++;
      final inner = _parseExpr();
      if (inner == null || _pos >= input.length || input[_pos] != ')') {
        return null;
      }
      _pos++;
      return inner;
    }
    final start = _pos;
    var hasDot = false;
    while (_pos < input.length) {
      final c = input.codeUnitAt(_pos);
      if (c >= 48 && c <= 57) {
        _pos++;
      } else if (c == 46 && !hasDot) {
        hasDot = true;
        _pos++;
      } else {
        break;
      }
    }
    if (_pos == start) return null;
    return double.tryParse(input.substring(start, _pos));
  }
}
