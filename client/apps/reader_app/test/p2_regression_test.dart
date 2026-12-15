import 'dart:async';
import 'dart:convert';

import 'package:core_domain/core_domain.dart';
import 'package:core_network/core_network.dart';
import 'package:core_storage/core_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reader_app/app/online_book_service.dart';
import 'package:reader_app/app/webview/flutter_inappwebview_bridge.dart';
import 'package:reader_app/app/webview/qysg_webview_executor.dart';
import 'package:rule_engine/rule_engine.dart';

class _DelayedBookHttp implements HttpClientPort {
  final Completer<void> detailEntered = Completer<void>();
  final Completer<void> allowFinish = Completer<void>();

  @override
  Future<NetworkResponse> send(NetworkRequest request) async {
    if (request.url.endsWith('/book')) {
      if (!detailEntered.isCompleted) {
        detailEntered.complete();
      }
      await allowFinish.future;
      return const NetworkResponse(
        statusCode: 200,
        finalUrl: 'https://novel.example/book',
        body:
            '<h1 class="title">新书名</h1><div class="intro">最新简介</div><a class="toc" href="/toc">目录</a>',
      );
    }
    if (request.url.endsWith('/toc')) {
      return const NetworkResponse(
        statusCode: 200,
        finalUrl: 'https://novel.example/toc',
        body: '<ul id="c"><li><a href="/c1">第一章</a></li><li><a href="/c2">第二章</a></li></ul>',
      );
    }
    return NetworkResponse(statusCode: 404, finalUrl: request.url, body: '');
  }
}

void main() {
  test('P2-13: QysgWebViewExecutor.selectEvictionKey skips active sessions', () {
    final candidate = QysgWebViewExecutor.selectEvictionKey<String>(const [
      (key: 's1', lastUsedMs: 100, active: true),
      (key: 's2', lastUsedMs: 200, active: false),
      (key: 's3', lastUsedMs: 300, active: false),
    ]);
    expect(candidate, 's2');

    final noneIdle = QysgWebViewExecutor.selectEvictionKey<String>(const [
      (key: 's1', lastUsedMs: 100, active: true),
      (key: 's2', lastUsedMs: 200, active: true),
    ]);
    expect(noneIdle, isNull);
  });

  test(
    'P2-13: refreshBookDetailAndToc does not resurrect deleted book and merges concurrent progress',
    () async {
      const source = BookSource(
        url: 'https://novel.example',
        name: 'Novel',
        ruleBookInfo: BookInfoRule(
          name: '.title@text',
          intro: '.intro@text',
          tocUrl: '.toc@href',
        ),
        ruleToc: BookTocRule(
          chapterList: '#c li a',
          chapterName: 'text',
          chapterUrl: 'href',
        ),
      );
      const book = Book(
        id: 'book-race-1',
        title: '旧书名',
        author: '作者',
        mediaType: BookMediaType.text,
        originUrl: 'https://novel.example/book',
        originName: 'Novel',
        sourceUrl: 'https://novel.example',
        bookUrl: 'https://novel.example/book',
        currentChapterIndex: 0,
        currentPageIndex: 0,
        groupId: 'g-old',
      );

      // Case 1: Book removed while refresh is in flight -> must NOT resurrect.
      final http1 = _DelayedBookHttp();
      final bookRepo1 = InMemoryBookRepository(initialBooks: const <Book>[book]);
      final service1 = OnlineBookService(
        bookRepo: bookRepo1,
        chapterRepo: InMemoryChapterRepository(),
        sourceRepo: InMemoryBookSourceRepository(initialSources: const [source]),
        replaceRuleRepo: InMemoryReplaceRuleRepository(),
        router: SourceExecutorRouter(
          localExecutor: LocalRuleExecutor(httpClient: http1),
        ),
      );

      final refreshFuture1 = service1.refreshBookDetailAndToc(book);
      await http1.detailEntered.future;
      await bookRepo1.removeBook(book.id);
      http1.allowFinish.complete();
      await refreshFuture1;
      expect(await bookRepo1.getBookById(book.id), isNull);

      // Case 2: Progress & group updated while refresh is in flight -> must preserve them.
      final http2 = _DelayedBookHttp();
      final bookRepo2 = InMemoryBookRepository(initialBooks: const <Book>[book]);
      final service2 = OnlineBookService(
        bookRepo: bookRepo2,
        chapterRepo: InMemoryChapterRepository(),
        sourceRepo: InMemoryBookSourceRepository(initialSources: const [source]),
        replaceRuleRepo: InMemoryReplaceRuleRepository(),
        router: SourceExecutorRouter(
          localExecutor: LocalRuleExecutor(httpClient: http2),
        ),
      );

      final refreshFuture2 = service2.refreshBookDetailAndToc(book);
      await http2.detailEntered.future;
      await bookRepo2.upsertBook(
        book.copyWith(
          currentChapterIndex: 5,
          currentPageIndex: 3,
          currentChapterTitle: '第五章',
          progress: 0.75,
          groupId: 'g-vip',
        ),
      );
      http2.allowFinish.complete();
      final refreshed = await refreshFuture2;

      expect(refreshed.book.title, '新书名');
      expect(refreshed.book.intro, '最新简介');
      expect(refreshed.book.totalChapters, 2);
      expect(refreshed.book.currentChapterIndex, 5);
      expect(refreshed.book.currentPageIndex, 3);
      expect(refreshed.book.currentChapterTitle, '第五章');
      expect(refreshed.book.progress, 0.75);
      expect(refreshed.book.groupId, 'g-vip');
    },
  );

  test('P2-14: FlutterInAppWebViewBridge compiles Java regex safely and preserves POST headers', () {
    final ci = FlutterInAppWebViewBridge.compileSafeRuleRegExp(r'(?i)\.m3u8$');
    expect(ci, isNotNull);
    expect(ci!.hasMatch('https://cdn.example/PLAY.M3U8'), isTrue);

    // Malformed regex must return null instead of throwing FormatException.
    expect(
      FlutterInAppWebViewBridge.compileSafeRuleRegExp(r'[unclosed'),
      isNull,
    );
    expect(FlutterInAppWebViewBridge.compileSafeRuleRegExp(''), isNull);

    final postReq = FlutterInAppWebViewBridge.buildHeadlessInitialRequest(
      normalizedUrl: 'https://api.example/search',
      html: null,
      body: 'q=test',
      sanitizedHeaders: const <String, String>{
        'Referer': 'https://api.example/',
        'X-Custom': '1',
      },
    );
    expect(postReq, isNotNull);
    expect(postReq!.method, 'POST');
    expect(utf8.decode(postReq.body!), 'q=test');
    expect(postReq.headers?['Referer'], 'https://api.example/');
    expect(postReq.headers?['X-Custom'], '1');
  });
}
