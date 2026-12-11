import 'package:core_domain/core_domain.dart';
import 'package:core_network/core_network.dart';
import 'package:core_storage/core_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reader_app/app/online_book_service.dart';
import 'package:rule_engine/rule_engine.dart';

class _Fixture implements HttpClientPort {
  final requests = <String>[];

  @override
  Future<NetworkResponse> send(NetworkRequest request) async {
    final host = Uri.parse(request.url).host;
    requests.add(host);
    return NetworkResponse(
      statusCode: host == 'broken.example' ? 500 : 200,
      finalUrl: request.url,
      body: host == 'main.example'
          ? '<div class="book"><a href="/book">Found title</a></div>'
          : '<div class="empty">No results</div>',
    );
  }
}

BookSource _source(String host, {String group = 'Main', bool enabled = true}) =>
    BookSource(
      url: 'https://$host',
      name: host,
      group: group,
      enabled: enabled,
      searchUrl: '/search?q={{key}}',
      ruleSearch: const BookSearchRule(
        bookList: '.book',
        name: 'a@text',
        bookUrl: 'a@href',
      ),
    );

OnlineBookService _service(_Fixture fixture, List<BookSource> sources) =>
    OnlineBookService(
      bookRepo: InMemoryBookRepository(),
      chapterRepo: InMemoryChapterRepository(),
      sourceRepo: InMemoryBookSourceRepository(initialSources: sources),
      replaceRuleRepo: InMemoryReplaceRuleRepository(),
      router: SourceExecutorRouter(
        localExecutor: LocalRuleExecutor(httpClient: fixture),
      ),
    );

class _SlowQysg implements QysgSourceExecutorPort {
  final started = <String>[];

  @override
  Future<List<SearchResultItem>> search(
    BookSource source,
    String keyword, {
    int page = 1,
  }) async {
    started.add(source.url);
    await Future<void>.delayed(const Duration(seconds: 20));
    return [
      SearchResultItem(
        title: keyword,
        author: 'Test',
        bookUrl: 'https://fixture.example/book',
        sourceUrl: source.url,
      ),
    ];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('cold QYSG source can finish after the HTML rule deadline', (
    tester,
  ) async {
    const source = BookSource(
      url: 'https://fixture.example',
      name: 'QYSG fixture',
      format: BookSourceFormat.qysg,
      searchUrl: 'qysg://search',
    );
    final service = OnlineBookService(
      bookRepo: InMemoryBookRepository(),
      chapterRepo: InMemoryChapterRepository(),
      sourceRepo: InMemoryBookSourceRepository(initialSources: [source]),
      replaceRuleRepo: InMemoryReplaceRuleRepository(),
      router: SourceExecutorRouter(
        localExecutor: LocalRuleExecutor(
          httpClient: _Fixture(),
          qysgExecutor: _SlowQysg(),
        ),
      ),
    );
    final outcome = expectLater(
      service.searchAcrossEnabledSources('Found'),
      completion(hasLength(1)),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 20));
    await outcome;
  });

  testWidgets('bulk QYSG search uses at most two WebView workers', (
    tester,
  ) async {
    final engine = _SlowQysg();
    final sources = [
      for (var i = 0; i < 5; i++)
        BookSource(
          url: 'https://qysg-$i.example',
          name: 'QYSG $i',
          format: BookSourceFormat.qysg,
          searchUrl: 'qysg://search',
        ),
    ];
    final service = OnlineBookService(
      bookRepo: InMemoryBookRepository(),
      chapterRepo: InMemoryChapterRepository(),
      sourceRepo: InMemoryBookSourceRepository(initialSources: sources),
      replaceRuleRepo: InMemoryReplaceRuleRepository(),
      router: SourceExecutorRouter(
        localExecutor: LocalRuleExecutor(
          httpClient: _Fixture(),
          qysgExecutor: engine,
        ),
      ),
    );
    final outcome = service.searchAcrossEnabledSources('Found');
    await tester.pump();
    expect(engine.started, hasLength(2));
    await tester.pump(const Duration(seconds: 20));
    expect(engine.started, hasLength(4));
    await tester.pump(const Duration(seconds: 20));
    expect(engine.started, hasLength(5));
    await tester.pump(const Duration(seconds: 20));
    final results = await outcome;
    expect(results.single.candidates, hasLength(5));
  });

  test('search includes main source after the old 15-source cutoff', () async {
    final fixture = _Fixture();
    final service = _service(fixture, [
      for (var i = 0; i < 19; i++) _source('empty-$i.example'),
      _source('broken.example'),
      _source('main.example', group: 'Other； Main'),
      _source('disabled.example', enabled: false),
    ]);
    final results = await service.searchAcrossEnabledSources(
      'Found',
      groupFilter: 'Main',
    );
    expect(results.single.primary.title, 'Found title');
    expect(results.single.primary.sourceUrl, 'https://main.example');
    expect(fixture.requests, hasLength(21));
    expect(fixture.requests, isNot(contains('disabled.example')));
  });

  test(
    'selected URLs restrict HTTP requests and distinguish failures',
    () async {
      final fixture = _Fixture();
      final service = _service(fixture, [
        _source('broken.example'),
        _source('empty.example'),
        _source('main.example'),
      ]);
      expect(
        await service.searchAcrossEnabledSources('Found', sourceUrls: {}),
        isEmpty,
      );
      expect(fixture.requests, isEmpty);
      expect(
        await service.searchAcrossEnabledSources(
          'Found',
          sourceUrls: {'https://main.example'},
        ),
        hasLength(1),
      );
      expect(fixture.requests, ['main.example']);
      await expectLater(
        service.searchAcrossEnabledSources(
          'Missing',
          sourceUrls: {'https://broken.example'},
        ),
        throwsA(
          isA<OnlineBookSearchException>().having(
            (error) => error.message,
            'summary',
            '1 个书源请求或解析失败',
          ),
        ),
      );
      expect(
        await service.searchAcrossEnabledSources(
          'Missing',
          sourceUrls: {'https://empty.example'},
        ),
        isEmpty,
      );
    },
  );
}
