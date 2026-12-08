import 'dart:async';
import 'dart:convert';

import 'package:audioplayers/audioplayers.dart';
import 'package:core_network/core_network.dart';
import 'package:feature_tts/src/tts_engine_port.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';

class SystemTtsEngine implements TtsEnginePort {
  SystemTtsEngine({FlutterTts? tts}) : _tts = tts ?? FlutterTts();

  final FlutterTts _tts;
  bool _initialized = false;
  VoidCallback? _onCompletion;

  @override
  TtsEngineKind get kind => TtsEngineKind.systemTts;

  @override
  void setCompletionHandler(VoidCallback? handler) {
    _onCompletion = handler;
  }

  Future<void> _ensureInitialized() async {
    if (_initialized) {
      return;
    }
    _initialized = true;
    try {
      await _tts.setLanguage('zh-CN');
      await _tts.setPitch(1.0);
      await _tts.setVolume(1.0);
      _tts.setCompletionHandler(() {
        _onCompletion?.call();
      });
    } on MissingPluginException {
      // Headless tests or unsupported desktop environments.
    } on PlatformException {
      // Fall back cleanly if TTS engine is unavailable on device.
    } catch (_) {}
  }

  @override
  Future<void> speak(String text, {double rate = 1.0}) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      _onCompletion?.call();
      return;
    }
    await _ensureInitialized();
    final mappedRate = (rate * 0.5).clamp(0.15, 1.0);
    try {
      await _tts.setSpeechRate(mappedRate);
      await _tts.speak(trimmed);
    } on MissingPluginException {
      // Ignore in widget tests where platform channel is not registered.
    } on PlatformException {
      // Ignore transient platform channel errors.
    } catch (_) {
      // Ignore unexpected speech synthesis error.
    }
  }

  @override
  Future<void> pause() async {
    try {
      await _tts.pause();
    } on MissingPluginException {
      // Ignore missing plugin in headless tests.
    } on PlatformException {
      // Ignore platform pause errors.
    } catch (_) {
      // Ignore unexpected pause error.
    }
  }

  @override
  Future<void> stop() async {
    try {
      await _tts.stop();
    } on MissingPluginException {
      // Ignore missing plugin in headless tests.
    } on PlatformException {
      // Ignore platform stop errors.
    } catch (_) {
      // Ignore unexpected stop error.
    }
  }

  @override
  Future<void> dispose() async {
    _onCompletion = null;
    await stop();
  }
}

class HttpTtsEngine implements TtsEnginePort {
  HttpTtsEngine({
    required this.urlTemplate,
    this.httpClient,
    AudioPlayer? player,
  }) : _injectedPlayer = player;

  final String urlTemplate;
  final HttpClientPort? httpClient;
  final AudioPlayer? _injectedPlayer;
  AudioPlayer? _ownedPlayer;
  VoidCallback? _onCompletion;
  StreamSubscription<void>? _completeSub;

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
  Future<void> speak(String text, {double rate = 1.0}) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty || urlTemplate.trim().isEmpty) {
      _onCompletion?.call();
      return;
    }
    final resolved = urlTemplate
        .replaceAll('{{speakText}}', Uri.encodeComponent(trimmed))
        .replaceAll('{{speakSpeed}}', (rate * 10).round().toString());
    final player = _ensurePlayer();
    if (player == null) {
      return;
    }
    try {
      _completeSub ??= player.onPlayerComplete.listen((_) {
        _onCompletion?.call();
      });
      final client = httpClient;
      if (client != null) {
        final response = await client.send(NetworkRequest(url: resolved));
        if (!response.isSuccessful) {
          throw StateError('HTTP TTS 状态码 ${response.statusCode}');
        }
        final bytes = Uint8List.fromList(latin1.encode(response.body));
        await player.play(BytesSource(bytes));
      } else {
        await player.play(UrlSource(resolved));
      }
    } on MissingPluginException {
      // Ignore missing audio plugin in tests.
    } on PlatformException {
      // Ignore platform audio channel errors.
    } catch (_) {
      // Ignore unexpected HTTP TTS error.
    }
  }

  @override
  Future<void> pause() async {
    try {
      await _ownedPlayer?.pause();
      await _injectedPlayer?.pause();
    } on MissingPluginException {
      // Ignore missing audio plugin in tests.
    } catch (_) {
      // Ignore pause error.
    }
  }

  @override
  Future<void> stop() async {
    try {
      await _ownedPlayer?.stop();
      await _injectedPlayer?.stop();
    } on MissingPluginException {
      // Ignore missing audio plugin in tests.
    } catch (_) {
      // Ignore stop error.
    }
  }

  @override
  Future<void> dispose() async {
    _onCompletion = null;
    await _completeSub?.cancel();
    _completeSub = null;
    try {
      await _ownedPlayer?.dispose();
    } on MissingPluginException {
      // Ignore missing audio plugin in tests.
    } catch (_) {
      // Ignore dispose error.
    }
  }
}
