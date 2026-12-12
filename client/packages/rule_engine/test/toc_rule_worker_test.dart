import 'dart:async';
import 'dart:isolate';

import 'package:core_domain/core_domain.dart';
import 'package:core_network/core_network.dart';
import 'package:rule_engine/rule_engine.dart';
import 'package:test/test.dart';

const _host = 'https://fixture.example';
const _book = Book(
  id: 'fixture',
  title: 'Worker test',
  author: '',
  mediaType: BookMediaType.text,
  tocUrl: 'https://fixture.example/toc',
);

class _CatalogHttp implements HttpClientPort {
  final requestPaths = <String>[];
  final _caller = Isolate.current;
  int chapterCount = 391;

  @override
  Future<NetworkResponse> send(NetworkRequest request) async {
    expect(Isolate.current, _caller);
    final path = Uri.parse(request.url).path;
    requestPaths.add(path);
    final body = switch (path) {
      '/toc' => '<main>catalog</main>',
      '/index' =>
        '[' +
            List.generate(
              chapterCount,
              (i) => '{"name":"Chapter $i","id":$i}',
            ).join(',') +
            ']',
      _ => throw StateError('Unexpected request'),
    };
    return NetworkResponse(statusCode: 200, body: body, finalUrl: request.url);
  }
}

class _ObservedHttp implements HttpClientPort {
  _ObservedHttp(this.inner, this.changed);
  final HttpClientPort inner;
  final void Function(int delta) changed;

  @override
  Future<NetworkResponse> send(NetworkRequest request) async {
    changed(1);
    try {
      await Future<void>.delayed(const Duration(milliseconds: 4));
      return await inner.send(request);
    } finally {
      changed(-1);
    }
  }
}

void main() {
  test(
    'a 391-chapter JS directory uses host I/O and preserves rule bindings',
    () async {
      final http = _CatalogHttp();
      final jar = InMemoryCookieStore();
      await jar.saveCookies(Uri.parse(_host), {'fixture': 'allowed'});
      final runtime = LegadoJsRuntime(httpClient: http, cookieStore: jar);
      runtime.putContextVar('saved', 'group-a');
      final executor = LocalRuleExecutor(
        httpClient: http,
        cookieStore: jar,
        jsRuntime: runtime,
        backgroundToc: true,
      );
      const rule = BookSource(
        url: _host,
        name: 'Worker fixture',
        jsLib: 'function label(s){ return s + "-" + java.get("saved"); }',
        ruleToc: BookTocRule(
          chapterList:
              '@js:JSON.parse(java.ajax("https://fixture.example/index"))',
          chapterName: '@js:label(result.name)',
          chapterUrl:
              '@js:java.put("last_seen", String(result.id)); "/chapter/" + result.id + "?k=" + java.getCookie("fixture.example", "fixture")',
        ),
      );
      final chapters = await executor.getChapterList(rule, _book);
      expect(chapters, hasLength(391));
      expect(chapters.first.title, 'Chapter 0-group-a');
      expect(
        chapters.last.url,
        'https://fixture.example/chapter/390?k=allowed',
      );
      expect(http.requestPaths, ['/toc', '/index']);
      expect(runtime.getContextVar('last_seen'), '390');
    },
  );

  test(
    'an expensive JS rule times out without starving the caller event loop',
    () async {
      final http = _CatalogHttp();
      final executor = LocalRuleExecutor(httpClient: http, backgroundToc: true);
      const heavyRule = BookSource(
        url: _host,
        name: 'Long computation',
        ruleToc: BookTocRule(
          chapterList: '@js:var n = 0; while (n < 1000000000) { n++; } [];',
          chapterName: 'name',
        ),
      );
      var ticks = 0;
      final timer = Timer.periodic(
        const Duration(milliseconds: 25),
        (_) => ticks++,
      );
      addTearDown(timer.cancel);
      final deadline = SourceRequestDeadline(const Duration(milliseconds: 800));
      await expectLater(
        deadline.run(() => executor.getChapterList(heavyRule, _book)),
        throwsA(isA<TimeoutException>()),
      );
      expect(http.requestPaths, ['/toc']);
      expect(ticks, greaterThan(5));
    },
  );

  test('a queued or in-flight worker stops a superseded rule', () async {
    final http = _CatalogHttp();
    final executor = LocalRuleExecutor(httpClient: http, backgroundToc: true);
    var active = true;
    const source = BookSource(
      url: _host,
      name: 'Canceled',
      ruleToc: BookTocRule(chapterList: '@js:[]', chapterName: 'name'),
    );
    final deadline = SourceRequestDeadline(
      const Duration(seconds: 5),
      canContinue: () => active,
    );
    final result = deadline.run(() => executor.getChapterList(source, _book));
    active = false;
    await expectLater(result, throwsA(isA<SourceRequestDiscardedException>()));
    expect(http.requestPaths, isEmpty);
  });
  test(
    'one hundred scripted directories keep worker concurrency bounded',
    () async {
      final http = _CatalogHttp()..chapterCount = 1;
      var peak = 0;
      var inFlight = 0;
      final executor = LocalRuleExecutor(
        httpClient: _ObservedHttp(http, (delta) {
          inFlight += delta;
          if (inFlight > peak) peak = inFlight;
        }),
        backgroundToc: true,
      );
      const source = BookSource(
        url: _host,
        name: 'Bulk fixture',
        ruleToc: BookTocRule(
          chapterList:
              '@js:JSON.parse(java.ajax("https://fixture.example/index"))',
          chapterName: 'name',
          chapterUrl: '@js:"/chapter/" + result.id',
        ),
      );
      final results = await Future.wait(
        List.generate(
          100,
          (index) => executor.getChapterList(
            source,
            _book.copyWith(id: 'fixture-' + index.toString()),
          ),
        ),
      );
      expect(results, hasLength(100));
      expect(results.every((list) => list.length == 1), isTrue);
      expect(peak, inInclusiveRange(1, 2));
      expect(http.requestPaths, hasLength(200));
    },
  );
}
