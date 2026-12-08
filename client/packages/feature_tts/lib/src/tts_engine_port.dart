import 'package:flutter/foundation.dart';

enum TtsEngineKind {
  systemTts,
  httpTts,
}

abstract interface class TtsEnginePort {
  TtsEngineKind get kind;
  void setCompletionHandler(VoidCallback? handler);
  Future<void> speak(String text, {double rate = 1.0});
  Future<void> pause();
  Future<void> stop();
  Future<void> dispose();
}
