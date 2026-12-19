import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:feature_reader/feature_reader.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reader_engine/reader_engine.dart';

void main() {
  final longChapter = List<String>.generate(
    40,
    (i) => '这是第${i + 1}段测试正文内容，用于验证横屏安全区扣减后的单双栏一致性与翻页步长准确性。',
  ).join('\n\n');

  const book = Book(
    id: 'book-wide-1',
    title: '宽屏测试',
    author: '作者',
    originUrl: 'local://wide-1',
    mediaType: BookMediaType.text,
    isLocal: true,
  );

  final chapters = <BookChapter>[
    BookChapter(
      id: 'c0',
      bookId: book.id,
      index: 0,
      title: '第一章',
      url: 'local://c0',
      content: longChapter,
    ),
    const BookChapter(
      id: 'c1',
      bookId: 'book-wide-1',
      index: 1,
      title: '第二章',
      url: 'local://c1',
      content: '第二章开头第一句。第二章第二句。',
    ),
  ];

  testWidgets(
    'P1-2: 915dp width minus 48dp SafeArea padding stays single-column with step 1',
    (tester) async {
      tester.view.physicalSize = const Size(915, 700);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      int? reportedPageIndex;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(
            ThemePreset.paperLight,
            AccentPreset.values.first,
          ),
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(915, 700),
              padding: EdgeInsets.symmetric(horizontal: 24),
            ),
            child: ReaderScreen(
              book: book,
              chapters: chapters,
              readerSettings: const ReaderSettings(
                twoColumnOnWideScreen: true,
                pageTurnMode: PageTurnMode.none,
              ),
              themePreset: ThemePreset.paperLight,
              accentPreset: AccentPreset.values.first,
              onUpdateReaderSettings: (_) {},
              onSelectThemePreset: (_) {},
              loadChapterContent: (ch, {forceRefresh = false}) async =>
                  ch.content ?? '',
              onProgressChanged: ({
                required int chapterIndex,
                required String chapterTitle,
                required int pageIndex,
                required double progress,
              }) {
                reportedPageIndex = pageIndex;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 915 - 48 = 867 < 900 => must render single column (no 2-column vertical divider).
      final canvas = tester.widget<MinimalReaderCanvas>(
        find.byType(MinimalReaderCanvas),
      );
      expect(canvas.pages.length, greaterThan(2));
      expect(canvas.currentPageIndex, 0);

      // Tap right edge to go to next page: step must be 1 (not 2).
      await tester.tapAt(const Offset(860, 350));
      await tester.pumpAndSettle();
      expect(reportedPageIndex, 1);
    },
  );

  testWidgets(
    'P1-4: TTS selected-sentence start anchor resets when switching to next chapter',
    (tester) async {
      String? capturedStartText;
      int? capturedCharOffset;
      VoidCallback? capturedOnNextChapter;

      await tester.pumpWidget(
        MaterialApp(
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
            loadChapterContent: (ch, {forceRefresh = false}) async =>
                ch.content ?? '',
            ttsOverlayBuilder: (
              context,
              onClose,
              chapterTitle,
              chapterText,
              onNextChapter,
              initialStartText,
              initialCharOffset,
              onPlayingChanged,
              pageBreaks,
              onSpeechOffset,
            ) {
              capturedStartText = initialStartText;
              capturedCharOffset = initialCharOffset;
              capturedOnNextChapter = onNextChapter;
              return const SizedBox(key: ValueKey('mock-tts-bar'), height: 48);
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Simulate long-press selection -> Read Aloud via canvas callback.
      final canvas = tester.widget<MinimalReaderCanvas>(
        find.byType(MinimalReaderCanvas),
      );
      canvas.onSelectionChanged!(
        const ReaderSelectionInfo(
          selectedText: '测试正文内容',
          startOffset: 240,
          endOffset: 246,
          selectionRect: Rect.fromLTWH(40, 200, 120, 24),
          isDragging: false,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('朗读'));
      await tester.pumpAndSettle();

      expect(capturedStartText, '测试正文内容');
      expect(capturedCharOffset, 240);
      expect(capturedOnNextChapter, isNotNull);

      // Advance to next chapter via TTS onNextChapter callback.
      capturedOnNextChapter!();
      await tester.pumpAndSettle();

      expect(capturedStartText, isNull);
      expect(capturedCharOffset, isNull);
    },
  );
}
