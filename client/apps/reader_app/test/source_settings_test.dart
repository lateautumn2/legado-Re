import 'dart:async';

import 'package:core_domain/core_domain.dart';
import 'package:core_network/core_network.dart';
import 'package:core_storage/core_storage.dart';
import 'package:design_system/design_system.dart';
import 'package:feature_settings/feature_settings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reader_app/app/legado_app.dart';
import 'package:reader_app/app/online_book_service.dart';
import 'package:reader_app/app/providers.dart';
import 'package:rule_engine/rule_engine.dart';

class _Network implements HttpClientPort {
  final opened = <(Uri, Completer<NetworkResponse>)>[];

  @override
  Future<NetworkResponse> send(NetworkRequest request) {
    final completer = Completer<NetworkResponse>();
    opened.add((Uri.parse(request.url), completer));
    return completer.future;
  }

  void finish(int index) {
    final (uri, completer) = opened[index];
    final body = switch (uri.path) {
      '/search' => '<a class="item" href="/book">Novel</a>',
      '/toc' => '<div id="toc"><a href="/1">Chapter 1</a></div>',
      _ => '<p id="content">body-${uri.path}</p>',
    };
    completer.complete(
      NetworkResponse(statusCode: 200, body: body, finalUrl: uri.toString()),
    );
  }
}

BookSource source(String host) => BookSource(
  url: 'https://$host',
  name: host,
  searchUrl: '/search?q={{key}}',
  ruleSearch: const BookSearchRule(
    bookList: '.item',
    name: 'text',
    bookUrl: 'href',
  ),
  ruleToc: const BookTocRule(
    chapterList: '#toc a',
    chapterName: 'text',
    chapterUrl: 'href',
  ),
  ruleContent: const BookContentRule(content: '#content@text'),
);

Book book(String host) => Book(
  id: host,
  title: 'Novel',
  author: 'Author',
  mediaType: BookMediaType.text,
  isLocal: false,
  originUrl: 'https://$host',
  sourceUrl: 'https://$host',
  tocUrl: 'https://$host/toc',
);

class _CountingChapterRepository extends InMemoryChapterRepository {
  _CountingChapterRepository({super.initialChapters});

  int fullReads = 0;
  int? lookaheadLimit;

  @override
  Future<List<BookChapter>> listChapters(String bookId) {
    fullReads++;
    return super.listChapters(bookId);
  }

  @override
  Future<List<BookChapter>> listReadableAfter(BookChapter current, int limit) {
    lookaheadLimit = limit;
    return super.listReadableAfter(current, limit);
  }
}

OnlineBookService service(
  _Network http,
  List<BookSource> sources,
  BookRepository books,
  ChapterRepository chapters,
  SourceSettings settings,
) => OnlineBookService(
  bookRepo: books,
  chapterRepo: chapters,
  sourceRepo: InMemoryBookSourceRepository(initialSources: sources),
  replaceRuleRepo: InMemoryReplaceRuleRepository(),
  router: SourceExecutorRouter(
    localExecutor: LocalRuleExecutor(httpClient: http),
  ),
  sourceSettings: settings,
);

