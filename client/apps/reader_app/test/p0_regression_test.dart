import 'dart:async';
import 'dart:convert';

import 'package:core_domain/core_domain.dart';
import 'package:core_network/core_network.dart';
import 'package:core_storage/core_storage.dart';
import 'package:feature_video/feature_video.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reader_app/app/external_url_launcher.dart';
import 'package:reader_app/app/legado_app.dart';
import 'package:reader_app/app/online_book_service.dart';
import 'package:reader_app/app/providers.dart';
import 'package:reader_app/app/router.dart';
import 'package:reader_app/app/webview/interactive_webview_screen.dart';
import 'package:rule_engine/rule_engine.dart';

class _StubHttpClient implements HttpClientPort {
  _StubHttpClient(this._handler);

  final Future<NetworkResponse> Function(NetworkRequest request) _handler;

  @override
  Future<NetworkResponse> send(NetworkRequest request) => _handler(request);
}

class _RecordingWebViewBridge implements WebViewBridgePort {
  final List<({String url, String title, bool showVerifyAction})> opens =
      <({String url, String title, bool showVerifyAction})>[];

  @override
  Future<String> getDefaultUserAgent() async => 'TestUA/1.0';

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
  }) async =>
      WebViewFetchResult(html: '', finalUrl: url);

  @override
  Future<InteractiveBrowserResult> openInteractiveBrowser({
    required String url,
    String title = '浏览器验证',
    Map<String, String> headers = const <String, String>{},
    String? initialHtml,
    Map<String, FutureOr<dynamic> Function(List<dynamic>)>? customJsHandlers,
    Future<bool> Function(String url)? shouldOverrideUrlLoading,
    bool showVerifyAction = true,
  }) async {
    opens.add((url: url, title: title, showVerifyAction: showVerifyAction));
    return InteractiveBrowserResult(finalUrl: url, completed: false);
  }
}

