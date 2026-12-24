import 'dart:async';
import 'dart:convert';

import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:feature_discover/feature_discover.dart';
import 'package:feature_discover/src/widgets/discover_kind_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'DiscoverScreen persists view toggle, shows intro + latestChapter, and opens long-press quick menu',
    (tester) async {
      final viewChanges = <bool>[];
      DiscoverSearchBook? addedBook;
      DiscoverSearchBook? searchedBook;
      DiscoverSearchBook? openedBook;

      const source = BookSource(
        url: 'https://discover-ux.example',
        name: '体验源',
        exploreUrl: '热榜::/hot',
      );
      const book = DiscoverSearchBook(
        title: '星海漫游',
        author: '猫猫',
        bookUrl: '/book/1',
        sourceUrl: 'https://discover-ux.example',
        sourceName: '体验源',
        intro: '一段关于星际旅行的简洁介绍。',
        latestChapter: '第 102 章 归航',
        wordCount: '120万字',
        kind: '科幻,星际',
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(ThemePreset.paperLight, AccentPreset.slateTeal),
          home: Scaffold(
            body: DiscoverScreen(
              sources: const [source],
              initialGridView: false,
              onGridViewChanged: viewChanges.add,
              onOpenSources: () {},
              onOpenBookInfo: (b) => openedBook = b,
              onAddToBookshelf: (b) => addedBook = b,
              onSearchSameTitle: (b) => searchedBook = b,
              onExplore: (_, _, _) async => const [book],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Both intro and latestChapter are shown simultaneously.
      expect(find.text('一段关于星际旅行的简洁介绍。'), findsOneWidget);
      expect(find.text('最新: 第 102 章 归航'), findsOneWidget);
      expect(find.textContaining('120万字'), findsOneWidget);

      // Long-press quick menu supports add-to-shelf and search-same-title.
      await tester.longPress(find.text('星海漫游').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('加入书架'));
      await tester.pumpAndSettle();
      expect(addedBook?.title, '星海漫游');

      await tester.longPress(find.text('星海漫游').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('搜索同名书'));
      await tester.pumpAndSettle();
      expect(searchedBook?.title, '星海漫游');

      await tester.tap(find.text('星海漫游').last);
      await tester.pumpAndSettle();
      expect(openedBook?.title, '星海漫游');

      // Toggling view mode reports back via onGridViewChanged.
      await tester.tap(find.byKey(const ValueKey<String>('discover-view-toggle')));
      await tester.pumpAndSettle();
      expect(viewChanges, <bool>[true]);
    },
  );

  testWidgets(
    'DiscoverScreen shows stale-while-revalidate snapshot instantly on tab switch back',
    (tester) async {
      const source = BookSource(
        url: 'https://swr.example',
        name: '瞬开源',
        exploreUrl: '热榜::/hot\n新书::/new',
      );
      const hotBook = DiscoverSearchBook(
        title: '热榜之王',
        author: '作者A',
        bookUrl: '/h1',
        sourceUrl: 'https://swr.example',
        sourceName: '瞬开源',
      );
      const newBook = DiscoverSearchBook(
        title: '新书先锋',
        author: '作者B',
        bookUrl: '/n1',
        sourceUrl: 'https://swr.example',
        sourceName: '瞬开源',
      );
      final hotSecondLoad = Completer<List<DiscoverSearchBook>>();
      var hotLoads = 0;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DiscoverScreen(
              sources: const [source],
              onOpenSources: () {},
              onExplore: (_, url, _) async {
                if (url == '/hot') {
                  hotLoads++;
                  if (hotLoads == 1) return const [hotBook];
                  return hotSecondLoad.future;
                }
                return const [newBook];
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('热榜之王'), findsWidgets);

      await tester.tap(find.text('新书'));
      await tester.pumpAndSettle();
      expect(find.text('新书先锋'), findsWidgets);

      // Switch back to 热榜: cached book renders immediately BEFORE network resolves!
      await tester.tap(find.text('热榜'));
      await tester.pump();
      expect(find.text('热榜之王'), findsWidgets);
      hotSecondLoad.complete(const [hotBook]);
      await tester.pumpAndSettle();
      expect(hotLoads, 2);
    },
  );

  testWidgets(
    'Source picker shows search and recent strip when >5 sources exist',
    (tester) async {
      final sources = <BookSource>[
        for (var i = 1; i <= 7; i++)
          BookSource(
            url: 'https://s$i.example',
            name: '书源$i号',
            group: i <= 3 ? '精选' : '综合',
            exploreUrl: '热榜::/hot',
          ),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DiscoverScreen(
              sources: sources,
              recentSourceUrls: const ['https://s2.example', 'https://s5.example'],
              onOpenSources: () {},
              onExplore: (_, _, _) async => const [],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.keyboard_arrow_down_rounded).first);
      await tester.pumpAndSettle();

      expect(find.text('最近使用'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '书源7');
      await tester.pumpAndSettle();
      expect(find.widgetWithText(AppChoiceRow, '书源7号'), findsOneWidget);
      expect(find.widgetWithText(AppChoiceRow, '书源1号'), findsNothing);
    },
  );

  testWidgets(
    'Kind picker filters >10 categories live and preserves original index',
    (tester) async {
      int? selectedIdx;
      final titles = <String>[for (var i = 0; i < 15; i++) '分类$i'];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showDiscoverKindPicker(
                  context: context,
                  kindTitles: titles,
                  activeIndex: 0,
                  onSelected: (idx) => selectedIdx = idx,
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), '分类12');
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(MinimalPill, '分类12'));
      await tester.pumpAndSettle();
      expect(selectedIdx, 12);
    },
  );

  testWidgets(
    'Config sheet collapses raw JSON behind toggle when form controls exist',
    (tester) async {
      final source = BookSource(
        url: 'https://cfg.example',
        name: '表单源',
        exploreUrl: '热榜::/hot',
        loginUi: jsonEncode([
          {'name': '账号', 'type': 'text'},
        ]),
        variable: '{"账号":"abc"}',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DiscoverScreen(
              sources: <BookSource>[source],
              onOpenSources: () {},
              onSaveSourceVariable: (_, _) async {},
              onExplore: (_, _, _) async => const [],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('发现页管理'));
      await tester.pumpAndSettle();

      expect(find.text('高级：源变量 JSON'), findsOneWidget);
      expect(find.text('{"pageSize": 20}'), findsNothing);

      await tester.tap(find.text('高级：源变量 JSON'));
      await tester.pumpAndSettle();
      expect(find.text('{"pageSize": 20}'), findsOneWidget);
    },
  );

  testWidgets(
    'SearchScreen auto-submits when initialQuery is provided',
    (tester) async {
      final queries = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SearchScreen(
              bookshelfBooks: const [],
              historyKeywords: const [],
              availableSources: const [],
              initialQuery: '星海漫游',
              onRecordKeyword: (_) async {},
              onSearch: (kw, {sourceUrls}) async {
                queries.add(kw);
                return const [];
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(queries, <String>['星海漫游']);
    },
  );

  testWidgets(
    'Floating category bar hides on scroll down and reappears BELOW top bar on scroll up',
    (tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1;
      tester.view.padding = const FakeViewPadding(top: 40);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPadding);

      const source = BookSource(
        url: 'https://float.example',
        name: '浮动源',
        exploreUrl: '男频\n热榜::/hot\n新书::/new\n女频\n言情::/yq',
      );
      final books = List.generate(
        30,
        (i) => DiscoverSearchBook(
          title: '书$i',
          author: '作者$i',
          bookUrl: '/b/$i',
          sourceUrl: 'https://float.example',
          sourceName: '浮动源',
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DiscoverScreen(
              sources: const [source],
              onOpenSources: () {},
              onExplore: (_, _, _) async => books,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final headerTitle = find.descendant(
        of: find.byType(AppPressInkWell).last,
        matching: find.text('浮动源'),
      );
      final titleBottom = tester.getRect(headerTitle).bottom;
      expect(tester.getRect(find.text('男频')).top, greaterThan(titleBottom));
      expect(tester.getRect(find.text('热榜')).top, greaterThan(titleBottom));

      // Scroll down far -> floating category bar hides.
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -600));
      await tester.pumpAndSettle();
      final slideDown = tester
          .widget<AnimatedSlide>(find.byType(AnimatedSlide).first)
          .offset;
      expect(slideDown.dy, lessThan(-1.0));

      // Slight upward scroll -> category bar slides cleanly back BELOW top bar!
      await tester.drag(find.byType(CustomScrollView), const Offset(0, 80));
      await tester.pumpAndSettle();
      final slideUp = tester
          .widget<AnimatedSlide>(find.byType(AnimatedSlide).first)
          .offset;
      expect(slideUp, Offset.zero);
      expect(
        tester.getRect(find.text('男频')).top,
        greaterThanOrEqualTo(titleBottom),
      );
      expect(
        tester.getRect(find.text('热榜')).top,
        greaterThanOrEqualTo(titleBottom),
      );
    },
  );
}
