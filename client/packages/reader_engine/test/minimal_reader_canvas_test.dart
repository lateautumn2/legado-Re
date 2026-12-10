import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reader_engine/reader_engine.dart';

void main() {
  const paginator = TextPaginator();

  List<TextPageData> buildChapterPages(
    String title,
    String marker,
    int chapterIndex, {
    bool centerTitle = false,
    bool showProgress = true,
  }) {
    final content = List<String>.generate(
      14,
      (i) => '$marker 第${i + 1}段：秋风吹过石板路，远山轮廓逐渐清晰，文字排布在纯白纸页上。',
    ).join('\n');
    return paginator.paginateSync(
      chapterTitle: title,
      content: content,
      chapterIndex: chapterIndex,
      viewport: LayoutViewport(
        width: 390,
        height: 700,
        settings: ReaderSettings(
          fontSize: 18,
          titleAlignment: centerTitle
              ? ReaderTitleAlignment.center
              : ReaderTitleAlignment.left,
          showProgress: showProgress,
        ),
      ),
    );
  }

  group('MinimalReaderCanvas regression (AC-10, AC-11, R6)', () {
    for (final mode in const <PageTurnMode>[
      PageTurnMode.cover,
      PageTurnMode.slide,
      PageTurnMode.simulation,
    ]) {
      testWidgets(
          'cross-chapter transition in ${mode.name} uses unique keys, opaque layers, zero FadeTransition, and correct direction',
          (tester) async {
        tester.view.physicalSize = const Size(420, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final ch0Pages = buildChapterPages('第一章 起点', 'CH0', 0);
        final ch1Pages = buildChapterPages('第二章 启程', 'CH1', 1);
        expect(ch0Pages.length, greaterThan(1));

        final settings = ReaderSettings(pageTurnMode: mode);
        var currentPages = ch0Pages;
        var chapterIndex = 0;
        var pageIndex = ch0Pages.length - 1;
        var title = '第一章 起点';
        var direction = 1;

        Widget buildCanvas() {
          return MaterialApp(
            theme: AppTheme.build(ThemePreset.paperLight, AccentPreset.slateTeal),
            home: Scaffold(
              body: SizedBox(
                width: 390,
                height: 700,
                child: MinimalReaderCanvas(
                  pages: currentPages,
                  currentPageIndex: pageIndex,
                  chapterIndex: chapterIndex,
                  turnDirection: direction,
                  chapterTitle: title,
                  scrollParagraphs: const <TextPageParagraph>[],
                  settings: settings,
                  bookTitle: '测试书',
                  hasPreviousPage: true,
                  hasNextPage: true,
                ),
              ),
            ),
          );
        }

        await tester.pumpWidget(buildCanvas());
        await tester.pumpAndSettle();

        expect(
          find.descendant(
            of: find.byType(MinimalReaderCanvas),
            matching: find.byType(FadeTransition),
          ),
          findsNothing,
        );
        expect(
          find.byKey(ValueKey<String>('reader-page-0:${ch0Pages.length - 1}')),
          findsOneWidget,
        );

        // Turn forward from Chapter 0 last page -> Chapter 1 page 0
        currentPages = ch1Pages;
        chapterIndex = 1;
        pageIndex = 0;
        title = '第二章 启程';
        direction = 1;
        await tester.pumpWidget(buildCanvas());
        await tester.pump(const Duration(milliseconds: 90));

        expect(
          find.descendant(
            of: find.byType(MinimalReaderCanvas),
            matching: find.byType(FadeTransition),
          ),
          findsNothing,
        );
        expect(
          find.byKey(ValueKey<String>('reader-page-0:${ch0Pages.length - 1}')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey<String>('reader-page-1:0')),
          findsOneWidget,
        );
        if (mode == PageTurnMode.simulation) {
          expect(find.byType(ClipPath), findsOneWidget);
          expect(
            find.byWidgetPredicate(
              (w) => w is CustomPaint && w.painter is SimulationCurlPainter,
            ),
            findsOneWidget,
          );
        }

        await tester.pumpAndSettle();
        expect(
          find.byKey(ValueKey<String>('reader-page-0:${ch0Pages.length - 1}')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey<String>('reader-page-1:0')),
          findsOneWidget,
        );

        // Turn backward from Chapter 1 page 0 -> Chapter 0 last page
        currentPages = ch0Pages;
        chapterIndex = 0;
        pageIndex = ch0Pages.length - 1;
        title = '第一章 起点';
        direction = -1;
        await tester.pumpWidget(buildCanvas());
        await tester.pump(const Duration(milliseconds: 90));

        expect(
          find.descendant(
            of: find.byType(MinimalReaderCanvas),
            matching: find.byType(FadeTransition),
          ),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey<String>('reader-page-1:0')),
          findsOneWidget,
        );
        expect(
          find.byKey(ValueKey<String>('reader-page-0:${ch0Pages.length - 1}')),
          findsOneWidget,
        );

        await tester.pumpAndSettle();
        expect(
          find.byKey(ValueKey<String>('reader-page-0:${ch0Pages.length - 1}')),
          findsOneWidget,
        );
      });
    }

    testWidgets(
        'simulation interactive drag rebounds below threshold and commits past 25% threshold',
        (tester) async {
      tester.view.physicalSize = const Size(420, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final pages = buildChapterPages('第一章', 'SIM', 0);
      var nextCount = 0;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(ThemePreset.paperLight, AccentPreset.slateTeal),
          home: Scaffold(
            body: SizedBox(
              width: 400,
              height: 700,
              child: MinimalReaderCanvas(
                pages: pages,
                currentPageIndex: 0,
                chapterIndex: 0,
                chapterTitle: '第一章',
                scrollParagraphs: const <TextPageParagraph>[],
                settings: const ReaderSettings(pageTurnMode: PageTurnMode.simulation),
                bookTitle: '测试书',
                hasNextPage: true,
                onTapNext: () => nextCount++,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Short slow drag (< 25% of 400 = 100px) -> rebounds
      await tester.timedDragFrom(
        const Offset(340, 360),
        const Offset(-50, 0),
        const Duration(milliseconds: 450),
      );
      await tester.pumpAndSettle();
      expect(nextCount, 0);

      // A system-canceled gesture should return continuously from the current
      // fold, even after crossing the normal page turn threshold.
      final gesture = await tester.startGesture(const Offset(350, 360));
      await gesture.moveBy(const Offset(-25, 0));
      await tester.pump();
      await gesture.moveBy(const Offset(-135, -10));
      await tester.pump();
      final curl = find.byWidgetPredicate(
        (widget) => widget is ClipPath && widget.clipper is SimulationCurlClipper,
      );
      double progress() =>
          (tester.widget<ClipPath>(curl).clipper! as SimulationCurlClipper).progress;
      final beforeCancel = progress();
      expect(beforeCancel, greaterThan(0.25));
      await gesture.cancel();
      await tester.pump();
      expect(progress(), closeTo(beforeCancel, 0.001));
      await tester.pump(const Duration(milliseconds: 48));
      expect(progress(), allOf(greaterThan(0), lessThan(beforeCancel)));
      await tester.pumpAndSettle();
      expect(curl, findsNothing);
      expect(nextCount, 0);

      // Drag > 25% of width -> completes turn
      await tester.timedDragFrom(
        const Offset(350, 360),
        const Offset(-160, -10),
        const Duration(milliseconds: 200),
      );
      await tester.pumpAndSettle();
      expect(nextCount, 1);
    });

    testWidgets(
        'respects center titleAlignment and hides footer cleanly when showProgress is false',
        (tester) async {
      tester.view.physicalSize = const Size(420, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final pages = buildChapterPages(
        '居中的章节标题',
        'ALIGN',
        0,
        centerTitle: true,
        showProgress: false,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(ThemePreset.warmPaper, AccentPreset.slateTeal),
          home: Scaffold(
            body: SizedBox(
              width: 390,
              height: 700,
              child: MinimalReaderCanvas(
                pages: pages,
                currentPageIndex: 0,
                chapterIndex: 0,
                chapterTitle: '居中的章节标题',
                scrollParagraphs: const <TextPageParagraph>[],
                settings: const ReaderSettings(
                  titleAlignment: ReaderTitleAlignment.center,
                  showProgress: false,
                ),
                bookTitle: '测试书',
                progressLabel: '33.3%',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final headingFinder = find.byWidgetPredicate(
        (w) =>
            w is Text &&
            w.data == '居中的章节标题' &&
            w.textAlign == TextAlign.center,
      );
      expect(headingFinder, findsOneWidget);

      final hiddenFooter = find.byWidgetPredicate(
        (w) => w is Opacity && w.opacity == 0.0,
      );
      expect(hiddenFooter, findsOneWidget);
    });
  });
}
