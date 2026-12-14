import 'dart:collection';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';

/// Shared bounded FIFO cache + in-flight deduplication for synthesized TTS
/// audio segments across HTTP, Edge, and MiMo engines.
class TtsAudioByteCache {
  TtsAudioByteCache({this.maxEntries = 60});

  final int maxEntries;
  final LinkedHashMap<String, Uint8List> _entries =
      LinkedHashMap<String, Uint8List>();
  final Map<String, Future<Uint8List>> _inflight =
      <String, Future<Uint8List>>{};

  Future<Uint8List> getOrLoad(
    String key,
    Future<Uint8List> Function() loader,
  ) {
    final hit = _entries.remove(key);
    if (hit != null) {
      _entries[key] = hit;
      return Future<Uint8List>.value(hit);
    }
    final pending = _inflight[key];
    if (pending != null) {
      return pending;
    }
    final future = () async {
      try {
        final bytes = await loader();
        if (bytes.isNotEmpty) {
          _entries.remove(key);
          _entries[key] = bytes;
          while (_entries.length > maxEntries) {
            _entries.remove(_entries.keys.first);
          }
        }
        return bytes;
      } finally {
        unawaitedRemove(key);
      }
    }();
    _inflight[key] = future;
    return future;
  }

  void unawaitedRemove(String key) {
    _inflight.remove(key);
  }

  void clear() {
    _entries.clear();
    _inflight.clear();
  }
}

AudioContext buildTtsAudioContext({
  required bool backgroundPlay,
  required bool allowSimultaneousPlay,
}) {
  return AudioContext(
    android: AudioContextAndroid(
      isSpeakerphoneOn: false,
      stayAwake: backgroundPlay,
      contentType: AndroidContentType.speech,
      usageType: AndroidUsageType.media,
      audioFocus: allowSimultaneousPlay
          ? AndroidAudioFocus.none
          : AndroidAudioFocus.gain,
    ),
    iOS: AudioContextIOS(
      category: AVAudioSessionCategory.playback,
      options: allowSimultaneousPlay
          ? const <AVAudioSessionOptions>{AVAudioSessionOptions.mixWithOthers}
          : const <AVAudioSessionOptions>{},
    ),
  );
}

Future<void> applyTtsAudioContext(
  AudioPlayer? player, {
  required bool backgroundPlay,
  required bool allowSimultaneousPlay,
}) async {
  if (player == null) return;
  try {
    await player.setAudioContext(
      buildTtsAudioContext(
        backgroundPlay: backgroundPlay,
        allowSimultaneousPlay: allowSimultaneousPlay,
      ),
    );
  } on MissingPluginException {
    // Ignore missing audio plugin in tests.
  } catch (_) {}
}
