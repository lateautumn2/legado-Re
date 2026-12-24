import 'dart:async';
import 'dart:convert';

import 'package:core_domain/core_domain.dart';
import 'package:core_network/core_network.dart';
import 'package:core_storage/core_storage.dart';
import 'package:design_system/design_system.dart';
import 'package:feature_ai/feature_ai.dart';
import 'package:feature_bookshelf/feature_bookshelf.dart';
import 'package:feature_discover/feature_discover.dart';
import 'package:feature_manga/feature_manga.dart';
import 'package:feature_reader/feature_reader.dart';
import 'package:feature_settings/feature_settings.dart';
import 'package:feature_source/feature_source.dart';
import 'package:feature_tts/feature_tts.dart';
import 'package:feature_video/feature_video.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reader_app/app/legado_app.dart';
import 'package:reader_app/app/providers.dart';
import 'package:reader_app/app/webview/interactive_webview_screen.dart';
import 'package:rule_engine/rule_engine.dart';

class _MockSourceHttpClient implements HttpClientPort {
  _MockSourceHttpClient(this.routes);

  final Map<String, NetworkResponse> routes;

  @override
  Future<NetworkResponse> send(NetworkRequest request) async {
    final hit = routes[request.url] ?? routes[Uri.decodeFull(request.url)];
    if (hit != null) {
      return hit;
    }
    return NetworkResponse(
      statusCode: 404,
      finalUrl: request.url,
      body: 'Not Found',
    );
  }
}

