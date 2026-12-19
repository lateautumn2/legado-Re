import 'dart:async';

import 'package:core_domain/core_domain.dart';
import 'package:core_network/core_network.dart';
import 'package:design_system/design_system.dart';
import 'package:feature_reader/feature_reader.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reader_engine/reader_engine.dart';

void main() {
  const sampleChapters = <BookChapter>[
    BookChapter(
      id: 'c0',
      bookId: 'b1',
      index: 0,
      title: '第一章 云起',
      url: 'https://book.example/c0',
    ),
    BookChapter(
      id: 'c1',
      bookId: 'b1',
      index: 1,
      title: '第二章 潮落',
      url: 'https://book.example/c1',
    ),
  ];

  const onlineBook = Book(
    id: 'b1',
    title: '青崖问道录',
    author: '墨客',
    mediaType: BookMediaType.text,
    originUrl: 'https://src.example',
    originName: '测试站源',
    sourceUrl: 'https://src.example',
    tocUrl: 'https://book.example/toc',
    totalChapters: 2,
    isLocal: false,
  );

  const localBook = Book(
    id: 'b-local',
    title: '本地随笔',
    author: '',
    mediaType: BookMediaType.text,
    originUrl: 'local',
    originName: '本地导入',
    totalChapters: 2,
    isLocal: true,
  );

  for (final mode in [PageTurnMode.simulation, PageTurnMode.scroll]) {
    testWidgets('听书使用当前可见正文起点 $mode', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final content = List.generate(100, (i) => '段落$i，山色有无中。').join('\r\n\r\n');
      int? offset;
      String? body;
      late List<int> breaks;
      late ValueChanged<int> follow;
      await tester.pumpWidget(
        MaterialApp(
          home: ReaderScreen(
            book: onlineBook,
            chapters: sampleChapters,
            readerSettings: ReaderSettings(pageTurnMode: mode),
            themePreset: ThemePreset.paperLight,
            accentPreset: AccentPreset.slateTeal,
            onUpdateReaderSettings: (_) {},
            onSelectThemePreset: (_) {},
            loadChapterContent: (_, {forceRefresh = false}) async => content,
            ttsOverlayBuilder:
                (_, close, title, text, next, start, anchor, playing, pages, speak) {
                  breaks = pages;
                  follow = speak;
                  body = text;
                  offset = anchor;
                  return const SizedBox(height: 50);
                },
          ),
        ),
      );
      await tester.pumpAndSettle();
      if (mode == PageTurnMode.scroll) {
        await tester.drag(find.byType(ListView), const Offset(0, -540));
      } else {
        await tester.tapAt(const Offset(360, 415));
      }
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(195, 415));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('听书'));
      await tester.pumpAndSettle();
      expect(offset, greaterThan(0));
      expect(body, TextPaginator.buildNormalizedBodyText(content));
      if (mode == PageTurnMode.simulation) {
        final canvas = tester.widget<MinimalReaderCanvas>(
          find.byType(MinimalReaderCanvas),
        );
        expect(offset, canvas.pages[1].firstBodyOffset);
        final next = canvas.pages[2].firstBodyOffset;
        expect(breaks, contains(next));
        follow(next);
        await tester.pumpAndSettle();
        expect(tester.widget<MinimalReaderCanvas>(
          find.byType(MinimalReaderCanvas),
        ).currentPageIndex, 2);
        expect(offset, canvas.pages[1].firstBodyOffset);
      } else {
        expect(breaks, isEmpty);
      }
    });
  }

  for (final enabled in [true, false]) {
    testWidgets('双栏听书自动翻页 enabled=$enabled', (tester) async {
      tester.view.physicalSize = const Size(1000, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      late ValueChanged<int> speak;
      await tester.pumpWidget(
        MaterialApp(
          home: ReaderScreen(
            book: onlineBook,
            chapters: sampleChapters,
            readerSettings: const ReaderSettings(twoColumnOnWideScreen: true),
            ttsSettings: TtsSettings(autoPageTurn: enabled),
            themePreset: ThemePreset.paperLight,
            accentPreset: AccentPreset.slateTeal,
            onUpdateReaderSettings: (_) {},
            onSelectThemePreset: (_) {},
            loadChapterContent: (_, {forceRefresh = false}) async =>
                '白日依山尽，黄河入海流。\n' * 100,
            ttsOverlayBuilder:
                (_, close, title, text, next, start, anchor, playing, cuts, onOffset) {
                  speak = onOffset;
                  expect(cuts.isNotEmpty, enabled);
                  return const SizedBox(height: 50);
                },
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(500, 320));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('听书'));
      await tester.pumpAndSettle();
      MinimalReaderCanvas canvas() =>
          tester.widget<MinimalReaderCanvas>(find.byType(MinimalReaderCanvas));
      speak(canvas().pages[1].firstBodyOffset);
      await tester.pumpAndSettle();
      expect(canvas().currentPageIndex, 0);
      speak(canvas().pages[2].firstBodyOffset);
      await tester.pumpAndSettle();
      expect(canvas().currentPageIndex, enabled ? 2 : 0);
    });
  }

  testWidgets('opening from a note restores its page on the first layout', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const note = ReadingHighlight(
      id: 'outside-reader-note',
      bookId: 'b1',
      chapterIndex: 1,
      chapterTitle: '第二章 潮落',
      startOffset: 0,
      endOffset: 4,
      selectedText: '末尾标记',
    );
    final saved = <(int, int)>[];
    await tester.pumpWidget(MaterialApp(
      home: ReaderScreen(
        book: onlineBook,
        chapters: sampleChapters,
        initialHighlight: note,
        highlights: const [note],
        readerSettings: const ReaderSettings(pageTurnMode: PageTurnMode.cover),
        themePreset: ThemePreset.paperLight,
        accentPreset: AccentPreset.slateTeal,
        onUpdateReaderSettings: (_) {},
        onSelectThemePreset: (_) {},
        loadChapterContent: (_, {forceRefresh = false}) async =>
            [...List.filled(100, '这是普通段落，前面没有任何笔记。'), note.selectedText].join('\n'),
        onProgressChanged: ({required chapterIndex, required chapterTitle, required pageIndex, required progress}) {
          saved.add((chapterIndex, pageIndex));
        },
      ),
    ));
    await tester.pumpAndSettle();
    expect(saved.first.$1, 1);
    expect(saved.first.$2, greaterThan(0));
    await tester.pump(const Duration(seconds: 2));
  });

  for (final mode in [PageTurnMode.cover, PageTurnMode.scroll]) {
    testWidgets('downswipe adds rather than toggles a bookmark in $mode', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final bookmarks = <Bookmark>[];
      var removed = 0;
      late StateSetter refresh;
      await tester.pumpWidget(MaterialApp(
        home: StatefulBuilder(builder: (context, setState) {
          refresh = setState;
          return ReaderScreen(
            book: onlineBook,
            chapters: sampleChapters,
            readerSettings: ReaderSettings(pageTurnMode: mode),
            themePreset: ThemePreset.paperLight,
            accentPreset: AccentPreset.slateTeal,
            onUpdateReaderSettings: (_) {},
            onSelectThemePreset: (_) {},
            bookmarks: List.of(bookmarks),
            onAddBookmark: (bookmark) => refresh(() => bookmarks.add(bookmark)),
            onRemoveBookmark: (_) => removed++,
            loadChapterContent: (_, {forceRefresh = false}) async =>
                List.filled(40, 'A readable paragraph.').join('\n'),
          );
        }),
      ));
      await tester.pumpAndSettle();

      const bodyStart = Offset(180, 320);
      const headerStart = Offset(130, 21);
      if (mode == PageTurnMode.scroll) {
        await tester.dragFrom(bodyStart, const Offset(0, 135));
        await tester.pumpAndSettle();
        expect(bookmarks, isEmpty);
      }
      final start = mode == PageTurnMode.scroll ? headerStart : bodyStart;
      final canceled = await tester.startGesture(start);
      await canceled.moveBy(const Offset(0, 100));
      await canceled.moveBy(const Offset(0, 100));
      await canceled.cancel();
      await tester.pumpAndSettle();
      expect(bookmarks, isEmpty);

      await tester.dragFrom(start, const Offset(0, 135));
      await tester.pumpAndSettle();
      expect(bookmarks.single.chapterIndex, 0);

      await tester.dragFrom(start, const Offset(0, 135));
      await tester.pumpAndSettle();
      expect(bookmarks, hasLength(1));
      expect(removed, 0);
    });
  }

  for (final challenge in [false, true]) {
    testWidgets('Failed chapter does not save progress; retry restores page (challenge: $challenge)', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final saved = <(int, int)>[];
      final attempts = <(int, bool)>[];
      var verifications = 0;
      await tester.pumpWidget(MaterialApp(
        home: ReaderScreen(
          book: onlineBook.copyWith(currentChapterIndex: 1, currentPageIndex: 3),
          chapters: sampleChapters,
          readerSettings: const ReaderSettings(),
          themePreset: ThemePreset.paperLight,
          accentPreset: AccentPreset.slateTeal,
          onUpdateReaderSettings: (_) {},
          onSelectThemePreset: (_) {},
          onProgressChanged: ({required chapterIndex, required chapterTitle, required pageIndex, required progress}) {
            saved.add((chapterIndex, pageIndex));
          },
          onVerifyInWebView: (_, __, ___) async => ++verifications > 1,
          loadChapterContent: (chapter, {forceRefresh = false}) async {
            attempts.add((chapter.index, forceRefresh));
            if (attempts.length == 1) {
              if (challenge) {
                throw const AntiBotChallengeException('verification needed', challengeUrl: 'https://example.invalid/');
              }
              throw StateError('offline');
            }
            return List.filled(140, 'A long paragraph with enough words to fill many pages.').join('\n');
          },
        ),
      ));
      await tester.pumpAndSettle();
      expect(saved, isEmpty);
      expect(verifications, challenge ? 1 : 0);
      await tester.tap(find.text(challenge ? '打开 WebView 验证' : '重试'));
      await tester.pumpAndSettle();
      expect(attempts, [(1, false), (1, true)]);
      expect(saved.last, (1, 3));
      await tester.tapAt(const Offset(370, 420));
      await tester.pumpAndSettle();
      expect(saved.last, (1, 4));
    });
  }

  testWidgets('Failed next chapter leaves last readable chapter saved', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final saved = <(int, int)>[];
    final attempts = <int>[];
    await tester.pumpWidget(MaterialApp(
      home: ReaderScreen(
        book: onlineBook,
        chapters: sampleChapters,
        readerSettings: const ReaderSettings(),
        themePreset: ThemePreset.paperLight,
        accentPreset: AccentPreset.slateTeal,
        onUpdateReaderSettings: (_) {},
        onSelectThemePreset: (_) {},
        onProgressChanged: ({required chapterIndex, required chapterTitle, required pageIndex, required progress}) {
          saved.add((chapterIndex, pageIndex));
        },
        loadChapterContent: (chapter, {forceRefresh = false}) async {
          attempts.add(chapter.index);
          if (chapter.index == 1 && !forceRefresh) throw StateError('offline');
          return 'Single page';
        },
      ),
    ));
    await tester.pumpAndSettle();
    expect(saved, [(0, 0)]);
    await tester.tapAt(const Offset(370, 420));
    await tester.pumpAndSettle();
    expect(attempts, [0, 1]);
    expect(saved, [(0, 0)]);
    await tester.tap(find.text('\u91cd\u8bd5'));
    await tester.pumpAndSettle();
    expect(attempts, [0, 1, 1]);
    expect(saved, [(0, 0), (1, 0)]);
  });

  group('ReaderScreen Redesign (R1-R7)', () {
    testWidgets('R1 Head has strictly 3 icon-only buttons, refresh handles success & failure, local disables change-source',
        (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      var failNextRefresh = true;
      var refreshCalls = 0;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(ThemePreset.paperLight, AccentPreset.slateTeal),
          home: ReaderScreen(
            book: onlineBook,
            chapters: sampleChapters,
            readerSettings: const ReaderSettings(),
            themePreset: ThemePreset.paperLight,
            accentPreset: AccentPreset.slateTeal,
            onUpdateReaderSettings: (_) {},
            onSelectThemePreset: (_) {},
            loadChapterContent: (chapter, {forceRefresh = false}) async {
              if (forceRefresh) {
                refreshCalls++;
                if (failNextRefresh) {
                  throw StateError('network offline');
                }
                return '刷新后的全新正文内容。';
              }
              return '初始缓存章节正文内容。';
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('初始缓存章节正文内容'), findsOneWidget);

      // Tap center to show overlay
      await tester.tapAt(const Offset(195, 420));
      await tester.pumpAndSettle();

      // Strictly 3 icon buttons in Head right area, no text pills like '本地' or '换源' text
      final head = find.byType(ReaderHeadOverlay);
      expect(head, findsOneWidget);
      expect(
        find.descendant(of: head, matching: find.byTooltip('换源')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: head, matching: find.byTooltip('刷新')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: head, matching: find.byTooltip('更多')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: head, matching: find.text('换源')),
        findsNothing,
      );
      expect(
        find.descendant(of: head, matching: find.byTooltip('全书搜索')),
        findsNothing,
      );

      // Refresh failure preserves original content & shows failure snackbar
      await tester.tap(find.descendant(of: head, matching: find.byTooltip('刷新')));
      await tester.pumpAndSettle();
      expect(refreshCalls, 1);
      expect(find.text('刷新失败，请检查网络或书源'), findsOneWidget);
      expect(find.textContaining('初始缓存章节正文内容'), findsOneWidget);

      // Refresh success updates body & shows success toast
      failNextRefresh = false;
      await tester.tap(find.descendant(of: head, matching: find.byTooltip('刷新')));
      await tester.pumpAndSettle();
      expect(refreshCalls, 2);
      expect(find.text('已刷新当前章节'), findsOneWidget);
      expect(find.textContaining('刷新后的全新正文内容'), findsOneWidget);

      // Local book change-source tap shows unsupported tip
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(ThemePreset.paperLight, AccentPreset.slateTeal),
          home: ReaderScreen(
            key: const ValueKey<String>('local-reader'),
            book: localBook,
            chapters: sampleChapters,
            readerSettings: const ReaderSettings(),
            themePreset: ThemePreset.paperLight,
            accentPreset: AccentPreset.slateTeal,
            onUpdateReaderSettings: (_) {},
            onSelectThemePreset: (_) {},
            loadChapterContent: (chapter, {forceRefresh = false}) async => '本地内容',
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(195, 420));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('换源'));
      await tester.pumpAndSettle();
      expect(find.text('本地书籍不支持换源'), findsOneWidget);
    });

    testWidgets('R2 More sheet renders book info card, 4x2 grid, bookmark toggle, address, loginUi, replace return reload & chapter download',
        (tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      var replaceRuleApplied = false;
      var infoOpened = false;
      var chapterDownloadOpened = false;
      String? savedVarJson;
      final bookmarks = <Bookmark>[];

      const sourceWithLoginUi = BookSource(
        url: 'https://src.example',
        name: '测试站源',
        loginUi: '[{"name":"账号","type":"text"},{"name":"密码","type":"password"}]',
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(ThemePreset.paperLight, AccentPreset.slateTeal),
          home: StatefulBuilder(
            builder: (context, setHostState) => ReaderScreen(
              book: onlineBook,
              chapters: sampleChapters,
              matchedSource: sourceWithLoginUi,
              bookmarks: List<Bookmark>.unmodifiable(bookmarks),
              readerSettings: const ReaderSettings(),
              themePreset: ThemePreset.paperLight,
              accentPreset: AccentPreset.slateTeal,
              onUpdateReaderSettings: (_) {},
              onSelectThemePreset: (_) {},
              onAddBookmark: (bm) => setHostState(() => bookmarks.add(bm)),
              onRemoveBookmark: (id) => setHostState(
                () => bookmarks.removeWhere((b) => b.id == id),
              ),
              onOpenBookInfo: () async => infoOpened = true,
              onOpenChapterDownload: () => chapterDownloadOpened = true,
              onOpenReplaceRules: () async => replaceRuleApplied = true,
              onSaveSourceVariable: (_, val) async => savedVarJson = val,
              loadChapterContent: (chapter, {forceRefresh = false}) async =>
                  replaceRuleApplied ? '净化后纯净正文。' : '含广告水印的正文。',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tapAt(const Offset(187, 400));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('更多'));
      await tester.pumpAndSettle();

      expect(find.text('书籍与更多功能'), findsOneWidget);
      expect(find.text('青崖问道录'), findsAtLeastNWidgets(1));
      expect(find.text('墨客'), findsOneWidget);
      expect(find.text('详情'), findsOneWidget);
      for (final label in const <String>[
        '书源登录',
        '正文地址',
        '添加书签',
        '搜索正文',
        '替换净化',
        '换源',
        '刷新',
        '分章下载',
      ]) {
        expect(find.text(label), findsOneWidget);
      }

      // Toggle bookmark inside More sheet -> turns to 已添书签
      await tester.tap(find.text('添加书签'));
      await tester.pumpAndSettle();
      expect(find.text('已添书签'), findsOneWidget);
      expect(bookmarks, hasLength(1));

      expect(find.text('批量下载'), findsNothing);
      expect(find.text('敬请期待'), findsNothing);
      await tester.tap(find.text('分章下载'));
      await tester.pumpAndSettle();
      expect(chapterDownloadOpened, isTrue);
      expect(find.text('书籍与更多功能'), findsNothing);

      // Re-open More -> test 替换净化 returns and reloads chapter
      await tester.tap(find.byTooltip('更多'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('替换净化'));
      await tester.pumpAndSettle();
      expect(replaceRuleApplied, isTrue);
      expect(find.textContaining('净化后纯净正文'), findsOneWidget);

      // Re-open More -> test 详情
      await tester.tap(find.byTooltip('更多'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('详情'));
      await tester.pumpAndSettle();
      expect(infoOpened, isTrue);

      // Re-open More -> test 书源登录 loginUi form
      await tester.tap(find.byTooltip('更多'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('书源登录'));
      await tester.pumpAndSettle();
      expect(find.text('账号'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'alice');
      await tester.tap(find.text('保存登录信息'));
      await tester.pumpAndSettle();
      expect(savedVarJson, contains('alice'));
    });

    testWidgets('R3 Bottom 4-item dock, slider modes, Right-edge 3-item dock, TTS spacing & live AI context',
        (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      var settings = const ReaderSettings(autoTurnSeconds: 3);
      var themePreset = ThemePreset.warmPaper;
      ReaderAiContext? capturedAiCtx;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(themePreset, AccentPreset.slateTeal),
          home: StatefulBuilder(
            builder: (context, setHostState) => ReaderScreen(
              book: onlineBook,
              chapters: sampleChapters,
              readerSettings: settings,
              themePreset: themePreset,
              accentPreset: AccentPreset.slateTeal,
              onUpdateReaderSettings: (next) =>
                  setHostState(() => settings = next),
              onSelectThemePreset: (next) =>
                  setHostState(() => themePreset = next),
              loadChapterContent: (chapter, {forceRefresh = false}) async =>
                  chapter.index == 0 ? '第一章内容' : '第二章实时内容供AI解读',
              aiSheetBuilder: (ctx, aiCtx) {
                capturedAiCtx = aiCtx;
                return Text('${aiCtx.chapterTitle}::${aiCtx.chapterContent}');
              },
              ttsOverlayBuilder: (ctx, onClose, chTitle, chText, onNext, startText,
                      charOff, onPlaying, breaks, follow) =>
                  Container(
                key: const Key('mock-tts-bar'),
                height: 60,
                color: Colors.teal,
                child: Text('TTS:$chTitle'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tapAt(const Offset(195, 420));
      await tester.pumpAndSettle();

      // Strictly 4 items in BottomDock
      final dock = find.byType(ReaderBottomDock);
      expect(find.descendant(of: dock, matching: find.text('目录')), findsOneWidget);
      expect(find.descendant(of: dock, matching: find.text('排版')), findsOneWidget);
      expect(find.descendant(of: dock, matching: find.text('AI')), findsOneWidget);
      expect(find.descendant(of: dock, matching: find.text('设置')), findsOneWidget);
      expect(find.descendant(of: dock, matching: find.byTooltip('听书')), findsNothing);
      expect(find.descendant(of: dock, matching: find.text('更多')), findsNothing);

      // Right-edge dock has 听书 / 自动 / 夜间
      final rightDock = find.byType(ReaderRightEdgeDock);
        expect(
          find.descendant(of: rightDock, matching: find.byType(Text)),
          findsNothing,
        );
        expect(
          find.descendant(of: rightDock, matching: find.byTooltip('听书')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: rightDock, matching: find.byTooltip('自动阅读')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: rightDock, matching: find.byTooltip('切换夜间模式')),
          findsOneWidget,
        );

        final screenWidth =
            tester.view.physicalSize.width / tester.view.devicePixelRatio;
        expect(tester.getTopRight(rightDock).dx, closeTo(screenWidth, 1));
        final rightDockDyBeforeTts = tester.getTopLeft(rightDock).dy;

        // Toggle TTS -> Right-edge dock shifts upward without overlap
        await tester.tap(
          find.descendant(of: rightDock, matching: find.byTooltip('听书')),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('mock-tts-bar')), findsOneWidget);
        final rightDockBottomAfterTts = tester.getBottomLeft(rightDock).dy;
      final ttsTop = tester.getTopLeft(find.byKey(const Key('mock-tts-bar'))).dy;
      expect(tester.getTopLeft(rightDock).dy, lessThan(rightDockDyBeforeTts));
      expect(ttsTop - rightDockBottomAfterTts, greaterThanOrEqualTo(14.0));

      // Night/Day toggle restores warmPaper
      await tester.tap(find.descendant(of: rightDock, matching: find.byTooltip('切换夜间模式')));
      await tester.pumpAndSettle();
      expect(themePreset, ThemePreset.inkDark);
      await tester.tap(find.descendant(of: rightDock, matching: find.byTooltip('切换白天模式')));
      await tester.pumpAndSettle();
      expect(themePreset, ThemePreset.warmPaper);

      // Jump to chapter 2 via next-chapter button, then open AI -> live chapter 2 context
      await tester.tap(find.byTooltip('下一章'));
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: dock, matching: find.text('AI')));
      await tester.pumpAndSettle();
      expect(capturedAiCtx?.chapterTitle, '第二章 潮落');
      expect(capturedAiCtx?.chapterContent, contains('第二章实时内容供AI解读'));
    });

    testWidgets('R4 Directory 3 tabs fit on 375px, toggle order, jump to note & R5 5 turn modes & R6 Lock screen',
        (tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      var settings = const ReaderSettings();
      var turnNextCalls = 0;

      final highlights = <ReadingHighlight>[
        const ReadingHighlight(
          id: 'hl-jump',
          bookId: 'b1',
          chapterIndex: 1,
          chapterTitle: '第二章 潮落',
          startOffset: 2,
          endOffset: 8,
          selectedText: '第二章关键划线',
          note: '跨章定位笔记',
          colorIndex: 1,
          createdAtEpochMs: 5000,
          updatedAtEpochMs: 5000,
        ),
      ];

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(ThemePreset.paperLight, AccentPreset.slateTeal),
          home: StatefulBuilder(
            builder: (context, setHostState) => ReaderScreen(
              book: onlineBook,
              chapters: sampleChapters,
              highlights: highlights,
              readerSettings: settings,
              themePreset: ThemePreset.paperLight,
              accentPreset: AccentPreset.slateTeal,
              onUpdateReaderSettings: (next) =>
                  setHostState(() => settings = next),
              onSelectThemePreset: (_) {},
              loadChapterContent: (chapter, {forceRefresh = false}) async {
                if (chapter.index == 1) {
                  turnNextCalls++;
                  return '第二章关键划线就在这里。';
                }
                return '第一章正文内容。';
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tapAt(const Offset(187, 400));
      await tester.pumpAndSettle();

      // Open R4 目录三 Tab
      await tester.tap(find.text('目录'));
      await tester.pumpAndSettle();
      final sheetScope = find.byType(BottomSheet);
      final indicatorFinder = find.descendant(
        of: sheetScope,
        matching: find.byKey(const ValueKey<String>('toc-tab-indicator-align')),
      );
      expect(find.text('目录、书签与笔记'), findsNothing);
      expect(
        find.descendant(of: sheetScope, matching: find.text('目录')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: sheetScope, matching: find.text('2')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: sheetScope, matching: find.text('书签')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: sheetScope, matching: find.text('0')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: sheetScope, matching: find.text('笔记')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: sheetScope, matching: find.text('1')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: sheetScope, matching: find.text('共 2 章 · 当前第 1 章')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: sheetScope, matching: find.text('定位')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: sheetScope, matching: find.text('正序')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: sheetScope, matching: find.byType(FloatingCard)),
        findsNothing,
      );
      expect(
        find.descendant(
          of: sheetScope,
          matching: find.byKey(
            const ValueKey<String>('toc-current-chapter-indicator'),
          ),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: sheetScope, matching: find.text('当前')),
        findsOneWidget,
      );
      expect(
        tester.widget<AnimatedAlign>(indicatorFinder).alignment,
        Alignment.bottomLeft,
      );

      // Toggle order to 倒序 in 目录
      await tester.tap(
        find.descendant(of: sheetScope, matching: find.text('正序')),
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: sheetScope, matching: find.text('倒序')),
        findsOneWidget,
      );
      final ch1Dy = tester
          .getTopLeft(
            find.descendant(of: sheetScope, matching: find.text('第二章 潮落')),
          )
          .dy;
      final ch0Dy = tester
          .getTopLeft(
            find.descendant(of: sheetScope, matching: find.text('第一章 云起')),
          )
          .dy;
      expect(ch1Dy, lessThan(ch0Dy));

      // Switch to 书签 empty state
      await tester.tap(
        find.descendant(of: sheetScope, matching: find.text('书签')),
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<AnimatedAlign>(indicatorFinder).alignment,
        Alignment.bottomCenter,
      );
      expect(
        find.descendant(of: sheetScope, matching: find.text('共 0 条书签')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: sheetScope, matching: find.text('定位')),
        findsNothing,
      );
      expect(
        find.descendant(of: sheetScope, matching: find.text('倒序')),
        findsOneWidget,
      );
      expect(find.text('暂无书签，可在右上角「更多」中添加书签'), findsOneWidget);

      // Switch to 笔记 Tab -> tap note jumps to chapter 1
      await tester.tap(
        find.descendant(of: sheetScope, matching: find.text('笔记')),
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<AnimatedAlign>(indicatorFinder).alignment,
        Alignment.bottomRight,
      );
      expect(
        find.descendant(of: sheetScope, matching: find.text('共 1 条划线与笔记')),
        findsOneWidget,
      );
      expect(find.text('跨章定位笔记'), findsOneWidget);
      await tester.tap(find.text('第二章关键划线'));
      await tester.pumpAndSettle();
      expect(turnNextCalls, 1);
      expect(find.textContaining('第二章关键划线就在这里'), findsOneWidget);

      // Open R5 排版 -> verify all 5 turn modes including 仿真
      await tester.tapAt(const Offset(187, 400));
      await tester.pumpAndSettle();
      await tester.tap(find.text('排版'));
      await tester.pumpAndSettle();
      for (final modeLabel in const <String>['仿真', '覆盖', '滑动', '滚动', '无动画']) {
        expect(find.widgetWithText(MinimalPill, modeLabel), findsOneWidget);
      }
      await tester.tap(find.widgetWithText(MinimalPill, '仿真'));
      await tester.pumpAndSettle();
      expect(settings.pageTurnMode, PageTurnMode.simulation);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      // Open R6 设置 -> verify 3 groups and test 锁定屏幕防误触
      await tester.tap(find.text('设置'));
      await tester.pumpAndSettle();
      expect(find.text('显示设置'), findsOneWidget);
      expect(find.text('翻页设置'), findsOneWidget);
      expect(find.text('菜单设置'), findsOneWidget);
      await tester.tap(find.text('立即锁定'));
      await tester.pumpAndSettle();

      expect(find.byType(ReaderLockOverlay), findsOneWidget);
      expect(find.text('点击解锁'), findsOneWidget);

      // Tap center while locked -> overlay must NOT open; hint shows
      await tester.tapAt(const Offset(187, 400));
      await tester.pumpAndSettle();
      expect(find.byType(ReaderHeadOverlay), findsNothing);
      expect(find.text('屏幕已锁定，点击右下角按钮解锁'), findsOneWidget);

      // Unlock -> restores normal reader interaction
      await tester.tap(find.text('点击解锁'));
      await tester.pumpAndSettle();
      expect(find.byType(ReaderLockOverlay), findsNothing);
      expect(find.text('屏幕已解锁'), findsOneWidget);
    });

    testWidgets('R7 Long-press selection opens 6-action bubble, supports copy, read aloud, dict, search, purify & highlight persistence',
        (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      String? clipboardText;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          final args = call.arguments as Map<dynamic, dynamic>;
          clipboardText = args['text'] as String?;
        }
        return null;
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null);
      });

      final rules = <ReplaceRule>[];
      final highlights = <ReadingHighlight>[];
      String? openedBrowserUrl;
      String? ttsStartText;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(ThemePreset.paperLight, AccentPreset.slateTeal),
          home: StatefulBuilder(
            builder: (context, setHostState) => ReaderScreen(
              book: onlineBook,
              chapters: sampleChapters,
              highlights: List<ReadingHighlight>.unmodifiable(highlights),
              readerSettings: const ReaderSettings(),
              themePreset: ThemePreset.paperLight,
              accentPreset: AccentPreset.slateTeal,
              onUpdateReaderSettings: (_) {},
              onSelectThemePreset: (_) {},
              onAddReplaceRule: (rule) async => rules.add(rule),
              onUpsertHighlight: (hl) async =>
                  setHostState(() => highlights.add(hl)),
              onOpenBrowserUrl: (url, {title = '', headers = const {}}) async {
                openedBrowserUrl = url;
              },
              ttsOverlayBuilder: (ctx, onClose, chTitle, chText, onNext,
                  startText, charOff, onPlaying, breaks, follow) {
                ttsStartText = startText;
                return const SizedBox(key: Key('r7-tts'), height: 50);
              },
              loadChapterContent: (chapter, {forceRefresh = false}) async {
                var body = '这是一个需要测试长按选词与划线笔记功能的完整段落文本。广告水印请删除。';
                for (final r in rules) {
                  body = body.replaceAll(r.pattern, r.replacement);
                }
                return body;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Long press on selectable body paragraph
      final bodyTextFinder = find.textContaining('长按选词与划线笔记');
      final center = tester.getCenter(bodyTextFinder);
      await tester.longPressAt(center);
      await tester.pumpAndSettle();

      // 6 actions visible
      expect(find.byType(ReaderSelectionActionBubble), findsOneWidget);
      for (final action in const <String>[
        '复制',
        '朗读',
        '字典',
        '搜索',
        '净化',
        '笔记',
      ]) {
        expect(find.text(action), findsOneWidget);
      }

      // 1. Copy
      await tester.tap(find.text('复制'));
      await tester.pumpAndSettle();
      expect(clipboardText, isNotNull);
      expect(clipboardText, isNotEmpty);
      expect(find.byType(ReaderSelectionActionBubble), findsNothing);

      // 2. Long press again -> Dict
      await tester.longPressAt(center);
      await tester.pumpAndSettle();
      await tester.tap(find.text('字典'));
      await tester.pumpAndSettle();
      expect(openedBrowserUrl, isNull);
      expect(find.byType(MinimalFlatTab), findsNWidgets(4));
      await tester.tap(find.text('汉典'));
      await tester.pumpAndSettle();
      expect(openedBrowserUrl, isNull);
      await tester.tap(find.text('打开网页'));
      await tester.pumpAndSettle();
      expect(openedBrowserUrl, startsWith('https://zdic.net/hans/'));

      // 3. Long press again -> Read Aloud
      await tester.longPressAt(center);
      await tester.pumpAndSettle();
      await tester.tap(find.text('朗读'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('r7-tts')), findsOneWidget);
      expect(ttsStartText, isNotEmpty);

      // 4. Long press again -> Search
      await tester.longPressAt(center);
      await tester.pumpAndSettle();
      await tester.tap(find.text('搜索'));
      await tester.pumpAndSettle();
      expect(find.text('全书内容搜索'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      // 5. Long press again -> Purify
      await tester.longPressAt(center);
      await tester.pumpAndSettle();
      await tester.tap(find.text('净化'));
      await tester.pumpAndSettle();
      expect(find.text('快速替换净化'), findsOneWidget);
      await tester.enterText(find.byType(TextField).at(1), '广告水印请删除。');
      await tester.tap(find.text('保存并立即净化'));
      await tester.pumpAndSettle();
      expect(rules, hasLength(1));
      expect(rules.single.isRegex, isFalse);
      expect(find.textContaining('广告水印请删除'), findsNothing);

      // 6. Long press again -> Note
      await tester.longPressAt(center);
      await tester.pumpAndSettle();
      await tester.tap(find.text('笔记'));
      await tester.pumpAndSettle();
      expect(find.text('划线与笔记'), findsOneWidget);
      expect(find.text('保存划线'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, '重点批注测试');
      await tester.pump();
      await tester.tap(find.text('保存笔记'));
      await tester.pumpAndSettle();
      expect(highlights, hasLength(1));
      expect(highlights.single.note, '重点批注测试');
    });

    testWidgets(
        'R4 v1.1 TOC sheet: 1361 chapters on 375px narrow screen, sliding indicator, locate in asc/desc, close & 3 empty states',
        (tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final manyChapters = List<BookChapter>.generate(
        1361,
        (i) => BookChapter(
          id: 'ch-$i',
          bookId: 'b1',
          index: i,
          title: '第 ${i + 1} 章 风起云涌',
          url: 'https://book.example/ch/$i',
        ),
      );
      const twoBookmarks = <Bookmark>[
        Bookmark(
          id: 'bm-1',
          bookId: 'b1',
          chapterIndex: 10,
          chapterTitle: '第 11 章 山雨欲来',
          excerpt: '山雨欲来风满楼。',
          createdAtEpochMs: 1000,
        ),
        Bookmark(
          id: 'bm-2',
          bookId: 'b1',
          chapterIndex: 37,
          chapterTitle: '第 38 章 风起云涌',
          excerpt: '风起云涌之际。',
          createdAtEpochMs: 2000,
        ),
      ];
      const oneHighlight = <ReadingHighlight>[
        ReadingHighlight(
          id: 'hl-1',
          bookId: 'b1',
          chapterIndex: 37,
          chapterTitle: '第 38 章 风起云涌',
          startOffset: 0,
          endOffset: 6,
          selectedText: '长风破浪会有时',
          note: '重点批注',
          colorIndex: 0,
          createdAtEpochMs: 3000,
          updatedAtEpochMs: 3000,
        ),
      ];

      late BuildContext hostContext;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(ThemePreset.paperLight, AccentPreset.slateTeal),
          home: Scaffold(
            body: Builder(
              builder: (context) {
                hostContext = context;
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      );

      unawaited(
        showReaderTocSheet(
          context: hostContext,
          chapters: manyChapters,
          currentChapterIndex: 37,
          bookmarks: twoBookmarks,
          highlights: oneHighlight,
          onSelectChapter: (_) {},
          onSelectBookmark: (_) {},
          onDeleteBookmark: (_) {},
          onSelectHighlight: (_) {},
          onEditHighlight: (_) async {},
          onDeleteHighlight: (_) {},
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final sheetScope = find.byType(BottomSheet);
      expect(sheetScope, findsOneWidget);
      expect(
        find.descendant(of: sheetScope, matching: find.text('目录')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: sheetScope, matching: find.text('1361')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: sheetScope, matching: find.text('书签')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: sheetScope, matching: find.text('2')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: sheetScope, matching: find.text('笔记')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: sheetScope, matching: find.text('1')),
        findsOneWidget,
      );

      final tab0Rect = tester.getRect(
        find
            .ancestor(
              of: find.descendant(of: sheetScope, matching: find.text('目录')),
              matching: find.byType(InkWell),
            )
            .first,
      );
      final tab1Rect = tester.getRect(
        find
            .ancestor(
              of: find.descendant(of: sheetScope, matching: find.text('书签')),
              matching: find.byType(InkWell),
            )
            .first,
      );
      final tab2Rect = tester.getRect(
        find
            .ancestor(
              of: find.descendant(of: sheetScope, matching: find.text('笔记')),
              matching: find.byType(InkWell),
            )
            .first,
      );
      expect(tab0Rect.top, tab1Rect.top);
      expect(tab1Rect.top, tab2Rect.top);
      expect((tab0Rect.width - tab1Rect.width).abs(), lessThan(1.0));
      expect((tab1Rect.width - tab2Rect.width).abs(), lessThan(1.0));

      expect(
        find.descendant(of: sheetScope, matching: find.byType(FloatingCard)),
        findsNothing,
      );
      expect(
        find.descendant(
          of: sheetScope,
          matching: find.text('共 1361 章 · 当前第 38 章'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: sheetScope, matching: find.text('第 38 章 风起云涌')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: sheetScope, matching: find.text('当前')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: sheetScope,
          matching: find.byKey(
            const ValueKey<String>('toc-current-chapter-indicator'),
          ),
        ),
        findsOneWidget,
      );

      // Scroll away from chapter 38, then tap 定位 in ascending order
      final listFinder = find.descendant(
        of: sheetScope,
        matching: find.byType(ListView),
      );
      await tester.drag(listFinder, const Offset(0, -1500));
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: sheetScope, matching: find.text('第 38 章 风起云涌')),
        findsNothing,
      );
      await tester.tap(
        find.descendant(of: sheetScope, matching: find.text('定位')),
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: sheetScope, matching: find.text('第 38 章 风起云涌')),
        findsOneWidget,
      );

      // Switch to 倒序, verify chapter 38 is offscreen, then tap 定位
      await tester.tap(
        find.descendant(of: sheetScope, matching: find.text('正序')),
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: sheetScope, matching: find.text('倒序')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: sheetScope, matching: find.text('第 38 章 风起云涌')),
        findsNothing,
      );
      await tester.tap(
        find.descendant(of: sheetScope, matching: find.text('定位')),
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: sheetScope, matching: find.text('第 38 章 风起云涌')),
        findsOneWidget,
      );

      // Verify sliding indicator across all 3 tabs
      final indicatorFinder = find.descendant(
        of: sheetScope,
        matching: find.byKey(const ValueKey<String>('toc-tab-indicator-align')),
      );
      expect(
        tester.widget<AnimatedAlign>(indicatorFinder).alignment,
        Alignment.bottomLeft,
      );
      await tester.tap(
        find.descendant(of: sheetScope, matching: find.text('书签')),
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<AnimatedAlign>(indicatorFinder).alignment,
        Alignment.bottomCenter,
      );
      await tester.tap(
        find.descendant(of: sheetScope, matching: find.text('笔记')),
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<AnimatedAlign>(indicatorFinder).alignment,
        Alignment.bottomRight,
      );

      // Close sheet via close button
      await tester.tap(
        find.descendant(of: sheetScope, matching: find.byTooltip('关闭')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);

      // Re-open with all empty states
      unawaited(
        showReaderTocSheet(
          context: hostContext,
          chapters: const <BookChapter>[],
          currentChapterIndex: 0,
          bookmarks: const <Bookmark>[],
          highlights: const <ReadingHighlight>[],
          onSelectChapter: (_) {},
          onSelectBookmark: (_) {},
          onDeleteBookmark: (_) {},
          onSelectHighlight: (_) {},
          onEditHighlight: (_) async {},
          onDeleteHighlight: (_) {},
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      expect(
        find.descendant(of: sheetScope, matching: find.text('共 0 章')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: sheetScope, matching: find.text('定位')),
        findsNothing,
      );
      expect(
        find.descendant(of: sheetScope, matching: find.text('暂无章节目录')),
        findsOneWidget,
      );

      await tester.tap(
        find.descendant(of: sheetScope, matching: find.text('书签')),
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: sheetScope, matching: find.text('共 0 条书签')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: sheetScope,
          matching: find.text('暂无书签，可在右上角「更多」中添加书签'),
        ),
        findsOneWidget,
      );

      await tester.tap(
        find.descendant(of: sheetScope, matching: find.text('笔记')),
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: sheetScope, matching: find.text('共 0 条划线与笔记')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: sheetScope,
          matching: find.text('暂无划线与笔记，长按正文选择文字即可添加'),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  });
}