void main() {
  testWidgets(
    'automatic online TOC refresh runs on foreground startup and respects interval',
    (tester) async {
      final http = _Network();
      final data = book('one.example');
      final container = ProviderContainer(
        overrides: [
          initialSettingsProvider.overrideWithValue(
            const AppSettings(sourceSettings: SourceSettings(autoUpdate: true)),
          ),
          bookRepositoryProvider.overrideWithValue(
            InMemoryBookRepository(initialBooks: [data]),
          ),
          bookSourceRepositoryProvider.overrideWithValue(
            InMemoryBookSourceRepository(
              initialSources: [source('one.example')],
            ),
          ),
          httpClientProvider.overrideWithValue(http),
        ],
      );
      addTearDown(container.dispose);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const LegadoApp(),
        ),
      );
      await tester.pump();
      expect(http.opened.map((entry) => entry.$1.path), ['/toc']);
      expect(
        (await container.read(settingsRepositoryProvider).load())
            .sourceSettings
            .lastAutoUpdateAtEpochMs,
        greaterThan(0),
      );
      http.finish(0);
      await tester.pumpAndSettle();
      expect(
        container.read(booksProvider).single.latestChapterTitle,
        'Chapter 1',
      );
      expect(
        container
            .read(appSettingsProvider)
            .sourceSettings
            .lastAutoUpdateAtEpochMs,
        greaterThan(0),
      );
      await tester.pump(const Duration(minutes: 1));
      expect(http.opened, hasLength(1));
      container
          .read(appSettingsProvider.notifier)
          .updateSettings(
            const AppSettings(
              sourceSettings: SourceSettings(autoUpdate: false),
            ),
          );
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('书源设置入口打开新页面，关闭远程解析会停用代理', (tester) async {
    tester.view.physicalSize = const Size(420, 960);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final container = ProviderContainer(
      overrides: [
        initialSettingsProvider.overrideWithValue(
          const AppSettings(remoteParserEndpoint: 'https://proxy.example'),
        ),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const LegadoApp()),
    );
    await tester.pumpAndSettle();
    expect(
      container.read(sourceExecutorRouterProvider).isRemoteAvailable,
      isTrue,
    );
    await tester.tap(find.text('设置'));
    await tester.pumpAndSettle();
    final entry = find.text('书源设置');
    await tester.scrollUntilVisible(
      entry,
      250,
      scrollable: find
          .descendant(
            of: find.byType(MyScreen),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    await tester.tap(entry);
    await tester.pumpAndSettle();

    expect(find.byType(SourceSettingsScreen), findsOneWidget);
    expect(find.text('缓存章数'), findsOneWidget);
    expect(find.text('换源线程'), findsOneWidget);
    expect(find.text('章节失败时自动尝试换源'), findsNothing);
    final remote = find.ancestor(
      of: find.text('远程解析'),
      matching: find.byType(MinimalSettingRow),
    );
    await tester.tap(
      find.descendant(of: remote, matching: find.byType(Switch)),
    );
    await tester.pumpAndSettle();
    expect(
      container.read(sourceExecutorRouterProvider).isRemoteAvailable,
      isFalse,
    );
    expect(
      container.read(appSettingsProvider).remoteParserEndpoint,
      'https://proxy.example',
    );
  });

  test('source settings persist and legacy endpoint stays available', () {
    const settings = AppSettings(
      preloadChapterCount: 0,
      remoteParserEndpoint: 'https://proxy.example',
      sourceSettings: SourceSettings(
        autoUpdate: true,
        updateIntervalMinutes: 30,
        remoteParsingEnabled: false,
        searchConcurrency: 9,
        updateConcurrency: 3,
        cacheConcurrency: 1,
        switchSourceConcurrency: 6,
      ),
    );
    final restored = AppSettings.fromJson(settings.toJson());
    expect(restored, settings);
    expect(
      AppSettings.fromJson({
        'remoteParserEndpoint': 'https://proxy.example',
      }).sourceSettings.remoteParsingEnabled,
      isTrue,
    );
    expect(
      SourceSettings.fromJson({'searchConcurrency': 0}).searchConcurrency,
      1,
    );
  });

  testWidgets('search and changing source use separate concurrency limits', (
    tester,
  ) async {
    final http = _Network();
    final hosts = ['one.example', 'two.example', 'three.example'];
    final online = service(
      http,
      hosts.map(source).toList(),
      InMemoryBookRepository(),
      InMemoryChapterRepository(),
      const SourceSettings(searchConcurrency: 1, switchSourceConcurrency: 2),
    );
    final result = online.searchAcrossEnabledSources('Novel');
    await tester.pump();
    expect(http.opened, hasLength(1));
    for (var i = 0; i < 3; i++) {
      http.finish(i);
      await tester.pump();
      expect(http.opened, hasLength(i == 2 ? 3 : i + 2));
    }
    await result;

    final changed = online.searchAcrossEnabledSources(
      'Novel',
      changingSource: true,
    );
    await tester.pump();
    expect(http.opened, hasLength(5));
    http.finish(3);
    await tester.pump();
    expect(http.opened, hasLength(6));
    http.finish(4);
    http.finish(5);
    await changed;
  });

  testWidgets('automatic updates honor the configured concurrency and preserve progress', (
    tester,
  ) async {
    final hosts = ['one.example', 'two.example', 'three.example'];
    final shelf = hosts.map(book).toList();
    final books = InMemoryBookRepository(initialBooks: shelf);
    final http = _Network();
    final online = service(
      http,
      hosts.map(source).toList(),
      books,
      InMemoryChapterRepository(),
      const SourceSettings(updateConcurrency: 2),
    );
    final result = online.refreshAllOnlineBooksToc(shelf, automatic: true);
    await tester.pump();
    expect(http.opened, hasLength(2));
    await books.updateReadingPosition(
      bookId: shelf.first.id,
      chapterIndex: 5,
      chapterTitle: 'Existing position',
      pageIndex: 3,
      progress: .8,
      lastReadAtEpochMs: 123,
    );
    http.finish(0);
    await tester.pump();
    expect(http.opened, hasLength(3));
    http.finish(1);
    http.finish(2);
    expect((await result).succeeded, 3);
    expect((await books.getBookById(shelf.first.id))!.currentChapterIndex, 5);
  });

  testWidgets(
    'prefetch takes the next N chapters, skipping volumes and stale writes',
    (tester) async {
      final selected = book('one.example');
      final rows = [
        for (var i = 0; i < 6; i++)
          BookChapter(
            id: 'chapter-$i',
            bookId: selected.id,
            index: i,
            title: 'Chapter $i',
            url: 'https://one.example/$i',
            isVolume: i == 1,
          ),
      ];
      final books = InMemoryBookRepository(initialBooks: [selected]);
      final chapters = _CountingChapterRepository(
        initialChapters: {selected.id: rows},
      );
      final http = _Network();
      final online = service(
        http,
        [source('one.example')],
        books,
        chapters,
        const SourceSettings(cacheConcurrency: 1),
      );
      await online.prefetchNextChapters(selected, rows[0], count: 0);
      expect(http.opened, isEmpty);
      await online.prefetchNextChapters(selected, rows[0], count: 2);
      expect(chapters.fullReads, 0);
      expect(chapters.lookaheadLimit, 2);
      await tester.pump();
      expect(http.opened.map((entry) => entry.$1.path), ['/2']);
      http.finish(0);
      await tester.pump();
      expect(http.opened.map((entry) => entry.$1.path), ['/2', '/3']);
      expect(await chapters.getChapterContent(selected.id, 2), 'body-/2');
      final changed = rows.toList();
      changed[3] = rows[3].copyWith(url: 'https://one.example/replaced');
      await chapters.replaceChapters(selected.id, changed);
      http.finish(1);
      await tester.pump();
      expect(await chapters.getChapterContent(selected.id, 3), isNull);
      expect(http.opened, hasLength(2));
    },
  );
}
