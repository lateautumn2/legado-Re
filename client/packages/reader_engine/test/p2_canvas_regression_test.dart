import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reader_engine/reader_engine.dart';

void main() {
  testWidgets(
    'P2-12: cross-chapter drag placeholder recovers when onTapNext does not change page',
    (tester) async {
      const page = TextPageData(
        chapterIndex: 0,
        chapterTitle: '第一章',
        pageIndex: 0,
        totalPages: 1,
        paragraphs: <TextPageParagraph>[
          TextPageParagraph(
            text: '唯一一页正文内容',
            startOffset: 0,
            endOffset: 8,
          ),
        ],
      );

      var tapNextCount = 0;

      Widget buildCanvas({required bool isLoadingChapter}) {
        return MaterialApp(
          theme: AppTheme.build(
            ThemePreset.paperLight,
            AccentPreset.values.first,
          ),
          home: Scaffold(
            body: MinimalReaderCanvas(
              pages: const <TextPageData>[page],
              currentPageIndex: 0,
              chapterIndex: 0,
              chapterTitle: '第一章',
              scrollParagraphs: page.paragraphs,
              settings: const ReaderSettings(
                pageTurnMode: PageTurnMode.slide,
              ),
              bookTitle: '测试书',
              isLoadingChapter: isLoadingChapter,
              hasPreviousPage: false,
              hasNextPage: true,
              previewNextChapterTitle: '第二章',
              onTapNext: () {
                tapNextCount++;
              },
            ),
          ),
        );
      }

      await tester.pumpWidget(buildCanvas(isLoadingChapter: false));
      await tester.pumpAndSettle();
      expect(find.text('唯一一页正文内容'), findsOneWidget);

      // Drag left across >50% of viewport to trigger cross-chapter turn.
      await tester.fling(
        find.byType(MinimalReaderCanvas),
        const Offset(-300, 0),
        1000,
      );
      await tester.pumpAndSettle();

      expect(tapNextCount, 1);
      // Since onTapNext did not start loading or change page, canvas must recover
      // and show the current page instead of getting stuck on the cross-chapter card.
      expect(find.text('唯一一页正文内容'), findsOneWidget);
      expect(find.text('即将进入下一章'), findsNothing);
    },
  );

  testWidgets(
    'P2-11: scroll mode updates selection state on scroll instead of freezing handles',
    (tester) async {
      final paragraphs = List<TextPageParagraph>.generate(
        30,
        (i) => TextPageParagraph(
          text: '这是滚动模式下第${i + 1}段很长的正文内容，用于验证选词后上下滚动会同步更新选区坐标或隐藏。',
          startOffset: i * 40,
          endOffset: (i + 1) * 40 - 1,
        ),
      );
      final emitted = <ReaderSelectionInfo?>[];

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(
            ThemePreset.paperLight,
            AccentPreset.values.first,
          ),
          home: Scaffold(
            body: MinimalReaderCanvas(
              pages: const <TextPageData>[],
              currentPageIndex: 0,
              chapterIndex: 0,
              chapterTitle: '滚动章节',
              scrollParagraphs: paragraphs,
              settings: const ReaderSettings(
                pageTurnMode: PageTurnMode.scroll,
              ),
              bookTitle: '测试书',
              onSelectionChanged: emitted.add,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Long-press on first paragraph to create selection.
      final firstPara = find.textContaining('这是滚动模式下第1段');
      await tester.longPress(firstPara);
      await tester.pumpAndSettle();

      final initialSel = emitted.whereType<ReaderSelectionInfo>().lastOrNull;
      expect(initialSel, isNotNull);
      final initialTop = initialSel!.selectionRect.top;

      // Scroll down far enough to move or hide the first paragraph.
      await tester.drag(find.byType(ListView), const Offset(0, -180));
      await tester.pumpAndSettle();

      // Latest emitted selection must either have moved upward or been cleared (null).
      final latest = emitted.last;
      if (latest != null) {
        expect(latest.selectionRect.top, lessThan(initialTop));
      } else {
        expect(latest, isNull);
      }
    },
  );
}
