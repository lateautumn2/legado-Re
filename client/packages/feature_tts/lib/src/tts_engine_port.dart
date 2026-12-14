import 'package:flutter/foundation.dart';

enum TtsEngineKind {
  systemTts('原生 TTS'),
  readAloudEdge('大声朗读 · Edge'),
  httpTts('大声朗读 · HTTP'),
  mimoTts('Mimo 引擎');

  const TtsEngineKind(this.label);

  final String label;
}

typedef SystemVoiceInfo = ({String name, String locale});

abstract interface class TtsEnginePort {
  TtsEngineKind get kind;
  void setCompletionHandler(VoidCallback? handler);
  void setErrorHandler(ValueChanged<String>? handler);
  Future<void> speak(String text, {double rate = 1.0});
  Future<void> pause();
  Future<void> stop();
  Future<void> dispose();
}

abstract interface class TtsPrefetchCapable {
  Future<void> prefetch(String text, {double rate = 1.0});
}

abstract interface class TtsAudioSessionCapable {
  Future<void> configureAudioSession({
    required bool backgroundPlay,
    required bool allowSimultaneousPlay,
  });
}
