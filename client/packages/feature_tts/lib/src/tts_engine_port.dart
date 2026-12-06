enum TtsEngineKind {
  systemTts,
  httpTts,
}

abstract interface class TtsEnginePort {
  TtsEngineKind get kind;
  Future<void> speak(String text, {double rate = 1.0});
  Future<void> pause();
  Future<void> stop();
}
