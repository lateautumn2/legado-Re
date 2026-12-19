import 'dart:collection';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';

final RegExp _ttsInvisibleCharRegex = RegExp(
  r'[\u0000-\u0008\u000B\u000C\u000E-\u001F\u007F-\u009F'
  r'\u00AD\u034F\u061C\u115F\u1160\u17B4\u17B5\u180E'
  r'\u200B-\u200F\u202A-\u202E\u2060-\u206F'
  r'\u2800\u3164\uFEFF\uFFA0]',
);

final RegExp _ttsWhitespaceRunRegex = RegExp(r'[\s\u00A0\u3000]+');

final RegExp _ttsSpeakableCharRegex = RegExp(r'[\p{L}\p{N}]', unicode: true);

/// Normalizes a TTS segment by removing invisible/control filler characters,
/// collapsing runs of whitespace to a single ASCII space, and trimming.
String normalizeTtsText(String raw) {
  if (raw.isEmpty) return '';
  return raw
      .replaceAll(_ttsInvisibleCharRegex, '')
      .replaceAll(_ttsWhitespaceRunRegex, ' ')
      .trim();
}

/// Returns whether [raw] contains at least one speakable letter or digit
/// after removing invisible/blank filler characters.
bool hasSpeakableTtsText(String raw) {
  final normalized = normalizeTtsText(raw);
  if (normalized.isEmpty) return false;
  return _ttsSpeakableCharRegex.hasMatch(normalized);
}

/// Shared bounded FIFO cache + in-flight deduplication for synthesized TTS
/// audio segments across HTTP, Edge, and MiMo engines.
class TtsAudioByteCache {
  TtsAudioByteCache({
    this.maxEntries = 60,
    this.maxTotalBytes = 16 * 1024 * 1024,
  });

  final int maxEntries;
  final int maxTotalBytes;
  final LinkedHashMap<String, Uint8List> _entries =
      LinkedHashMap<String, Uint8List>();
  final Map<String, Future<Uint8List>> _inflight =
      <String, Future<Uint8List>>{};
  int _totalBytes = 0;
  int _epoch = 0;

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
    final epoch = _epoch;
    final future = () async {
      try {
        final bytes = await loader();
        if (bytes.isNotEmpty && epoch == _epoch && bytes.length <= maxTotalBytes) {
          final prev = _entries.remove(key);
          if (prev != null) {
            _totalBytes -= prev.length;
          }
          _entries[key] = bytes;
          _totalBytes += bytes.length;
          while (_entries.length > maxEntries || _totalBytes > maxTotalBytes) {
            final evictedKey = _entries.keys.first;
            final evicted = _entries.remove(evictedKey);
            if (evicted != null) {
              _totalBytes -= evicted.length;
            }
          }
        }
        return bytes;
      } finally {
        if (epoch == _epoch) {
          unawaitedRemove(key);
        }
      }
    }();
    _inflight[key] = future;
    return future;
  }

  void unawaitedRemove(String key) {
    _inflight.remove(key);
  }

  void clear() {
    _epoch++;
    _entries.clear();
    _inflight.clear();
    _totalBytes = 0;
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
