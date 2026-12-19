import 'dart:async';

import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:feature_tts/feature_tts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _FakeTtsEngine implements TtsEnginePort {
  _FakeTtsEngine({this.errorForSegment});

  final String? Function(String text)? errorForSegment;

  final List<String> spokenTexts = <String>[];
  VoidCallback? _onCompletion;
  ValueChanged<String>? _onError;
  bool stopped = false;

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

  @override
  Future<void> speak(String text, {double rate = 1.0}) async {
    spokenTexts.add(text);
    final err = errorForSegment?.call(text);
    if (err != null) {
      scheduleMicrotask(() => _onError?.call(err));
    }
  }

  void completeCurrent() {
    _onCompletion?.call();
  }

  @override
  Future<void> pause() async {}

  @override
  Future<void> stop() async {
    stopped = true;
  }

  @override
  Future<void> dispose() async {
    _onCompletion = null;
    _onError = null;
  }
}

Widget _wrapBar(Widget child) {
  return MaterialApp(
    theme: AppTheme.build(ThemePreset.paperLight, AccentPreset.slateTeal),
    home: Scaffold(body: Center(child: child)),
  );
}

void main() {
  testWidgets('跨页长句等前一页播完才跟随，关闭后不中断或重读', (tester) async {
    final engine = _FakeTtsEngine();
    final offsets = <int>[];
    Widget bar(List<int> breaks) => _wrapBar(
      FloatingTtsBar(
        bookTitle: '测试',
        chapterText: '第一页第二页第三页第四页。末句。',
        engine: engine,
        pageBreaks: breaks,
        onSpeechOffset: offsets.add,
        onClose: () {},
      ),
    );
    await tester.pumpWidget(bar([3, 6, 9]));
    await tester.pump();
    expect(engine.spokenTexts, ['第一页']);
    expect(offsets, [0]);
    engine.completeCurrent();
    await tester.pump();
    expect(offsets, [0, 3]);
    await tester.pumpWidget(bar([]));
    expect(engine.spokenTexts, ['第一页', '第二页']);
    engine.completeCurrent();
    await tester.pump();
    expect(engine.spokenTexts.last, '第三页第四页');
    expect(offsets.last, 6);
  });

  testWidgets('从跨页长句的当前页起读并继续下一句', (tester) async {
    final engine = _FakeTtsEngine();
    const text = '　　开头。\n　　[IMG:test]上一页的内容这一页的内容。下一句。';
    await tester.pumpWidget(
      _wrapBar(
        FloatingTtsBar(
          bookTitle: '测试',
          chapterText: text,
          initialCharOffset: text.indexOf('这一页'),
          engine: engine,
          onClose: () {},
        ),
      ),
    );
    await tester.pump();
    expect(engine.spokenTexts, ['这一页的内容']);
    engine.completeCurrent();
    await tester.pump();
    expect(engine.spokenTexts, ['这一页的内容', '下一句']);
  });

  testWidgets(
    'FloatingTtsBar strips trailing blanks and skips blank/invisible/punctuation lines',
    (tester) async {
      final engine = _FakeTtsEngine();
      const chapterText =
          '果然如此！                                                                     \n'
          '                                                                                 \n'
          '这是一段完整的不想管正文，只是为了补全这一段用作示例';

      await tester.pumpWidget(
        _wrapBar(
          FloatingTtsBar(
            bookTitle: '测试书',
            chapterTitle: '第1章',
            chapterText: chapterText,
            engine: engine,
            onClose: () {},
          ),
        ),
      );
      await tester.pump();

      expect(engine.spokenTexts, <String>['果然如此']);
      expect(find.textContaining('第 1 / 2 段'), findsOneWidget);

      engine.completeCurrent();
      await tester.pump();

      expect(engine.spokenTexts, <String>[
        '果然如此',
        '这是一段完整的不想管正文，只是为了补全这一段用作示例',
      ]);
      expect(find.textContaining('第 2 / 2 段'), findsOneWidget);
    },
  );

  testWidgets(
    'FloatingTtsBar filters closing quote and invisible blank lines',
    (tester) async {
      final engine = _FakeTtsEngine();
      const chapterText =
          '“果然如此！”\u200B                                                                     \n'
          '\u2800\u3164\u00A0\u3000                                                                                 \n'
          '   ……   \n'
          '这是一段完整的不想管正文，只是为了补全这一段用作示例';

      await tester.pumpWidget(
        _wrapBar(
          FloatingTtsBar(
            bookTitle: '测试书',
            chapterTitle: '第1章',
            chapterText: chapterText,
            engine: engine,
            onClose: () {},
          ),
        ),
      );
      await tester.pump();

      expect(engine.spokenTexts, <String>['“果然如此']);
      expect(find.textContaining('第 1 / 2 段'), findsOneWidget);

      engine.completeCurrent();
      await tester.pump();

      expect(engine.spokenTexts, <String>[
        '“果然如此',
        '这是一段完整的不想管正文，只是为了补全这一段用作示例',
      ]);
    },
  );

  testWidgets(
    'FloatingTtsBar skips segment and continues playback when engine reports 段内容为空',
    (tester) async {
      final engine = _FakeTtsEngine(
        errorForSegment: (text) =>
            text == '异常符号段' ? '原生 TTS 失败: 段内容为空' : null,
      );

      await tester.pumpWidget(
        _wrapBar(
          FloatingTtsBar(
            bookTitle: '测试书',
            chapterTitle: '第1章',
            chapterText: '果然如此！\n异常符号段。\n这是一段完整的不想管正文，只是为了补全这一段用作示例',
            engine: engine,
            onClose: () {},
          ),
        ),
      );
      await tester.pump();

      expect(engine.spokenTexts, <String>['果然如此']);

      engine.completeCurrent();
      await tester.pump();
      // Microtask from errorForSegment fires and advances to segment 3.
      await tester.pump();

      expect(engine.spokenTexts, <String>[
        '果然如此',
        '异常符号段',
        '这是一段完整的不想管正文，只是为了补全这一段用作示例',
      ]);
      expect(find.textContaining('段内容为空'), findsNothing);
      expect(find.textContaining('第 3 / 3 段'), findsOneWidget);
    },
  );

  testWidgets(
    'FloatingTtsBar stops and shows error for fatal or repeated empty errors',
    (tester) async {
      final engine = _FakeTtsEngine(
        errorForSegment: (_) => '原生 TTS 失败: 段内容为空',
      );
      final playingStates = <bool>[];

      await tester.pumpWidget(
        _wrapBar(
          FloatingTtsBar(
            bookTitle: '测试书',
            chapterTitle: '第1章',
            chapterText: '一。\n二。\n三。\n四。\n五。\n六。\n七。',
            engine: engine,
            onPlayingChanged: playingStates.add,
            onClose: () {},
          ),
        ),
      );
      await tester.pump();

      // Pump microtasks so consecutive skips hit the cap and stop.
      for (var i = 0; i < 8; i++) {
        await tester.pump();
      }

      expect(engine.spokenTexts.length, 6);
      expect(find.text('原生 TTS 失败: 段内容为空'), findsOneWidget);
      expect(playingStates.last, isFalse);
    },
  );
}
