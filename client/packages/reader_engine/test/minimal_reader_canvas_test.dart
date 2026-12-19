import 'dart:ui' as ui;

import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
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

  for (final reduced in [false, true]) {
    testWidgets(
      'edge rebound respects reduced motion and rapid drags commit once ($reduced)',
      (tester) async {
        tester.view.physicalSize = const Size(390, 700);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            FakeAccessibilityFeatures(reduceMotion: reduced);
        addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
        );
        final pages = buildChapterPages('Chapter', 'Text', 0);
        var index = 0;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: StatefulBuilder(
                builder: (context, update) => MinimalReaderCanvas(
                  pages: pages,
                  chapterTitle: 'Chapter',
                  currentPageIndex: index,
                  pageRevision: index,
                  settings: const ReaderSettings(
                    pageTurnMode: PageTurnMode.slide,
                  ),
                  bookTitle: 'Book',
                  scrollParagraphs: const [],
                  onTapNext: () => update(() => index++),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final first = find.byKey(const ValueKey('reader-page-0:0'));
        final start = tester.getTopLeft(first);
        final edge = await tester.startGesture(const Offset(100, 300));
        await edge.moveBy(const Offset(100, 0));
        await tester.pump();
        await tester.pump();
        expect(
          tester.getTopLeft(first).dx - start.dx,
          reduced ? equals(0) : inExclusiveRange(0, 12),
        );
        await edge.up();
        await tester.pumpAndSettle();
        expect(tester.getTopLeft(first), start);
        for (var i = 0; i < 2; i++) {
          final drag = await tester.startGesture(const Offset(350, 300));
          await tester.pump(const Duration(milliseconds: 16));
          await drag.moveBy(const Offset(-200, 0));
          await tester.pump(const Duration(milliseconds: 16));
          await drag.up();
          await tester.pump();
        }
        await tester.pumpAndSettle();
        expect(index, 2);
      },
    );
  }

  testWidgets('chapter loading chip is centered on the reading canvas',
      (tester) async {
    tester.view.physicalSize = const Size(420, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final surface = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            key: surface,
            width: 390,
            height: 700,
            child: MinimalReaderCanvas(
              pages: buildChapterPages('Chapter', 'Text', 0),
              chapterIndex: 0,
              currentPageIndex: 0,
              chapterTitle: 'Chapter',
              scrollParagraphs: const [],
              settings: const ReaderSettings(fontSize: 18),
              progressLabel: '0%',
              bookTitle: 'Book',
              isLoadingChapter: true,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(
      tester.getCenter(find.byKey(const ValueKey('reader-chapter-loading'))),
      tester.getCenter(find.byKey(surface)),
    );
  });

  for (final dividers in [true, false]) {
    testWidgets('page chrome follows divider setting: $dividers', (tester) async {
      tester.view.physicalSize = const Size(420, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final first = buildChapterPages('Old chapter', 'ONE', 0);
      final second = buildChapterPages('New chapter', 'TWO', 1);
      Future<void> show(int chapter) => tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.build(ThemePreset.paperLight, AccentPreset.slateTeal),
              home: Scaffold(
                body: SizedBox(
                  width: 390,
                  height: 700,
                  child: MinimalReaderCanvas(
                    pages: chapter == 0 ? first : second,
                    chapterIndex: chapter,
                    pageRevision: chapter,
                    currentPageIndex: 0,
                    chapterTitle: chapter == 0 ? 'Old chrome' : 'New chrome',
                    scrollParagraphs: const [],
                    settings: ReaderSettings(
                      pageTurnMode: PageTurnMode.simulation,
                      showPageDividers: dividers,
                    ),
                    progressLabel: chapter == 0 ? '14.0%' : '82.0%',
                    bookTitle: 'Book',
                  ),
                ),
              ),
            ),
          );

      await show(0);
      await tester.pumpAndSettle();
      final originalBody = tester.getRect(
        find.byKey(const ValueKey('reader-page-0:0')),
      );
      if (dividers) {
        expect(originalBody.top, greaterThan(30));
      } else {
        expect(originalBody.top, 0);
      }
      await show(1);
      await tester.pump(const Duration(milliseconds: 90));
      expect(find.text('New chrome'), findsOneWidget);
      expect(find.text('82.0%'), findsOneWidget);
      expect(find.text('Old chrome'), dividers ? findsNothing : findsOneWidget);
      expect(find.text('14.0%'), dividers ? findsNothing : findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.text('Old chrome'), findsNothing);
    });
  }

  for (final (dividers, style) in [
    (true, ReaderStyle.paper),
    (false, ReaderStyle.paper),
    (false, ReaderStyle.realistic),
  ]) {
    for (final direction in [1, -1]) {
      testWidgets('footer curl paints the lower corner: $style dividers=$dividers direction=$direction',
          (tester) async {
        tester.view.physicalSize = const Size(420, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final pages = buildChapterPages('Synthetic chapter', 'CURL', 0);
        const boundaryKey = ValueKey('footer-curl-frame');
        await tester.pumpWidget(MaterialApp(
          theme: AppTheme.build(ThemePreset.paperLight, AccentPreset.slateTeal),
          home: Scaffold(
            body: RepaintBoundary(
              key: boundaryKey,
              child: SizedBox(
                width: 390,
                height: 700,
                child: MinimalReaderCanvas(
                  pages: pages,
                  currentPageIndex: 1,
                  chapterIndex: 0,
                  chapterTitle: 'Synthetic chapter',
                  scrollParagraphs: const [],
                  settings: ReaderSettings(
                    style: style,
                    pageTurnMode: PageTurnMode.simulation,
                    showPageDividers: dividers,
                  ),
                  progressLabel: '71.5%',
                  bookTitle: 'Synthetic pages',
                  hasPreviousPage: true,
                  hasNextPage: true,
                ),
              ),
            ),
          ),
        ));
        await tester.pumpAndSettle();
        final boundary = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(boundaryKey),
        );
        Future<ui.Image?> capture() => tester.runAsync(boundary.toImage);
        final resting = (await capture())!;
        final footer = tester.getRect(find.text('71.5%'));
        final drag = await tester.startGesture(Offset(195, footer.center.dy));
        await drag.moveBy(Offset(-31.0 * direction, 0));
        await tester.pump();
        await drag.moveBy(Offset(-18.0 * direction, -20));
        await tester.pump();

        final clipFinder = find.byWidgetPredicate(
          (widget) => widget is ClipPath && widget.clipper is SimulationCurlClipper,
        );
        final clipper = tester.widget<ClipPath>(clipFinder).clipper!
            as SimulationCurlClipper;
        expect(clipper.corner, SimulationCurlCorner.bottom);
        expect(clipper.direction, direction);
        expect(clipper.touchYRatio, lessThan(1.0));
        final moving = (await capture())!;
        await tester.runAsync(() async {
          final oldPixels = (await resting.toByteData())!;
          final newPixels = (await moving.toByteData())!;
          var changedLower = 0;
          var changedTop = 0;
          var changedFooter = 0;
          for (var y = 0; y < moving.height; y++) {
            for (var x = 0; x < moving.width; x++) {
              final i = (y * moving.width + x) * 4;
              if (oldPixels.getUint32(i) == newPixels.getUint32(i)) continue;
              if (y < moving.height * 0.55) changedTop++;
              if (y >= moving.height * 0.73) changedLower++;
              if (y >= footer.top.floor()) changedFooter++;
            }
          }
          // Clipping can re-rasterize a few antialiased pixels on the book edge.
          if (style == ReaderStyle.realistic) {
            expect(changedTop, lessThanOrEqualTo(4));
          } else {
            expect(changedTop, 0);
          }
          expect(changedLower, greaterThan(400));
          if (dividers) {
            expect(changedFooter, 0, reason: 'split footer must stay in place');
          } else {
            expect(changedFooter, greaterThan(100), reason: 'whole footer rolls');
          }
        });
        resting.dispose();
        moving.dispose();
        await drag.moveBy(Offset(-120.0 * direction, -85));
        await tester.pump();
        final midClipper = tester.widget<ClipPath>(clipFinder).clipper!
            as SimulationCurlClipper;
        expect(midClipper.progress, greaterThan(0.4));
        expect(midClipper.touchYRatio, lessThan(clipper.touchYRatio));
        await drag.cancel();
        await tester.pumpAndSettle();
        expect(clipFinder, findsNothing);
      });
    }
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
      var bookmarks = 0;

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
                onSwipeDownBookmark: () => bookmarks++,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final cornerClip = find.byWidgetPredicate(
        (widget) => widget is ClipPath && widget.clipper is SimulationCurlClipper,
      );
      for (final (start, corner) in [
        (const Offset(380, 24), SimulationCurlCorner.top),
        (const Offset(380, 674), SimulationCurlCorner.bottom),
      ]) {
        final cornerDrag = await tester.startGesture(start);
        final dy = corner == SimulationCurlCorner.top ? 38.0 : -38.0;
        await cornerDrag.moveBy(Offset(-12, dy));
        await tester.pump();
        await cornerDrag.moveBy(Offset(-30, dy));
        await tester.pump();
        await cornerDrag.moveBy(const Offset(-23, 0));
        await tester.pump();
        final clipper =
            tester.widget<ClipPath>(cornerClip).clipper! as SimulationCurlClipper;
        expect(clipper.corner, corner);
        expect(bookmarks, 0);
        await cornerDrag.cancel();
        await tester.pumpAndSettle();
        expect(nextCount, 0);
      }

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

      final hiddenFooter = find.ancestor(
        of: find.text('33.3%'),
        matching: find.byWidgetPredicate(
          (w) => w is Opacity && w.opacity == 0.0,
        ),
      );
      expect(hiddenFooter, findsOneWidget);
    });
  });
}
