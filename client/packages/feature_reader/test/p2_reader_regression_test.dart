import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:feature_reader/feature_reader.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reader_engine/reader_engine.dart';

void main() {
  const book = Book(
    id: 'book-p2-1',
    title: 'P2 测试书',
    author: '作者',
    originUrl: 'local://p2-1',
    mediaType: BookMediaType.text,
    isLocal: true,
  );

  final baseChapters = <BookChapter>[
    const BookChapter(
      id: 'c0',
      bookId: 'book-p2-1',
      index: 0,
      title: '第一章',
      url: 'https://example.com/c0',
      content: '第一章测试正文内容。',
    ),
    const BookChapter(
      id: 'c1',
      bookId: 'book-p2-1',
      index: 1,
      title: '第二章',
      url: 'https://example.com/c1',
      content: '第二章测试正文内容。',
    ),
  ];

  testWidgets(
    'P2-10: pushing child route restores status bar and popping re-applies hideStatusBar',
    (tester) async {
      final uiModeCalls = <Object?>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'SystemChrome.setEnabledSystemUIMode') {
          uiModeCalls.add(call.arguments);
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );

      final navKey = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navKey,
          theme: AppTheme.build(
            ThemePreset.paperLight,
            AccentPreset.values.first,
          ),
          home: ReaderScreen(
            book: book,
            chapters: baseChapters,
            readerSettings: const ReaderSettings(
              hideStatusBar: true,
              screenWakeMode: ReaderScreenWakeMode.always,
              volumeKeyPageTurn: true,
              pageTurnMode: PageTurnMode.none,
            ),
            themePreset: ThemePreset.paperLight,
            accentPreset: AccentPreset.values.first,
            onUpdateReaderSettings: (_) {},
            onSelectThemePreset: (_) {},
            loadChapterContent: (ch, {forceRefresh = false}) async =>
                ch.content ?? '',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(uiModeCalls, contains('SystemUiMode.immersiveSticky'));
      uiModeCalls.clear();

      // Push a child route over ReaderScreen -> must restore edgeToEdge status bar.
      navKey.currentState!.push(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('Child Route')),
        ),
      );
      await tester.pumpAndSettle();
      expect(uiModeCalls, contains('SystemUiMode.edgeToEdge'));

      uiModeCalls.clear();
      // Pop back to ReaderScreen -> must re-apply immersiveSticky.
      navKey.currentState!.pop();
      await tester.pumpAndSettle();
      expect(uiModeCalls, contains('SystemUiMode.immersiveSticky'));
    },
  );

  testWidgets(
    'P2-11: ReaderSelectionActionBubble avoids top SafeArea and bottom FloatingTtsBar',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(
            ThemePreset.paperLight,
            AccentPreset.values.first,
          ),
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(400, 800),
              padding: EdgeInsets.only(top: 48, bottom: 34),
            ),
            child: Scaffold(
              body: Stack(
                children: <Widget>[
                  ReaderSelectionActionBubble(
                    selectionInfo: const ReaderSelectionInfo(
                      selectedText: '顶部选词',
                      startOffset: 0,
                      endOffset: 4,
                      selectionRect: Rect.fromLTWH(40, 20, 120, 24),
                    ),
                    viewportSize: const Size(400, 800),
                    bottomObstacleHeight: 96,
                    onCopy: () {},
                    onReadAloud: () {},
                    onDict: () {},
                    onSearch: () {},
                    onPurify: () {},
                    onNote: () {},
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final topBubble = tester.widget<Positioned>(
        find
            .descendant(
              of: find.byType(ReaderSelectionActionBubble),
              matching: find.byType(Positioned),
            )
            .first,
      );
      // Positioned wrapper sits at top - 5 for the upward arrow, still strictly below safePadding.top (48).
      expect(topBubble.top, greaterThanOrEqualTo(55.0));
      expect(tester.getTopLeft(find.text('复制')).dy, greaterThanOrEqualTo(60.0));

      // Now test full-height selection spanning top to bottom with TTS bar visible.
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(
            ThemePreset.paperLight,
            AccentPreset.values.first,
          ),
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(400, 800),
              padding: EdgeInsets.only(top: 48, bottom: 34),
            ),
            child: Scaffold(
              body: Stack(
                children: <Widget>[
                  ReaderSelectionActionBubble(
                    selectionInfo: const ReaderSelectionInfo(
                      selectedText: '跨全页选词',
                      startOffset: 0,
                      endOffset: 100,
                      selectionRect: Rect.fromLTWH(40, 20, 200, 740),
                    ),
                    viewportSize: const Size(400, 800),
                    bottomObstacleHeight: 96,
                    onCopy: () {},
                    onReadAloud: () {},
                    onDict: () {},
                    onSearch: () {},
                    onPurify: () {},
                    onNote: () {},
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final bottomClamped = tester.widget<Positioned>(
        find
            .descendant(
              of: find.byType(ReaderSelectionActionBubble),
              matching: find.byType(Positioned),
            )
            .first,
      );
      // 800 - 34 (bottom inset) - 96 (TTS obstacle) - 52 (bubbleHeight) - 12 = 606
      expect(bottomClamped.top, lessThanOrEqualTo(606.0));
      expect(bottomClamped.top, greaterThanOrEqualTo(60.0));
    },
  );

  testWidgets(
    'P2-12: appending chapters to TOC tail does not reload current chapter',
    (tester) async {
      var loadCalls = 0;

      Widget buildApp(List<BookChapter> chapters) {
        return MaterialApp(
          theme: AppTheme.build(
            ThemePreset.paperLight,
            AccentPreset.values.first,
          ),
          home: ReaderScreen(
            book: book,
            chapters: chapters,
            readerSettings: const ReaderSettings(
              pageTurnMode: PageTurnMode.none,
            ),
            themePreset: ThemePreset.paperLight,
            accentPreset: AccentPreset.values.first,
            onUpdateReaderSettings: (_) {},
            onSelectThemePreset: (_) {},
            loadChapterContent: (ch, {forceRefresh = false}) async {
              loadCalls++;
              return ch.content ?? '';
            },
          ),
        );
      }

      await tester.pumpWidget(buildApp(baseChapters));
      await tester.pumpAndSettle();
      expect(loadCalls, 1);

      // Append chapter 2 to tail: current chapter (index 0) is unchanged -> no reload.
      final appended = <BookChapter>[
        ...baseChapters,
        const BookChapter(
          id: 'c2',
          bookId: 'book-p2-1',
          index: 2,
          title: '第三章 新更',
          url: 'https://example.com/c2',
          content: '第三章新内容。',
        ),
      ];
      await tester.pumpWidget(buildApp(appended));
      await tester.pumpAndSettle();
      expect(loadCalls, 1);

      // Replace chapter 0 URL: current chapter changed -> must reload.
      final replaced = <BookChapter>[
        const BookChapter(
          id: 'c0-new',
          bookId: 'book-p2-1',
          index: 0,
          title: '第一章 修订',
          url: 'https://example.com/c0-new',
          content: '第一章修订内容。',
        ),
        ...baseChapters.skip(1),
      ];
      await tester.pumpWidget(buildApp(replaced));
      await tester.pumpAndSettle();
      expect(loadCalls, 2);
    },
  );
}
