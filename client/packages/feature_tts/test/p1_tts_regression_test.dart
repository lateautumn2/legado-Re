import 'dart:typed_data';

import 'package:core_network/core_network.dart';
import 'package:feature_tts/feature_tts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _CountingHttpClient implements HttpClientPort {
  int requestCount = 0;

  @override
  Future<NetworkResponse> send(NetworkRequest request) async {
    requestCount++;
    return NetworkResponse(
      statusCode: 200,
      finalUrl: request.url,
      body: '',
      rawBytes: Uint8List.fromList(const <int>[0x49, 0x44, 0x33, 0x03]),
    );
  }
}

class _FakeTtsEngine
    implements TtsEnginePort, TtsPrefetchCapable, TtsAudioSessionCapable {
  void Function()? _onComplete;
  final List<String> spoken = <String>[];

  @override
  TtsEngineKind get kind => TtsEngineKind.systemTts;

  @override
  Future<void> configureAudioSession({
    required bool backgroundPlay,
    required bool allowSimultaneousPlay,
  }) async {}

  @override
  Future<void> dispose() async {}

  @override
  Future<void> pause() async {}

  @override
  Future<void> prefetch(String text, {double rate = 1.0}) async {}

  @override
  void setCompletionHandler(void Function()? handler) {
    _onComplete = handler;
  }

  @override
  void setErrorHandler(void Function(String message)? handler) {}

  @override
  Future<void> speak(String text, {double rate = 1.0}) async {
    spoken.add(text);
  }

  @override
  Future<void> stop() async {}

  void triggerComplete() => _onComplete?.call();
}

class _TtsBarHost extends StatefulWidget {
  const _TtsBarHost({super.key, required this.engine});

  final TtsEnginePort engine;

  @override
  State<_TtsBarHost> createState() => _TtsBarHostState();
}

class _TtsBarHostState extends State<_TtsBarHost> {
  String _chapterTitle = '测试章';
  String _chapterText = '第一句内容。第二句内容。';
  String? _startText;
  int? _startOffset;
  bool playing = false;

  void switchAnchor(String text, int offset) {
    setState(() {
      _startText = text;
      _startOffset = offset;
    });
  }

  void switchToEmptyChapter() {
    setState(() {
      _chapterTitle = '';
      _chapterText = '';
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: FloatingTtsBar(
        engine: widget.engine,
        bookTitle: '测试书',
        chapterTitle: _chapterTitle,
        chapterText: _chapterText,
        initialStartText: _startText,
        initialCharOffset: _startOffset,
        onClose: () {},
        onPlayingChanged: (value) {
          setState(() => playing = value);
        },
      ),
    );
  }
}

void main() {
  test('P1-5: HttpTtsEngine.prefetch populates _byteCache so subsequent synthesize hits cache', () async {
    final http = _CountingHttpClient();
    final engine = HttpTtsEngine(
      urlTemplate: 'https://tts.example/speak?text={{speakText}}&speed={{speakSpeed}}',
      httpClient: http,
    );
    addTearDown(engine.dispose);

    await engine.prefetch('测试预取第一段', rate: 1.0);
    expect(http.requestCount, 1);

    // Subsequent synthesize (called by speak) must hit cache with 0 extra HTTP requests.
    final bytes = await engine.synthesize('测试预取第一段', rate: 1.0);
    expect(bytes, isNotEmpty);
    expect(http.requestCount, 1);
  });

  testWidgets(
    'P1-4: FloatingTtsBar.didUpdateWidget does not throw setState during build when playing flips',
    (tester) async {
      final engine = _FakeTtsEngine();
      final hostKey = GlobalKey<_TtsBarHostState>();

      await tester.pumpWidget(
        MaterialApp(
          home: _TtsBarHost(key: hostKey, engine: engine),
        ),
      );
      await tester.pumpAndSettle();

      // Pause first so _playing is false.
      await tester.tap(find.byTooltip('暂停朗读'));
      await tester.pumpAndSettle();
      expect(hostKey.currentState!.playing, isFalse);

      // Update anchor while paused: _playing flips false -> true in didUpdateWidget.
      hostKey.currentState!.switchAnchor('第二句内容', 6);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(hostKey.currentState!.playing, isTrue);

      // Switch to empty chapter: playing flips true -> false in didUpdateWidget.
      hostKey.currentState!.switchToEmptyChapter();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(hostKey.currentState!.playing, isFalse);
    },
  );
}