void main() {
  testWidgets('设置没有重复的阅读记录，关于页显示 Logo 并可打开协议和隐私声明', (tester) async {
    tester.view.physicalSize = const Size(420, 880);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const ProviderScope(child: LegadoApp()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('设置'));
    await tester.pumpAndSettle();

    final settings = find.byType(MyScreen);
    expect(find.descendant(of: settings, matching: find.byType(TextField)), findsNothing);
    expect(find.descendant(of: settings, matching: find.text('阅读统计')), findsNothing);
    final bottomReadingRecord = find.descendant(
      of: find.byType(FloatingBottomDock),
      matching: find.text('阅读统计'),
    );
    expect(bottomReadingRecord, findsOneWidget);
    await tester.tap(bottomReadingRecord);
    await tester.pumpAndSettle();
    expect(find.byType(ReadRecordScreen), findsOneWidget);
    await tester.tap(find.text('设置'));
    await tester.pumpAndSettle();
    final aboutEntry = find.widgetWithText(MinimalSettingRow, '关于');
    await tester.drag(
      find.descendant(of: settings, matching: find.byType(ListView)),
      const Offset(0, -850),
    );
    await tester.pumpAndSettle();
    await tester.tap(aboutEntry.hitTestable());
    await tester.pumpAndSettle();
    final about = find.byType(AboutScreen);
    expect(about, findsOneWidget);
    expect(find.text('阅读 Re'), findsOneWidget);
    expect(find.text('目标平台：Android、iOS、Windows。'), findsOneWidget);
    final logo = find.descendant(of: about, matching: find.byType(ReadingReLogo));
    expect(logo, findsOneWidget);

    await tester.ensureVisible(find.text('用户协议'));
    await tester.tap(find.text('用户协议'));
    await tester.pumpAndSettle();
    expect(find.byType(UserAgreementScreen), findsOneWidget);
    expect(find.text('开源许可'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('隐私声明'));
    await tester.tap(find.text('隐私声明'));
    await tester.pumpAndSettle();
    expect(find.byType(PrivacyStatementScreen), findsOneWidget);
    expect(find.text('在线阅读、查词与 AI'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('我的仅保留主题设置入口，仍可切换主题', (tester) async {
    tester.view.physicalSize = const Size(420, 880);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const ProviderScope(child: LegadoApp()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('设置'));
    await tester.pumpAndSettle();
    final menus = tester.widgetList<MinimalSettingRow>(find.descendant(
      of: find.byType(MyScreen),
      matching: find.byType(MinimalSettingRow),
    ));
    expect(menus, isNotEmpty);
    expect(menus.every((menu) => menu.subtitle == null), isTrue);
    expect(find.text('我的'), findsNothing);
    final themeEntry = find.text('主题设置');
    await tester.ensureVisible(themeEntry);
    expect(find.text('主题模式'), findsNothing);
    await tester.tap(themeEntry);
    await tester.pumpAndSettle();

    expect(find.byType(ThemeConfigScreen), findsOneWidget);
    expect(find.text('主题色'), findsOneWidget);
    expect(find.text('自定义主题色'), findsOneWidget);
    expect(find.text('强调色'), findsNothing);
    expect(find.text('莫奈动态取色'), findsNothing);
    await tester.ensureVisible(find.text('护眼暖纸'));
    await tester.tap(find.text('护眼暖纸'));
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(ThemeConfigScreen)),
    );
    expect(
      container.read(appSettingsProvider).themePreset,
      ThemePreset.warmPaper,
    );
  });

  testWidgets('字典管理从我的入口保存规则，并在重新进入时保留', (tester) async {
    tester.view.physicalSize = const Size(420, 880);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const ProviderScope(child: LegadoApp()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('设置'));
    await tester.pumpAndSettle();
    final entry = find.text('字典规则');
    await tester.ensureVisible(entry);
    await tester.tap(entry);
    await tester.pumpAndSettle();
    expect(find.byType(DictRulesScreen), findsOneWidget);

    await tester.tap(find.byTooltip('新增字典规则'));
    await tester.pumpAndSettle();
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), '样例词典');
    await tester.enterText(fields.at(1), 'https://example.com/?q={{key}}');
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(DictRulesScreen)),
    );
    expect(container.read(appSettingsProvider).effectiveDictionaryRules.last.name, '样例词典');

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.ensureVisible(entry);
    await tester.tap(entry);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('样例词典'),
      150,
      scrollable: find.descendant(
        of: find.byType(ReorderableListView),
        matching: find.byType(Scrollable),
      ),
    );
    expect(find.text('样例词典'), findsOneWidget);
  });

  testWidgets(
    'Fresh boot uses 4-Tab + detached Search Orb, empty Bookshelf, Search and long-press AI',
    (tester) async {
      tester.view.physicalSize = const Size(420, 880);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const ProviderScope(
          child: LegadoApp(),
        ),
      );
      await tester.pumpAndSettle();

      // 4-tab bottom bar matching original structure (without RSS/Web)
      expect(find.byType(FloatingBottomDock), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(FloatingBottomDock),
          matching: find.text('书架'),
        ),
        findsOneWidget,
      );
      expect(find.text('发现'), findsOneWidget);
      expect(find.text('阅读统计'), findsOneWidget);
      expect(find.text('设置'), findsOneWidget);

      // Zero fake seed books on fresh install
      expect(find.byType(BookshelfScreen), findsOneWidget);
      expect(find.text('书架暂无书籍'), findsOneWidget);
      expect(find.byType(BookEmptyGuide), findsOneWidget);
      expect(find.widgetWithText(FilledButton, '添加本地书籍'), findsOneWidget);
      expect(find.widgetWithText(TextButton, '书源管理'), findsOneWidget);
      expect(find.text('三体全集'), findsNothing);

      // Short press detached Search Orb -> SearchScreen
      await tester.tap(find.byIcon(Icons.search_rounded));
      await tester.pumpAndSettle();
      expect(find.byType(SearchScreen), findsOneWidget);
      expect(find.text('搜索历史'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      // Long press detached Search Orb -> AiAssistantScreen
      await tester.longPress(find.byIcon(Icons.search_rounded));
      await tester.pumpAndSettle();
      expect(find.byType(AiAssistantScreen), findsOneWidget);
      expect(find.text('AI 阅读助手'), findsOneWidget);
    },
  );

  testWidgets(
    'Full flow: import source -> Explore -> BookInfo -> Shelf -> Reader -> ReadRecord & ReplaceRule',
    (tester) async {
      tester.view.physicalSize = const Size(420, 880);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const sourceJson = '''
[
  {
    "bookSourceUrl": "https://mock.book",
    "bookSourceName": "全流程测试书源",
    "bookSourceGroup": "小说",
    "searchUrl": "https://mock.book/search?q={{key}}",
    "exploreUrl": "排行榜::\\n热榜::https://mock.book/explore?page={{page}}",
    "ruleSearch": {
      "bookList": ".item",
      "name": "a.title@text",
      "author": ".author@text",
      "bookUrl": "a.title@href"
    },
    "ruleExplore": {
      "bookList": ".item",
      "name": "a.title@text",
      "author": ".author@text",
      "kind": ".tag@text",
      "bookUrl": "a.title@href"
    },
    "ruleBookInfo": {
      "name": "h1@text",
      "author": ".meta-author@text",
      "intro": ".intro@text",
      "kind": ".tag@text",
      "tocUrl": "a.toc@href"
    },
    "ruleToc": {
      "chapterList": "#chapters li a",
      "chapterName": "text",
      "chapterUrl": "href"
    },
    "ruleContent": {
      "content": "#chapter-body@html"
    }
  }
]
''';

      final mockHttp = _MockSourceHttpClient(<String, NetworkResponse>{
        'https://mock.book/explore?page=1': const NetworkResponse(
          statusCode: 200,
          finalUrl: 'https://mock.book/explore?page=1',
          body: '''
            <html><body>
              <div class="item">
                <a class="title" href="/book/88">我不是戏神</a>
                <span class="author">三九音域</span>
                <span class="tag">已完结</span>
              </div>
            </body></html>
          ''',
        ),
        'https://mock.book/book/88': const NetworkResponse(
          statusCode: 200,
          finalUrl: 'https://mock.book/book/88',
          body: '''
            <html><body>
              <h1>我不是戏神</h1>
              <span class="meta-author">三九音域</span>
              <span class="tag">都市高武</span>
              <p class="intro">赤色流星划破夜空。</p>
              <a class="toc" href="/book/88/toc">目录</a>
            </body></html>
          ''',
        ),
        'https://mock.book/book/88/toc': const NetworkResponse(
          statusCode: 200,
          finalUrl: 'https://mock.book/book/88/toc',
          body: '''
            <html><body>
              <ul id="chapters">
                <li><a href="/book/88/1">第 1 章 起点</a></li>
                <li><a href="/book/88/2">第 2 章 红雨</a></li>
              </ul>
            </body></html>
          ''',
        ),
        'https://mock.book/book/88/1': const NetworkResponse(
          statusCode: 200,
          finalUrl: 'https://mock.book/book/88/1',
          body: '''
            <html><body>
              <div id="chapter-body"><p>真实章节正文第一段。</p></div>
            </body></html>
          ''',
        ),
        'https://mock.book/book/88/2': const NetworkResponse(
          statusCode: 200,
          finalUrl: 'https://mock.book/book/88/2',
          body: '<div id="chapter-body"><p>真实章节正文第二段。</p></div>',
        ),
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            httpClientProvider.overrideWithValue(mockHttp),
          ],
          child: const LegadoApp(),
        ),
      );
      await tester.pumpAndSettle();

      // 1. My -> SourceManage -> Import JSON
      await tester.tap(find.text('设置'));
      await tester.pumpAndSettle();
      expect(find.byType(MyScreen), findsOneWidget);
      expect(find.text('搜索设置与功能'), findsNothing);

      await tester.tap(find.text('书源管理'));
      await tester.pumpAndSettle();
      expect(find.byType(SourceManageScreen), findsOneWidget);

      await tester.tap(find.text('导入书源'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, sourceJson);
      await tester.tap(find.text('获取并导入'));
      await tester.pumpAndSettle();
      expect(find.text('全流程测试书源'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      // 2. My -> ReplaceRuleManage -> create rule
      await tester.tap(find.text('替换净化'));
      await tester.pumpAndSettle();
      expect(find.byType(ReplaceRuleManageScreen), findsOneWidget);
      await tester.tap(find.text('新增规则'));
      await tester.pumpAndSettle();
      final ruleFields = find.descendant(
        of: find.byType(Column),
        matching: find.byType(TextField),
      );
      await tester.enterText(ruleFields.at(0), '去水印');
      await tester.enterText(ruleFields.at(1), '广告水印');
      await tester.tap(find.text('保存规则'));
      await tester.pumpAndSettle();
      expect(find.text('去水印'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      // 3. Discover -> dynamic 2-level ExploreKinds & real book list
      await tester.tap(find.text('发现'));
      await tester.pumpAndSettle();
      expect(find.byType(DiscoverScreen), findsOneWidget);
      expect(find.text('排行榜'), findsOneWidget);
      expect(find.text('热榜'), findsOneWidget);
      expect(find.text('我不是戏神'), findsAtLeastNWidgets(1));
      expect(find.text('已完结'), findsOneWidget);

      // 4. Tap book -> BookInfoScreen -> catalog sheet & Add/Read
      await tester.tap(find.text('我不是戏神').last);
      await tester.pumpAndSettle();
      expect(find.byType(BookInfoScreen), findsOneWidget);
      expect(find.text('赤色流星划破夜空。'), findsOneWidget);
      expect(find.text('共 2 章'), findsOneWidget);

      await tester.tap(find.textContaining('目录：'));
      await tester.pumpAndSettle();
      expect(find.text('第 1 章 起点'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('进度：尚未开始阅读'), findsOneWidget);

      await tester.tap(find.text('放入书架'));
      await tester.pumpAndSettle();
      expect(find.text('移出书架'), findsOneWidget);

      await tester.tap(find.text('开始阅读'));
      await tester.pumpAndSettle();
      expect(find.byType(ReaderScreen), findsOneWidget);
      expect(find.textContaining('真实章节正文第一段'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 120));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(BookInfoScreen)),
        listen: false,
      );
      final book = container.read(booksProvider).single;
      await container.read(bookmarkRepositoryProvider).addBookmark(
        Bookmark(
          id: 'details-bookmark',
          bookId: book.id,
          chapterIndex: 1,
          chapterTitle: '第 2 章 红雨',
          excerpt: '详情页书签摘录',
        ),
      );
      await container.read(readingHighlightRepositoryProvider).upsertHighlight(
        ReadingHighlight(
          id: 'details-note',
          bookId: book.id,
          chapterIndex: 1,
          chapterTitle: '第 2 章 红雨',
          startOffset: 0,
          endOffset: 4,
          selectedText: '真实章节',
          note: '详情页测试笔记',
        ),
      );
      await tester.tap(find.textContaining('目录：'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('书签'));
      await tester.pumpAndSettle();
      expect(find.text('详情页书签摘录'), findsOneWidget);
      await tester.tap(find.text('笔记'));
      await tester.pumpAndSettle();
      expect(find.text('详情页测试笔记'), findsOneWidget);
      await tester.tap(find.text('详情页测试笔记'));
      await tester.pumpAndSettle();
      expect(find.byType(ReaderScreen), findsOneWidget);
      expect(find.textContaining('真实章节正文第二段'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('目录：'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('书签'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('详情页书签摘录'));
      await tester.pumpAndSettle();
      expect(find.byType(ReaderScreen), findsOneWidget);
      expect(find.textContaining('真实章节正文第二段'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      // 5. Verify Bookshelf now has the book
      await tester.tap(
        find.descendant(
          of: find.byType(FloatingBottomDock),
          matching: find.text('书架'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('我不是戏神'), findsAtLeastNWidgets(1));

      // 6. A real recorded session can be removed without removing the book.
      await tester.tap(find.text('阅读统计'));
      await tester.pumpAndSettle();
      expect(find.byType(ReadRecordScreen), findsOneWidget);
      // Appears in both 「最近阅读」 and 「阅读排行」.
      expect(find.text('我不是戏神'), findsNWidgets(2));
      final deleteRecord = find.text('我不是戏神').first;
      await tester.ensureVisible(deleteRecord);
      final historyRepo = ProviderScope.containerOf(
        tester.element(find.byType(ReadRecordScreen)),
      ).read(readRecordRepositoryProvider);
      final recorded = (await historyRepo.listBookRecords()).single;
      final visits = await historyRepo.listBookSessions(recorded.bookId);
      expect(visits, isNotEmpty);
      expect(visits.fold(0, (total, visit) => total + visit.durationMs), recorded.readTimeMs);
      await tester.longPress(deleteRecord);
      await tester.pumpAndSettle();
      await tester.tap(find.text('查看阅读记录'));
      await tester.pumpAndSettle();
      expect(find.text('暂无逐次阅读明细。旧版仅保留累计时长和最近阅读时间。'), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.longPress(deleteRecord);
      await tester.pumpAndSettle();
      await tester.tap(find.text('删除'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('删除'));
      await tester.pumpAndSettle();
      expect(await historyRepo.listBookSessions(recorded.bookId), isEmpty);
      expect(find.text('我不是戏神'), findsNothing);
      final collapsedDockBack = find.byKey(const ValueKey('dock-collapsed-pill'));
      if (collapsedDockBack.evaluate().isNotEmpty) {
        await tester.tap(collapsedDockBack);
        await tester.pumpAndSettle();
      }
      await tester.tap(
        find.descendant(
          of: find.byType(FloatingBottomDock),
          matching: find.text('书架'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('我不是戏神'), findsAtLeastNWidgets(1));
    },
  );

  testWidgets(
    'Phase B/C/D routes: SourceEdit/Debug, JS Discover, Reader Search, Manga/Video/Audio, AI & Backup',
    (tester) async {
      tester.view.physicalSize = const Size(420, 880);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const jsExploreSource = BookSource(
        url: 'https://js.mock.book',
        name: 'JS动态发现源',
        group: '精选',
        searchUrl: 'https://js.mock.book/search?q={{key}}',
        exploreUrl:
            '@js:JSON.stringify([{"title":"当前站源提示","url":""},{"title":"未登录提示","url":""},{"title":"分类组","url":""},{"title":"JS玄幻","url":"/js/xuanhuan"}])',
        loginUi: '[{"name":"token","type":"text"}]',
        ruleSearch: BookSearchRule(
          bookList: '.row',
          name: 'a@text',
          bookUrl: 'a@href',
        ),
        ruleExplore: BookSearchRule(
          bookList: '.row',
          name: 'a@text',
          bookUrl: 'a@href',
        ),
        ruleToc: BookTocRule(chapterList: '#t li a', chapterName: 'text', chapterUrl: 'href'),
        ruleContent: BookContentRule(content: '#c@html'),
      );

      final mockHttp = _MockSourceHttpClient(<String, NetworkResponse>{
        'https://js.mock.book/js/xuanhuan': const NetworkResponse(
          statusCode: 200,
          finalUrl: 'https://js.mock.book/js/xuanhuan',
          body: '<div class="row"><a href="/b/1">JS测试书</a></div>',
        ),
        'https://js.mock.book/search?q=我的': const NetworkResponse(
          statusCode: 200,
          finalUrl: 'https://js.mock.book/search',
          body: '<div class="row"><a href="/b/1">JS测试书</a></div>',
        ),
        'https://js.mock.book/search?q=%E6%88%91%E7%9A%84': const NetworkResponse(
          statusCode: 200,
          finalUrl: 'https://js.mock.book/search',
          body: '<div class="row"><a href="/b/1">JS测试书</a></div>',
        ),
        'https://js.mock.book/b/1': const NetworkResponse(
          statusCode: 200,
          finalUrl: 'https://js.mock.book/b/1',
          body: '<ul id="t"><li><a href="/b/1/c1">第一章</a></li></ul>',
        ),
        'https://js.mock.book/b/1/c1': const NetworkResponse(
          statusCode: 200,
          finalUrl: 'https://js.mock.book/b/1/c1',
          body: '<div id="c">正文内容</div>',
        ),
        'https://dav.example.com/legado/': const NetworkResponse(
          statusCode: 207,
          body: '<multistatus/>',
        ),
      });

      const mangaBook = Book(
        id: 'm-1',
        title: '测试漫画',
        author: '画师',
        mediaType: BookMediaType.manga,
        isLocal: true,
      );
      const videoBook = Book(
        id: 'v-1',
        title: '测试视频',
        author: '导演',
        mediaType: BookMediaType.video,
        intro: '纯净视频播放器测试简介。',
        isLocal: true,
      );
      const audioBook = Book(
        id: 'a-1',
        title: '测试听书',
        author: '主播',
        mediaType: BookMediaType.audio,
        isLocal: true,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            httpClientProvider.overrideWithValue(mockHttp),
            bookSourceRepositoryProvider.overrideWithValue(
              InMemoryBookSourceRepository(
                initialSources: const <BookSource>[jsExploreSource],
              ),
            ),
            initialBooksProvider.overrideWithValue(const <Book>[
              mangaBook,
              videoBook,
              audioBook,
            ]),
          ],
          child: const LegadoApp(),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Verify JS Discover resolves dynamic JS kind & opens 变量管理 sheet
      await tester.tap(find.text('发现'));
      await tester.pumpAndSettle();
      expect(find.text('JS玄幻'), findsOneWidget);
      expect(find.text('JS测试书'), findsAtLeastNWidgets(1));

      await tester.tap(find.byTooltip('发现页管理'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('保存并刷新'), findsOneWidget);
      expect(find.text('token'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      // 2. Bookshelf -> VideoPlayerScreen (3 tabs, ZERO danmaku)
      await tester.tap(
        find.descendant(
          of: find.byType(FloatingBottomDock),
          matching: find.text('书架'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('测试视频').last);
      await tester.pumpAndSettle();
      expect(find.byType(VideoPlayerScreen), findsOneWidget);
      expect(find.text('简介'), findsOneWidget);
      expect(find.text('目录'), findsOneWidget);
      expect(find.text('信息'), findsOneWidget);
      expect(find.textContaining('弹幕'), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      // 3. Bookshelf -> MangaReaderScreen & AudioPlayScreen
      await tester.tap(find.text('测试漫画').last);
      await tester.pumpAndSettle();
      expect(find.byType(MangaReaderScreen), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      await tester.tap(find.text('测试听书').last);
      await tester.pumpAndSettle();
      expect(find.byType(AudioPlayScreen), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      // Open online book via Search -> BookInfo -> ReaderScreen (in-book search, auto-turn, TTS)
      await tester.tap(find.byIcon(Icons.search_rounded));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, '我的');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      await tester.tap(find.text('JS测试书').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('开始阅读'));
      await tester.pumpAndSettle();
      expect(find.byType(ReaderScreen), findsOneWidget);
      await tester.tapAt(const Offset(210, 440));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('更多'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('搜索正文'));
      await tester.pumpAndSettle();
      expect(find.text('全书内容搜索'), findsOneWidget);
      Navigator.of(tester.element(find.text('全书内容搜索'))).pop();
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('听书'));
      await tester.pumpAndSettle();
      expect(find.byType(FloatingTtsBar), findsOneWidget);
      await tester.tap(find.text('设置'));
      await tester.pumpAndSettle();
      expect(find.text('自动阅读间隔'), findsOneWidget);
      Navigator.of(tester.element(find.text('自动阅读间隔'))).pop();
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      // 4. My -> SourceManage -> New Source (7-tab editor) & Debug
      await tester.tap(find.text('设置'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('书源管理'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('更多操作'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('新建书源'));
      await tester.pumpAndSettle();
      expect(find.byType(BookSourceEditScreen), findsOneWidget);
      expect(find.text('基本'), findsOneWidget);
      expect(find.text('正文'), findsOneWidget);
      expect(find.text('JSON'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('书源更多操作'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('调试'));
      await tester.pumpAndSettle();
      expect(find.byType(BookSourceDebugScreen), findsOneWidget);
      await tester.tap(find.text('开始调试'));
      await tester.pumpAndSettle();
      expect(find.textContaining('调试流程全部通过'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(MyScreen), findsOneWidget);

      final myScrollable = find
          .descendant(
            of: find.descendant(
              of: find.byType(MyScreen),
              matching: find.byType(ListView),
            ),
            matching: find.byType(Scrollable),
          )
          .first;

      // 5. My -> AI 设置 (Global Agent spec + Agent management link) -> back -> 备份与恢复
      await tester.scrollUntilVisible(
        find.text('AI 设置'),
        200,
        scrollable: myScrollable,
      );
      await tester.tap(find.text('AI 设置'));
      await tester.pumpAndSettle();
      expect(find.byType(AiConfigScreen), findsOneWidget);
      expect(find.text('长按搜索打开'), findsOneWidget);
      expect(find.text('Agent规范'), findsOneWidget);
      expect(find.text('Agent 管理'), findsOneWidget);
      expect(find.text('MCP 工具服务器'), findsNothing);
      expect(find.textContaining('AI Provider 列表'), findsOneWidget);
      expect(find.textContaining('与阅读R原项目一致'), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('备份与恢复'),
        200,
        scrollable: myScrollable,
      );
      await tester.tap(find.text('备份与恢复'));
      await tester.pumpAndSettle();
      expect(find.byType(BackupConfigScreen), findsOneWidget);
      expect(find.text('WebDAV 云端同步'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('导出备份 JSON'),
        400,
        scrollable: find.descendant(
          of: find.byType(BackupConfigScreen),
          matching: find.byType(Scrollable),
        ).first,
      );
      expect(find.text('导出备份 JSON'), findsOneWidget);
      await tester.tap(find.text('导出备份 JSON'));
      for (var i = 0; i < 12; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump(const Duration(milliseconds: 50));
        if (find.textContaining('已导出备份至').evaluate().isNotEmpty) {
          break;
        }
      }
      expect(find.textContaining('已导出备份至'), findsOneWidget);
    },
  );

  testWidgets(
    '4 menu headers stay fixed on scroll & Bookshelf FloatingCard menu omits 更新目录 and 添加网址',
    (tester) async {
      tester.view.physicalSize = const Size(420, 880);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const source = BookSource(
        url: 'https://pin.mock.book',
        name: '固定顶栏测试源',
        group: '精选',
        searchUrl: 'https://pin.mock.book/search?q={{key}}',
        exploreUrl: '热榜::https://pin.mock.book/explore?page={{page}}',
        ruleExplore: BookSearchRule(
          bookList: '.row',
          name: 'a@text',
          author: '.author@text',
          bookUrl: 'a@href',
        ),
      );

      final exploreHtml = StringBuffer('<html><body>');
      for (var i = 1; i <= 15; i++) {
        exploreHtml.write(
          '<div class="row"><a href="/b/$i">发现测试书 $i</a>'
          '<span class="author">作者 $i</span></div>',
        );
      }
      exploreHtml.write('</body></html>');

      final mockHttp = _MockSourceHttpClient(<String, NetworkResponse>{
        'https://pin.mock.book/explore?page=1': NetworkResponse(
          statusCode: 200,
          finalUrl: 'https://pin.mock.book/explore?page=1',
          body: exploreHtml.toString(),
        ),
      });

      final shelfBooks = List<Book>.generate(
        12,
        (i) => Book(
          id: 'shelf-$i',
          title: '书架测试书 ${i + 1}',
          author: '作者 ${i + 1}',
          mediaType: BookMediaType.text,
          isLocal: true,
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            httpClientProvider.overrideWithValue(mockHttp),
            bookSourceRepositoryProvider.overrideWithValue(
              InMemoryBookSourceRepository(
                initialSources: const <BookSource>[source],
              ),
            ),
            initialBooksProvider.overrideWithValue(shelfBooks),
          ],
          child: const LegadoApp(),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Bookshelf: compact FloatingMenu popover (no PopupMenuButton, no BottomSheet, no 更新目录, no 添加网址)
      expect(find.byType(BookshelfScreen), findsOneWidget);
      expect(find.byType(PopupMenuButton<String>), findsNothing);
      await tester.tap(find.byTooltip('书架菜单'));
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.text('添加本地'), findsOneWidget);
      expect(find.text('分组管理'), findsOneWidget);
      expect(find.text('书架布局'), findsOneWidget);
      expect(find.text('更新目录'), findsNothing);
      expect(find.text('添加网址'), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      // Long-press a book -> compact Image #3 action sheet
      await tester.longPress(find.text('书架测试书 1').first);
      await tester.pumpAndSettle();
      expect(find.text('书本详情'), findsOneWidget);
      expect(find.text('编辑书本'), findsOneWidget);
      expect(find.text('移动分组'), findsOneWidget);
      expect(find.text('删除书籍'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      // One-tap layout switch on top capsule toolbar -> list view
      await tester.tap(find.byTooltip('切换列表视图'));
      await tester.pumpAndSettle();

      final shelfMenuDyBefore =
          tester.getTopLeft(find.byTooltip('书架菜单')).dy;
      final firstBookDyBefore =
          tester.getTopLeft(find.text('书架测试书 1').first).dy;
      await tester.drag(
        find.descendant(
          of: find.byType(BookshelfScreen),
          matching: find.byType(CustomScrollView),
        ),
        const Offset(0, -300),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(find.byTooltip('书架菜单')).dy,
        shelfMenuDyBefore,
      );
      expect(
        find.text('书架测试书 1').evaluate().isEmpty ||
            tester.getTopLeft(find.text('书架测试书 1').first).dy <
                firstBookDyBefore,
        isTrue,
      );

      // 2. Discover: fixed header when scrolling book cards
      // Expand the collapsed bottom dock if scrolling the bookshelf tucked it away.
      final collapsedDock = find.byKey(const ValueKey('dock-collapsed-pill'));
      if (collapsedDock.evaluate().isNotEmpty) {
        await tester.tap(collapsedDock);
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('发现'));
      await tester.pumpAndSettle();
      expect(find.byType(DiscoverScreen), findsOneWidget);
      expect(find.text('发现测试书 1'), findsAtLeastNWidgets(1));

      final discoverHeaderDyBefore =
          tester.getTopLeft(find.text('固定顶栏测试源').first).dy;
      final discoverActionDyBefore =
          tester.getTopLeft(find.byTooltip('刷新当前分类')).dy;
      final discoverFirstItemDyBefore =
          tester.getTopLeft(find.text('发现测试书 1').first).dy;
      await tester.drag(
        find.descendant(
          of: find.byType(DiscoverScreen),
          matching: find.byType(CustomScrollView),
        ),
        const Offset(0, -300),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(find.text('固定顶栏测试源').first).dy,
        lessThanOrEqualTo(discoverHeaderDyBefore),
      );
      expect(
        tester.getTopLeft(find.byTooltip('刷新当前分类')).dy,
        lessThanOrEqualTo(discoverActionDyBefore),
      );
      expect(
        find.text('发现测试书 1').evaluate().isEmpty ||
            tester.getTopLeft(find.text('发现测试书 1').first).dy <
                discoverFirstItemDyBefore,
        isTrue,
      );

      // 3. ReadRecord: fixed header when scrolling & compact FloatingMenu popover
      final collapsedDock2 = find.byKey(const ValueKey('dock-collapsed-pill'));
      if (collapsedDock2.evaluate().isNotEmpty) {
        await tester.tap(collapsedDock2);
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('阅读统计'));
      await tester.pumpAndSettle();
      expect(find.byType(ReadRecordScreen), findsOneWidget);
      expect(find.byType(PopupMenuButton<String>), findsNothing);

      final now = DateTime.now();
      final dateLabel =
          '${now.year}年${now.month.toString().padLeft(2, '0')}月${now.day.toString().padLeft(2, '0')}日';
      final recordHeaderDyBefore = tester.getTopLeft(find.text(dateLabel)).dy;
      final statCardDyBefore = tester.getTopLeft(find.text('今日阅读')).dy;
      await tester.drag(
        find.descendant(
          of: find.byType(ReadRecordScreen),
          matching: find.byType(CustomScrollView),
        ),
        const Offset(0, -250),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(find.text(dateLabel)).dy,
        recordHeaderDyBefore,
      );
      final statCard = find.text('今日阅读');
      expect(
        statCard.evaluate().isEmpty ||
            tester.getTopLeft(statCard).dy < statCardDyBefore,
        isTrue,
      );

      await tester.tap(find.byTooltip('阅读记录菜单'));
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.text('设置每日目标'), findsOneWidget);
      expect(find.text('清空阅读记录'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      // 4. Settings: fixed title and no search field when scrolling
      final collapsedDock3 = find.byKey(const ValueKey('dock-collapsed-pill'));
      if (collapsedDock3.evaluate().isNotEmpty) {
        await tester.tap(collapsedDock3);
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('设置'));
      await tester.pumpAndSettle();
      expect(find.byType(MyScreen), findsOneWidget);

      final myTitleFinder = find.descendant(
        of: find.byType(MyScreen),
        matching: find.text('设置'),
      );
      final myHeaderDyBefore = tester.getTopLeft(myTitleFinder).dy;
      final mySearchFieldFinder = find.descendant(
        of: find.byType(MyScreen),
        matching: find.byType(TextField),
      );
      expect(mySearchFieldFinder, findsNothing);
      final sourceEntryDyBefore = tester.getTopLeft(find.text('书源管理')).dy;
      await tester.drag(
        find.descendant(
          of: find.byType(MyScreen),
          matching: find.byType(ListView),
        ),
        const Offset(0, -300),
      );
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(myTitleFinder).dy, myHeaderDyBefore);
      expect(mySearchFieldFinder, findsNothing);
      expect(
        find.text('书源管理').evaluate().isEmpty ||
            tester.getTopLeft(find.text('书源管理')).dy < sourceEntryDyBefore,
        isTrue,
      );
    },
  );

  testWidgets(
    'QYSG source import + Discover rendering & Cloudflare 403 WebView verification reload flow',
    (tester) async {
      tester.view.physicalSize = const Size(420, 880);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const qysgHtml = '''
<!DOCTYPE html>
<html lang="en">
<head><meta charset="UTF-8"><title>轻悦实测书屋</title></head>
<script>
  var baseurl = "https://qysg.mock.test";
  async function search(k, p) { return "[]"; }
  async function getfinds() { return "[]"; }
  async function find(u, p) { return "[]"; }
</script>
</html>
''';

      const cfLegadoSource = BookSource(
        url: 'https://cf-discover.mock',
        name: 'CF测试站源',
        group: '测试',
        exploreUrl: '热榜::https://cf-discover.mock/hot?page={{page}}',
        ruleExplore: BookSearchRule(
          bookList: '.row',
          name: 'a@text',
          author: '.author@text',
          bookUrl: 'a@href',
        ),
      );

      var cfVerified = false;
      var browserOpenCount = 0;
      final fakeWebViewBridge = _TestWebViewBridge(
        onOpenBrowser: (url, title) {
          browserOpenCount++;
          // First prompt: user dismisses before completing -> shows manual button.
          // Second prompt (tap '打开 WebView 验证'): user completes verification!
          if (browserOpenCount >= 2) {
            cfVerified = true;
            return InteractiveBrowserResult(
              html: '<div class="row"><a href="/b/9">过盾测试书</a></div>',
              finalUrl: url,
              completed: true,
            );
          }
          return InteractiveBrowserResult(finalUrl: url, completed: false);
        },
      );

      final cfDynamicHttp = _CallbackHttpClient((req) async {
        if (req.url.contains('cf-discover.mock/hot')) {
          if (!cfVerified) {
            return NetworkResponse(
              statusCode: 403,
              finalUrl: req.url,
              headers: const <String, String>{
                'server': 'cloudflare',
                'cf-mitigated': 'challenge',
              },
              body: '<html><title>Just a moment...</title></html>',
            );
          }
          return NetworkResponse(
            statusCode: 200,
            finalUrl: req.url,
            body:
                '<div class="row"><a href="/b/9">过盾成功书</a><span class="author">作者九</span></div>',
          );
        }
        return NetworkResponse(statusCode: 404, finalUrl: req.url, body: '');
      });

      final fakeQysg = _MockQysgExecutor();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            httpClientProvider.overrideWithValue(cfDynamicHttp),
            webViewBridgeProvider.overrideWithValue(fakeWebViewBridge),
            qysgExecutorProvider.overrideWithValue(fakeQysg),
          ],
          child: const LegadoApp(),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Import QYSG HTML source through SourceManageScreen
      await tester.tap(find.text('设置'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('书源管理'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('导入书源'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, qysgHtml);
      await tester.tap(find.text('获取并导入'));
      await tester.pumpAndSettle();
      expect(find.text('轻悦实测书屋'), findsOneWidget);
      expect(find.text('轻悦时光'), findsAtLeastNWidgets(1));

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      // 2. Discover renders QYSG categories & books via QysgSourceExecutorPort
      await tester.tap(find.text('发现'));
      await tester.pumpAndSettle();
      expect(find.text('轻悦榜单'), findsOneWidget);
      expect(find.text('轻悦测试小说'), findsAtLeastNWidgets(1));

      // 3. Import Cloudflare-protected source directly via provider (inserted at index 0 in InMemory repo)
      final container = ProviderScope.containerOf(
        tester.element(find.byType(DiscoverScreen)),
      );
      await container
          .read(bookSourceRepositoryProvider)
          .upsertSource(cfLegadoSource);
      await container.read(sourcesProvider.notifier).refresh();
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.keyboard_arrow_down_rounded).first);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(AppChoiceRow, 'CF测试站源'));
      await tester.pumpAndSettle();

      expect(find.text('CF测试站源'), findsOneWidget);

      // First load triggers Cloudflare challenge -> auto-opens WebView (dismissed) -> shows manual verify button
      expect(browserOpenCount, 1);
      expect(find.text('打开 WebView 验证'), findsOneWidget);

      // Tap manual verify button -> user completes verification -> Discover auto-reloads & shows parsed book!
      await tester.tap(find.text('打开 WebView 验证'));
      await tester.pumpAndSettle();
      expect(browserOpenCount, 2);
      expect(find.text('过盾成功书'), findsAtLeastNWidgets(1));
    },
  );

  testWidgets(
    'Multi-function tabs/loginUi actions, non-CF 403 non-trigger, CF recovery across BookInfo & Reader, and QYSG detail/TOC/reader',
    (WidgetTester tester) async {
      final browserOpenedUrls = <String>[];
      var cfBookCleared = false;
      var cfChapterCleared = false;
      final cookieStore = InMemoryCookieStore();

      final multiSource = BookSource.parseListFromJson('''
        {
          "bookSourceUrl": "https://multi.mock.test",
          "bookSourceName": "多功能分组测试源",
          "enabled": true,
          "enabledExplore": true,
          "loginUrl": "@js:function openWeb() { java.startBrowser('https://multi.mock.test/web-login', '网页登录'); java.toast('已打开登录页'); } function pingBtn() { source.setVariable('{\\"vip\\":\\"1\\"}'); java.toast('按钮执行完成'); }",
          "loginUi": "[{\\"name\\":\\"通行证\\",\\"type\\":\\"text\\"},{\\"name\\":\\"模式\\",\\"type\\":\\"toggle\\",\\"chars\\":[\\"高速\\",\\"兼容\\"]},{\\"name\\":\\"执行按钮\\",\\"type\\":\\"button\\",\\"action\\":\\"pingBtn()\\"},{\\"name\\":\\"呼出网页\\",\\"type\\":\\"button\\",\\"action\\":\\"openWeb()\\"}]",
          "exploreUrl": "[{\\"title\\":\\"签到按钮\\",\\"type\\":\\"button\\",\\"action\\":\\"https://multi.mock.test/checkin\\"},{\\"title\\":\\"分组一：玄幻\\",\\"url\\":\\"\\"},{\\"title\\":\\"超长分类标题验证不会导致文字溢出\\n副标\\",\\"url\\":\\"/ok-403\\"},{\\"title\\":\\"分类2\\",\\"url\\":\\"/ok\\"},{\\"title\\":\\"分类3\\",\\"url\\":\\"/ok\\"},{\\"title\\":\\"分类4\\",\\"url\\":\\"/ok\\"},{\\"title\\":\\"分类5\\",\\"url\\":\\"/ok\\"},{\\"title\\":\\"分类6\\",\\"url\\":\\"/ok\\"},{\\"title\\":\\"分类7\\",\\"url\\":\\"/ok\\"},{\\"title\\":\\"分类8\\",\\"url\\":\\"/ok\\"},{\\"title\\":\\"分类9\\",\\"url\\":\\"/ok\\"}]",
          "ruleExplore": {
            "bookList": ".book",
            "name": "a@text",
            "author": ".author@text",
            "bookUrl": "a@href"
          },
          "ruleBookInfo": {
            "name": "h1@text",
            "author": ".author@text",
            "intro": ".intro@text",
            "tocUrl": "a.toc@href"
          },
          "ruleToc": {
            "chapterList": ".ch a",
            "chapterName": "text",
            "chapterUrl": "href"
          },
          "ruleContent": {
            "content": "#body@text"
          }
        }
      ''').single;

      final httpClient = _CallbackHttpClient((req) async {
        switch (req.url) {
          case 'https://multi.mock.test/ok-403':
            return const NetworkResponse(
              statusCode: 403,
              finalUrl: 'https://multi.mock.test/ok-403',
              headers: <String, String>{'server': 'nginx'},
              body: '<html><title>403 Forbidden</title><body>Access Denied</body></html>',
            );
          case 'https://multi.mock.test/ok':
            return const NetworkResponse(
              statusCode: 200,
              finalUrl: 'https://multi.mock.test/ok',
              body:
                  '<div class="book"><a href="/book/1">测试过盾小说</a><span class="author">测试作者</span></div>',
            );
          case 'https://multi.mock.test/book/1':
            return const NetworkResponse(
              statusCode: 200,
              finalUrl: 'https://multi.mock.test/book/1',
              body:
                  '<h1>测试过盾小说</h1><span class="author">测试作者</span><p class="intro">全链路详细介绍</p><a class="toc" href="/toc/1">目录</a>',
            );
          case 'https://multi.mock.test/toc/1':
            if (!cfBookCleared) {
              return const NetworkResponse(
                statusCode: 403,
                finalUrl: 'https://multi.mock.test/toc/1',
                headers: <String, String>{'cf-mitigated': 'challenge'},
                body: '<html><title>Just a moment...</title></html>',
              );
            }
            return const NetworkResponse(
              statusCode: 200,
              finalUrl: 'https://multi.mock.test/toc/1',
              body: '<div class="ch"><a href="/ch/1">第1章 初遇</a></div>',
            );
          case 'https://multi.mock.test/ch/1':
            if (!cfChapterCleared) {
              return const NetworkResponse(
                statusCode: 403,
                finalUrl: 'https://multi.mock.test/ch/1',
                headers: <String, String>{'cf-mitigated': 'challenge'},
                body: '<html><title>Just a moment...</title></html>',
              );
            }
            return const NetworkResponse(
              statusCode: 200,
              finalUrl: 'https://multi.mock.test/ch/1',
              body: '<div id="body">这里是完整加载出的小说正文内容。</div>',
            );
          default:
            return NetworkResponse(statusCode: 404, finalUrl: req.url, body: '');
        }
      });

      final webBridge = _TestWebViewBridge(
        onOpenBrowser: (url, title) {
          browserOpenedUrls.add(url);
          if (url.contains('/toc/1')) {
            cfBookCleared = true;
          }
          if (url.contains('/ch/1')) {
            cfChapterCleared = true;
          }
          return InteractiveBrowserResult(
            html: '<html>OK</html>',
            finalUrl: url,
            completed: true,
          );
        },
      );

      final qysgExecutor = _E2eMockQysgExecutor();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            cookieStoreProvider.overrideWithValue(cookieStore),
            httpClientProvider.overrideWithValue(httpClient),
            webViewBridgeProvider.overrideWithValue(webBridge),
            qysgExecutorProvider.overrideWithValue(qysgExecutor),
          ],
          child: const LegadoApp(),
        ),
      );
      await tester.pumpAndSettle();

      final appCtx = tester.element(find.byType(LegadoApp));
      final container = ProviderScope.containerOf(appCtx);
      await container.read(bookSourceRepositoryProvider).upsertSource(multiSource);
      await container.read(sourcesProvider.notifier).refresh();
      await tester.pumpAndSettle();

      // Switch to Discover tab
      await tester.tap(find.text('发现'));
      await tester.pumpAndSettle();

      // Non-CF 403 on first tab must NOT trigger WebView verification!
      expect(browserOpenedUrls, isEmpty);
      expect(find.text('打开 WebView 验证'), findsNothing);
      expect(find.text('签到按钮'), findsOneWidget);
      expect(find.text('全部 (9)'), findsOneWidget);

      // Tap interactive explore action button -> opens webview
      await tester.tap(find.text('签到按钮'));
      await tester.pumpAndSettle();
      expect(browserOpenedUrls, contains('https://multi.mock.test/checkin'));

      // Open 发现页管理 -> tap login button calling JS & opening webview
      await tester.tap(find.byTooltip('发现页管理'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('执行按钮'));
      await tester.pumpAndSettle();
      expect(find.textContaining('按钮执行完成'), findsOneWidget);
      await tester.tap(find.text('呼出网页'));
      await tester.pumpAndSettle();
      expect(
        browserOpenedUrls,
        contains('https://multi.mock.test/web-login'),
      );
      await tester.tap(find.byTooltip('保存并刷新'));
      await tester.pumpAndSettle();

      // Switch to 分类2 -> gets book -> tap book -> BookInfo handles CF on TOC and recovers!
      await tester.tap(find.text('分类2'));
      await tester.pumpAndSettle();
      expect(find.text('测试过盾小说'), findsAtLeastNWidgets(1));

      await tester.tap(find.text('测试过盾小说').first);
      await tester.pumpAndSettle();
      expect(
        browserOpenedUrls.any((u) => u.contains('/toc/1')),
        isTrue,
      );
      expect(find.text('全链路详细介绍'), findsOneWidget);
      expect(find.text('共 1 章'), findsOneWidget);

      // Tap 开始阅读 -> opens ReaderScreen -> auto-verifies CF on chapter & loads body!
      await tester.tap(find.text('开始阅读'));
      await tester.pumpAndSettle();
      expect(
        browserOpenedUrls.any((u) => u.contains('/ch/1')),
        isTrue,
      );
      expect(find.textContaining('第1章 初遇'), findsAtLeastNWidgets(1));
      expect(
        find.textContaining('这里是完整加载出的小说正文内容'),
        findsAtLeastNWidgets(1),
      );

      // Navigate back to Discover and verify QYSG full detail/TOC/reader flow
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      const qysgSource = BookSource(
        url: 'https://qysg.mock.test',
        name: '轻悦完整测试源',
        format: BookSourceFormat.qysg,
        qysgHtml: '<html></html>',
        enabled: true,
        enabledExplore: true,
        searchUrl: 'qysg://search',
        exploreUrl: 'qysg://explore',
      );
      await container.read(bookSourceRepositoryProvider).upsertSource(qysgSource);
      await container.read(sourcesProvider.notifier).refresh();
      await tester.pumpAndSettle();

      if (find.text('多功能分组测试源').evaluate().isNotEmpty) {
        await tester.tap(find.text('多功能分组测试源').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('轻悦完整测试源'));
        await tester.pumpAndSettle();
      }
      expect(find.text('轻悦完整测试源'), findsAtLeastNWidgets(1));

      expect(find.text('轻悦榜单'), findsOneWidget);
      expect(find.text('轻悦完整书'), findsAtLeastNWidgets(1));
      await tester.tap(find.text('轻悦完整书').first);
      await tester.pumpAndSettle();

      expect(find.text('轻悦简介'), findsOneWidget);
      expect(find.text('共 1 章'), findsOneWidget);
      await tester.tap(find.text('开始阅读'));
      await tester.pumpAndSettle();
      expect(find.textContaining('第1章 轻悦启程'), findsAtLeastNWidgets(1));
      expect(find.textContaining('轻悦正文实测内容'), findsAtLeastNWidgets(1));
    },
  );

  testWidgets(
    'QYSG type:1 section headers, select control pill, and dynamic loginUi divider render properly',
    (WidgetTester tester) async {
      final recordedActions = <String>[];
      final qysgSource = BookSource.parseSources(
        jsonEncode(<Map<String, Object?>>[
          <String, Object?>{
            'bookSourceName': '真实语法轻悦源',
            'bookSourceUrl': 'https://qysg-syntax.test/',
            'html': '<html><script>function getfinds(){return "[]";} function find(u,p){return "[]";} function search(k,p){return "[]";} function getloginurl(){return "[]";}</script></html>',
          },
        ]),
      ).single.copyWith(enabled: true, enabledExplore: true);

      final executor = _CallbackQysgExecutor(
        onGetFinds: (_) async => const <ExploreKind>[
          ExploreKind(
            title: '线路',
            url: '主线',
            type: 2,
            kindType: 'select',
            chars: <String>['主线', '备用'],
            defaultValue: '主线',
            action: 'switchLine()',
          ),
          ExploreKind(title: '玄幻', url: '', type: 1),
          ExploreKind(title: '玄幻奇幻', url: '/xuanhuan'),
          ExploreKind(title: '都市', url: '', type: 1),
          ExploreKind(title: '都市言情', url: '/dushi'),
          ExploreKind(title: '仙侠', url: '', type: 1),
          ExploreKind(title: '仙侠修真', url: '/xianxia'),
          ExploreKind(title: '科幻', url: '', type: 1),
          ExploreKind(title: '科幻未来', url: '/kehuan'),
          ExploreKind(title: '历史', url: '', type: 1),
          ExploreKind(title: '历史军事', url: '/lishi'),
          ExploreKind(title: '游戏', url: '', type: 1),
          ExploreKind(title: '游戏竞技', url: '/youxi'),
          ExploreKind(title: '悬疑', url: '', type: 1),
          ExploreKind(title: '悬疑灵异', url: '/xuanyi'),
        ],
        onFind: (_, url, {int page = 1}) async => <SearchResultItem>[
          SearchResultItem(
            title: '分类书籍($url)',
            author: '作者',
            bookUrl: '/detail?id=1',
            sourceUrl: qysgSource.url,
          ),
        ],
        onGetLoginUrl: (_) async => jsonEncode(<Map<String, Object?>>[
          <String, Object?>{
            'name': '===下方为备用设置方案===',
            'type': 'button',
            'action': '',
          },
          <String, Object?>{
            'name': '一键切换',
            'type': 'button',
            'action': 'switchLine()',
          },
        ]),
        onRunAction: (_, js, {Map<String, String> cacheUpdates = const <String, String>{}, Map<String, String>? loginInfo}) async {
          recordedActions.add('$js:${cacheUpdates.values.join(',')}');
          return const QysgActionResult(
            refreshExplore: true,
            toasts: <String>['已切换'],
          );
        },
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            qysgExecutorProvider.overrideWithValue(executor),
          ],
          child: const LegadoApp(),
        ),
      );
      await tester.pumpAndSettle();

      final appCtx = tester.element(find.byType(LegadoApp));
      final container = ProviderScope.containerOf(appCtx);
      await container.read(bookSourceRepositoryProvider).upsertSource(qysgSource);
      await container.read(sourcesProvider.notifier).refresh();
      await tester.pumpAndSettle();

      await tester.tap(find.text('发现'));
      await tester.pumpAndSettle();

      // Primary groups rendered for type:1 empty-URL headers, not treated as WebView buttons
      expect(find.text('全部 (7)'), findsOneWidget);
      expect(find.text('玄幻'), findsAtLeastNWidgets(1));
      expect(find.text('都市'), findsAtLeastNWidgets(1));
      expect(find.text('线路: 主线'), findsOneWidget);

      // Tap select control pill -> choose 备用 -> invokes runAction
      await tester.tap(find.text('线路: 主线'));
      await tester.pumpAndSettle();
      expect(find.text('选择 线路'), findsOneWidget);
      await tester.tap(find.text('备用'));
      await tester.pumpAndSettle();
      expect(recordedActions, isNotEmpty);

      // Open 发现页管理 -> dynamic QYSG loginUi divider renders & action executes
      await tester.tap(find.byTooltip('发现页管理'));
      await tester.pumpAndSettle();
      expect(find.text('===下方为备用设置方案==='), findsOneWidget);
      await tester.tap(find.text('一键切换'));
      await tester.pumpAndSettle();
      expect(find.textContaining('已切换'), findsAtLeastNWidgets(1));
    },
  );

  test('InteractiveWebViewScreen.sanitizeWebViewRequestHeaders strips response/forbidden headers', () {
    final cleaned = InteractiveWebViewScreen.sanitizeWebViewRequestHeaders(
      <String, String>{
        'Referer': 'https://www.banzhu11111111.net/',
        'Accept-Language': 'zh-CN,zh;q=0.9',
        'X-Requested-With': 'com.android.browser',
        'cf-mitigated': 'challenge',
        'cf-ray': '12345abc',
        'server': 'cloudflare',
        'content-type': 'text/html; charset=UTF-8',
        'set-cookie': 'cf_clearance=abc',
        'cookie': 'a=1',
        'User-Agent': 'CustomUA/1.0',
        'X-Cache': 'HIT',
        'X-Bad-Header': 'bad\r\nvalue',
        '': 'empty-key',
      },
    );
    expect(cleaned, <String, String>{
      'Referer': 'https://www.banzhu11111111.net/',
      'Accept-Language': 'zh-CN,zh;q=0.9',
      'X-Requested-With': 'com.android.browser',
    });
  });
}

class _E2eMockQysgExecutor implements QysgSourceExecutorPort {
  @override
  Future<List<ExploreKind>> getFinds(BookSource source) async =>
      const <ExploreKind>[
        ExploreKind(title: '轻悦榜单', url: 'https://qysg.mock.test/top'),
      ];

  @override
  Future<List<SearchResultItem>> find(
    BookSource source,
    String url, {
    int page = 1,
  }) async =>
      <SearchResultItem>[
        SearchResultItem(
          title: '轻悦完整书',
          author: '轻悦作者',
          bookUrl: 'https://qysg.mock.test/book/1',
          sourceUrl: source.url,
        ),
      ];

  @override
  Future<List<SearchResultItem>> search(
    BookSource source,
    String keyword, {
    int page = 1,
  }) =>
      find(source, '', page: page);

  @override
  Future<Book> getBookInfo(BookSource source, String bookUrl) async => Book(
        id: 'qysg-e2e-1',
        title: '轻悦完整书',
        author: '轻悦作者',
        mediaType: BookMediaType.text,
        intro: '轻悦简介',
        bookUrl: bookUrl,
        tocUrl: bookUrl,
        sourceUrl: source.url,
      );

  @override
  Future<List<BookChapter>> getChapterList(BookSource source, Book book) async =>
      <BookChapter>[
        BookChapter(
          id: 'q-c1',
          bookId: book.id,
          index: 0,
          title: '第1章 轻悦启程',
          url: 'https://qysg.mock.test/ch/1',
        ),
      ];

  @override
  Future<String> getContent(
    BookSource source,
    Book book,
    BookChapter chapter,
  ) async =>
      '轻悦正文实测内容';

  @override
  Future<String?> getLoginUrl(BookSource source) async =>
      'https://qysg.mock.test/login';

  @override
  Future<dynamic> evalJs(BookSource source, String js) async => 'ok';

  @override
  Future<QysgActionResult> runAction(
    BookSource source,
    String js, {
    Map<String, String> cacheUpdates = const <String, String>{},
    Map<String, String>? loginInfo,
  }) async =>
      const QysgActionResult();

  @override
  Future<void> dispose() async {}
}

class _CallbackHttpClient implements HttpClientPort {
  _CallbackHttpClient(this._handler);

  final Future<NetworkResponse> Function(NetworkRequest request) _handler;

  @override
  Future<NetworkResponse> send(NetworkRequest request) => _handler(request);
}

class _TestWebViewBridge implements WebViewBridgePort {
  _TestWebViewBridge({required this.onOpenBrowser});

  final InteractiveBrowserResult Function(String url, String title)
      onOpenBrowser;

  @override
  Future<String> getDefaultUserAgent() async => 'TestWebViewUA/1.0';

  @override
  Future<WebViewFetchResult> fetchWithHeadlessWebView({
    required String url,
    String? html,
    String? js,
    String? body,
    Map<String, String> headers = const <String, String>{},
    String? overrideUrlRegex,
    String? sourceRegex,
    String? ajaxRegex,
    Duration timeout = const Duration(seconds: 20),
  }) async {
    return WebViewFetchResult(html: '', finalUrl: url);
  }

  @override
  Future<InteractiveBrowserResult> openInteractiveBrowser({
    required String url,
    String title = '浏览器验证',
    Map<String, String> headers = const <String, String>{},
    Future<bool> Function(String url)? shouldOverrideUrlLoading,
    String? initialHtml,
    Map<String, FutureOr<dynamic> Function(List<dynamic>)>? customJsHandlers,
    bool showVerifyAction = true,
  }) async {
    return onOpenBrowser(url, title);
  }
}

class _MockQysgExecutor implements QysgSourceExecutorPort {
  @override
  Future<List<ExploreKind>> getFinds(BookSource source) async =>
      const <ExploreKind>[
        ExploreKind(title: '轻悦榜单', url: 'https://qysg.mock.test/top'),
      ];

  @override
  Future<List<SearchResultItem>> find(
    BookSource source,
    String url, {
    int page = 1,
  }) async =>
      <SearchResultItem>[
        SearchResultItem(
          title: '轻悦测试小说',
          author: '轻悦作家',
          bookUrl: 'https://qysg.mock.test/book/1',
          sourceUrl: source.url,
        ),
      ];

  @override
  Future<List<SearchResultItem>> search(
    BookSource source,
    String keyword, {
    int page = 1,
  }) =>
      find(source, '', page: page);

  @override
  Future<Book> getBookInfo(BookSource source, String bookUrl) async => Book(
        id: 'qysg-mock-1',
        title: '轻悦测试小说',
        author: '轻悦作家',
        mediaType: BookMediaType.text,
        bookUrl: bookUrl,
        sourceUrl: source.url,
      );

  @override
  Future<List<BookChapter>> getChapterList(BookSource source, Book book) async =>
      const <BookChapter>[];

  @override
  Future<String> getContent(
    BookSource source,
    Book book,
    BookChapter chapter,
  ) async =>
      '';

  @override
  Future<String?> getLoginUrl(BookSource source) async => null;

  @override
  Future<dynamic> evalJs(BookSource source, String js) async => null;

  @override
  Future<QysgActionResult> runAction(
    BookSource source,
    String js, {
    Map<String, String> cacheUpdates = const <String, String>{},
    Map<String, String>? loginInfo,
  }) async =>
      const QysgActionResult();

  @override
  Future<void> dispose() async {}
}

class _CallbackQysgExecutor implements QysgSourceExecutorPort {
  _CallbackQysgExecutor({
    required this.onGetFinds,
    required this.onFind,
    required this.onGetLoginUrl,
    required this.onRunAction,
  });

  final Future<List<ExploreKind>> Function(BookSource source) onGetFinds;
  final Future<List<SearchResultItem>> Function(
    BookSource source,
    String url, {
    int page,
  }) onFind;
  final Future<String?> Function(BookSource source) onGetLoginUrl;
  final Future<QysgActionResult> Function(
    BookSource source,
    String js, {
    Map<String, String> cacheUpdates,
    Map<String, String>? loginInfo,
  }) onRunAction;

  @override
  Future<List<ExploreKind>> getFinds(BookSource source) => onGetFinds(source);

  @override
  Future<List<SearchResultItem>> find(
    BookSource source,
    String url, {
    int page = 1,
  }) =>
      onFind(source, url, page: page);

  @override
  Future<List<SearchResultItem>> search(
    BookSource source,
    String keyword, {
    int page = 1,
  }) async =>
      const <SearchResultItem>[];

  @override
  Future<Book> getBookInfo(BookSource source, String bookUrl) async => Book(
        id: 'cb-book',
        title: '回调测试书',
        author: '作者',
        mediaType: BookMediaType.text,
        bookUrl: bookUrl,
        sourceUrl: source.url,
      );

  @override
  Future<List<BookChapter>> getChapterList(BookSource source, Book book) async =>
      const <BookChapter>[];

  @override
  Future<String> getContent(
    BookSource source,
    Book book,
    BookChapter chapter,
  ) async =>
      '';

  @override
  Future<String?> getLoginUrl(BookSource source) => onGetLoginUrl(source);

  @override
  Future<dynamic> evalJs(BookSource source, String js) async => null;

  @override
  Future<QysgActionResult> runAction(
    BookSource source,
    String js, {
    Map<String, String> cacheUpdates = const <String, String>{},
    Map<String, String>? loginInfo,
  }) =>
      onRunAction(
        source,
        js,
        cacheUpdates: cacheUpdates,
        loginInfo: loginInfo,
      );

  @override
  Future<void> dispose() async {}
}