void main() {
  test('P0-1: OnlineBookService.searchInBook finds cached/local body text in SQLite', () async {
    final db = LegadoDatabase.openInMemory();
    addTearDown(db.dispose);
    final bookRepo = SqliteBookRepository(db);
    final chapterRepo = SqliteChapterRepository(db);
    const book = Book(
      id: 'b-sql-search',
      title: '测试书',
      author: '作者',
      originUrl: 'local://b-sql-search',
      mediaType: BookMediaType.text,
      isLocal: true,
    );
    await bookRepo.upsertBook(book);
    await chapterRepo.replaceChapters(book.id, const <BookChapter>[
      BookChapter(
        id: 'c0',
        bookId: 'b-sql-search',
        index: 0,
        title: '第一章',
        url: '',
        content: '星辰大海就在前方',
      ),
    ]);

    final service = OnlineBookService(
      bookRepo: bookRepo,
      chapterRepo: chapterRepo,
      sourceRepo: InMemoryBookSourceRepository(),
      replaceRuleRepo: InMemoryReplaceRuleRepository(),
      router: SourceExecutorRouter(localExecutor: LocalRuleExecutor()),
    );

    final matches = await service.searchInBook(book.id, '星辰大海');
    expect(matches, hasLength(1));
    expect(matches.first.chapterIndex, 0);
    expect(matches.first.chapterTitle, '第一章');
    expect(matches.first.snippet, contains('星辰大海'));
  });

  testWidgets('P0-2: removing book B from shelf while reading does not fall back to book A', (
    tester,
  ) async {
    const bookA = Book(
      id: 'book-a',
      title: '第一本书A',
      author: '作者A',
      originUrl: 'local://book-a',
      mediaType: BookMediaType.text,
      isLocal: true,
      currentChapterIndex: 0,
      currentChapterTitle: 'A-第一章',
    );
    const bookB = Book(
      id: 'book-b',
      title: '第二本书B',
      author: '作者B',
      originUrl: 'local://book-b',
      mediaType: BookMediaType.text,
      isLocal: true,
      currentChapterIndex: 1,
      currentChapterTitle: 'B-第二章',
    );
    final bookRepo = InMemoryBookRepository(initialBooks: const <Book>[bookA, bookB]);
    final chapterRepo = InMemoryChapterRepository(
      initialChapters: <String, List<BookChapter>>{
        bookA.id: const <BookChapter>[
          BookChapter(
            id: 'a0',
            bookId: 'book-a',
            index: 0,
            title: 'A-第一章',
            url: 'local://a0',
            content: '这是书A的正文内容。',
          ),
        ],
        bookB.id: const <BookChapter>[
          BookChapter(
            id: 'b0',
            bookId: 'book-b',
            index: 0,
            title: 'B-第一章',
            url: 'local://b0',
            content: '这是书B第一章正文内容。',
          ),
          BookChapter(
            id: 'b1',
            bookId: 'book-b',
            index: 1,
            title: 'B-第二章',
            url: 'local://b1',
            content: '这是书B第二章正文内容。',
          ),
        ],
      },
    );

    final container = ProviderContainer(
      overrides: [
        bookRepositoryProvider.overrideWithValue(bookRepo),
        chapterRepositoryProvider.overrideWithValue(chapterRepo),
        bookSourceRepositoryProvider.overrideWithValue(InMemoryBookSourceRepository()),
        replaceRuleRepositoryProvider.overrideWithValue(InMemoryReplaceRuleRepository()),
        settingsRepositoryProvider.overrideWithValue(InMemorySettingsRepository()),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const LegadoApp(),
      ),
    );
    await tester.pumpAndSettle();

    // Open reader for book B.
    container.read(goRouterProvider).go('/reader/${bookB.id}');
    await tester.pumpAndSettle();
    expect(find.textContaining('这是书B第二章正文内容'), findsOneWidget);

    // Remove book B from shelf while reader is open.
    await container.read(booksProvider.notifier).removeBook(bookB.id);
    await tester.pumpAndSettle();

    // Reader must show not-found state instead of falling back to book A.
    expect(find.text('未找到对应书籍'), findsOneWidget);
    expect(find.textContaining('这是书A的正文内容'), findsNothing);

    // Book A must remain untouched in shelf and repository.
    final remaining = container.read(booksProvider);
    expect(remaining.map((b) => b.id), <String>[bookA.id]);
    expect(remaining.first.currentChapterIndex, 0);
    expect(remaining.first.currentChapterTitle, 'A-第一章');
  });

  testWidgets('P0-2: removing video book B keeps cached snapshot and never deletes book A', (
    tester,
  ) async {
    const bookA = Book(
      id: 'book-a',
      title: '第一本书A',
      author: '作者A',
      originUrl: 'local://book-a',
      mediaType: BookMediaType.text,
      isLocal: true,
    );
    const videoB = Book(
      id: 'video-b',
      title: '视频书B',
      author: 'UP主B',
      originUrl: 'https://video.example/b',
      sourceUrl: 'https://video.example',
      mediaType: BookMediaType.video,
    );
    final bookRepo = InMemoryBookRepository(initialBooks: const <Book>[bookA, videoB]);
    final chapterRepo = InMemoryChapterRepository(
      initialChapters: <String, List<BookChapter>>{
        videoB.id: const <BookChapter>[
          BookChapter(
            id: 'v0',
            bookId: 'video-b',
            index: 0,
            title: '第1集',
            url: 'https://video.example/b/1.mp4',
          ),
        ],
      },
    );

    final container = ProviderContainer(
      overrides: [
        bookRepositoryProvider.overrideWithValue(bookRepo),
        chapterRepositoryProvider.overrideWithValue(chapterRepo),
        bookSourceRepositoryProvider.overrideWithValue(InMemoryBookSourceRepository()),
        replaceRuleRepositoryProvider.overrideWithValue(InMemoryReplaceRuleRepository()),
        settingsRepositoryProvider.overrideWithValue(InMemorySettingsRepository()),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const LegadoApp(),
      ),
    );
    await tester.pumpAndSettle();

    container.read(goRouterProvider).go('/video/${videoB.id}');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    final initialScreen = tester.widget<VideoPlayerScreen>(
      find.byType(VideoPlayerScreen),
    );
    expect(initialScreen.book.id, videoB.id);
    expect(initialScreen.inBookshelf, isTrue);

    // Toggle shelf: remove video B.
    initialScreen.onToggleShelf!();
    await tester.pump(const Duration(milliseconds: 50));

    final afterRemove = tester.widget<VideoPlayerScreen>(
      find.byType(VideoPlayerScreen),
    );
    expect(afterRemove.book.id, videoB.id);
    expect(afterRemove.inBookshelf, isFalse);
    expect(container.read(booksProvider).map((b) => b.id), <String>[bookA.id]);

    // Toggle shelf again: must re-add video B and never delete book A.
    afterRemove.onToggleShelf!();
    await tester.pump(const Duration(milliseconds: 50));
    expect(
      container.read(booksProvider).map((b) => b.id).toSet(),
      <String>{bookA.id, videoB.id},
    );
  });

  test('P0-3: parseAllowedExternalHttpUri validates schemes strictly', () {
    expect(
      parseAllowedExternalHttpUri('https://github.com/lateautumn2/legado-Re/releases'),
      isNotNull,
    );
    expect(parseAllowedExternalHttpUri('http://example.com/app.apk'), isNotNull);
    expect(parseAllowedExternalHttpUri('javascript:alert(1)'), isNull);
    expect(parseAllowedExternalHttpUri('file:///etc/passwd'), isNull);
    expect(parseAllowedExternalHttpUri('intent://scan'), isNull);
    expect(parseAllowedExternalHttpUri(''), isNull);
  });

  testWidgets('P0-3: about release download opens external browser and falls back cleanly', (
    tester,
  ) async {
    const channel = MethodChannel('dev.fluttercommunity.plus/package_info');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      return <String, Object?>{'version': '3.26.121401'};
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    final launchedUrls = <String>[];
    var externalSucceeds = true;
    final bridge = _RecordingWebViewBridge();
    final http = _StubHttpClient((req) async {
      return NetworkResponse(
        statusCode: 200,
        finalUrl: req.url,
        body: jsonEncode(<String, Object?>{
          'tag_name': 'v3.27.010101',
          'name': 'Reading Re 3.27.010101',
          'body': '- 修复多项问题',
          'html_url': 'https://github.com/lateautumn2/legado-Re/releases/tag/v3.27.010101',
        }),
      );
    });

    final container = ProviderContainer(
      overrides: [
        httpClientProvider.overrideWithValue(http),
        webViewBridgeProvider.overrideWithValue(bridge),
        externalUrlLauncherProvider.overrideWithValue((url) async {
          launchedUrls.add(url);
          return externalSucceeds;
        }),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const LegadoApp(),
      ),
    );
    await tester.pumpAndSettle();

    container.read(goRouterProvider).go('/about');
    await tester.pumpAndSettle();

    await tester.tap(find.text('版本 3.26.121401'));
    await tester.pumpAndSettle();
    expect(find.text('前往下载'), findsOneWidget);

    await tester.tap(find.text('前往下载'));
    await tester.pumpAndSettle();

    expect(
      launchedUrls,
      <String>['https://github.com/lateautumn2/legado-Re/releases/tag/v3.27.010101'],
    );
    expect(bridge.opens, isEmpty);

    // Fallback path when external launcher returns false: opens WebView with showVerifyAction=false.
    externalSucceeds = false;
    await tester.tap(find.text('版本 3.26.121401'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('前往下载'));
    await tester.pumpAndSettle();

    expect(bridge.opens, hasLength(1));
    expect(bridge.opens.single.showVerifyAction, isFalse);
  });

  testWidgets('P0-3: InteractiveWebViewScreen hides verify action and forwards download callback', (
    tester,
  ) async {
    final downloaded = <String>[];
    late Future<void> Function(String url) triggerDownload;

    await tester.pumpWidget(
      MaterialApp(
        home: InteractiveWebViewScreen(
          url: 'https://github.com/lateautumn2/legado-Re/releases',
          title: '版本更新',
          showVerifyAction: false,
          onDownloadUrl: (url) async {
            downloaded.add(url);
            return true;
          },
          testWebViewBuilder: (_, onDownload) {
            triggerDownload = onDownload;
            return const SizedBox.expand();
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('完成验证'), findsNothing);
    await triggerDownload(
      'https://github.com/lateautumn2/legado-Re/releases/download/v1/app.apk',
    );
    await tester.pump();

    expect(
      downloaded,
      <String>['https://github.com/lateautumn2/legado-Re/releases/download/v1/app.apk'],
    );
    expect(find.text('已在外部浏览器中打开下载链接'), findsOneWidget);
  });
}
