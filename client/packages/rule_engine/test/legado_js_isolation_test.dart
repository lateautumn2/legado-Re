import 'dart:async';

import 'package:core_domain/core_domain.dart';
import 'package:core_network/core_network.dart';
import 'package:rule_engine/rule_engine.dart';
import 'package:test/test.dart';

class _CoordinatedHttp implements HttpClientPort {
  final Completer<void> sourceAEnteredAjax = Completer<void>();
  final Completer<void> allowSourceAResume = Completer<void>();

  @override
  Future<NetworkResponse> send(NetworkRequest request) async {
    if (request.url == 'https://a.example/search?q=test') {
      return const NetworkResponse(
        statusCode: 200,
        finalUrl: 'https://a.example/search?q=test',
        body: '<div class="item"><a href="/a1">BookA</a></div>',
      );
    }
    if (request.url == 'https://b.example/search?q=test') {
      return const NetworkResponse(
        statusCode: 200,
        finalUrl: 'https://b.example/search?q=test',
        body: '<div class="item"><a href="/b1">BookB</a></div>',
      );
    }
    if (request.url == 'https://a.example/ajax') {
      if (!sourceAEnteredAjax.isCompleted) {
        sourceAEnteredAjax.complete();
      }
      await allowSourceAResume.future;
      return const NetworkResponse(
        statusCode: 200,
        finalUrl: 'https://a.example/ajax',
        body: 'ok-a',
      );
    }
    if (request.url == 'https://b.example/ajax') {
      return const NetworkResponse(
        statusCode: 200,
        finalUrl: 'https://b.example/ajax',
        body: 'ok-b',
      );
    }
    return NetworkResponse(statusCode: 404, finalUrl: request.url, body: '');
  }
}

void main() {
  test('P1-3: concurrent sources isolate java.put/java.get across async await', () async {
    final http = _CoordinatedHttp();
    final runtime = LegadoJsRuntime(httpClient: http);
    final executor = LocalRuleExecutor(httpClient: http, jsRuntime: runtime);

    const sourceA = BookSource(
      url: 'https://a.example',
      name: 'Source A',
      searchUrl: 'https://a.example/search?q={{key}}',
      ruleSearch: BookSearchRule(
        bookList: '.item',
        name:
            '@js:java.put("id", "bookA"); java.ajax("https://a.example/ajax"); java.get("id")',
        bookUrl: 'a@href',
      ),
    );
    const sourceB = BookSource(
      url: 'https://b.example',
      name: 'Source B',
      searchUrl: 'https://b.example/search?q={{key}}',
      ruleSearch: BookSearchRule(
        bookList: '.item',
        name:
            '@js:java.put("id", "bookB"); java.ajax("https://b.example/ajax"); java.get("id")',
        bookUrl: 'a@href',
      ),
    );

    final futureA = executor.search(sourceA, 'test');
    await http.sourceAEnteredAjax.future;

    // Run source B to completion while source A is suspended in java.ajax().
    final resultsB = await executor.search(sourceB, 'test');
    http.allowSourceAResume.complete();
    final resultsA = await futureA;

    expect(resultsB.single.title, 'bookB');
    expect(resultsA.single.title, 'bookA');
  });

  test('P1-3: cache.put is namespaced per source and invokes persistence callbacks', () async {
    Map<String, String> persistedCache = const <String, String>{};
    Map<String, String> persistedLogin = const <String, String>{};

    final runtime = LegadoJsRuntime(
      onCacheChanged: (next) => persistedCache = next,
      onLoginInfoChanged: (next) => persistedLogin = next,
    );
    const sourceA = BookSource(url: 'https://a.example', name: 'A');
    const sourceB = BookSource(url: 'https://b.example', name: 'B');

    await runtime.evaluateScript(
      script: 'cache.put("k", "valA"); source.putLoginInfo("{\\"u\\":\\"a\\"}");',
      result: '',
      source: sourceA,
      baseUrl: sourceA.url,
    );
    await runtime.evaluateScript(
      script: 'cache.put("k", "valB");',
      result: '',
      source: sourceB,
      baseUrl: sourceB.url,
    );

    expect(
      await runtime.evaluateScript(
        script: 'cache.get("k")',
        result: '',
        source: sourceA,
        baseUrl: sourceA.url,
      ),
      'valA',
    );
    expect(
      await runtime.evaluateScript(
        script: 'cache.get("k")',
        result: '',
        source: sourceB,
        baseUrl: sourceB.url,
      ),
      'valB',
    );

    // Reload into a fresh runtime from persisted maps.
    final restored = LegadoJsRuntime(
      initialCacheStore: persistedCache,
      initialLoginInfoStore: persistedLogin,
    );
    expect(
      await restored.evaluateScript(
        script: 'cache.get("k")',
        result: '',
        source: sourceA,
        baseUrl: sourceA.url,
      ),
      'valA',
    );
    expect(
      await restored.evaluateScript(
        script: 'source.getLoginInfo()',
        result: '',
        source: sourceA,
        baseUrl: sourceA.url,
      ),
      '{"u":"a"}',
    );
  });

  test('P2-14: java.setContent updates baseUrl and __dom_attr resolves abs:href/abs:src', () async {
    final runtime = LegadoJsRuntime();
    final resolved = await runtime.evaluateScript(
      script: '''
        java.setContent('<div><a href="/chap/2">Ch2</a><img src="pic/1.jpg"/></div>', 'https://novel.example/book/10/');
        var link = java.getString('a@href');
        var url = java.toURL('next.html');
        var doc = org.jsoup.Jsoup.parse('<a href="/rel">R</a><img src="img/a.png"/>');
        var absHref = doc.select('a').first().attr('abs:href');
        var absSrc = doc.select('img').first().attr('abs:src');
        JSON.stringify({link: link, url: url, absHref: absHref, absSrc: absSrc});
      ''',
      result: '',
      baseUrl: 'https://old.example/',
    );
    expect(
      resolved,
      '{"link":"https://novel.example/chap/2","url":"https://novel.example/book/10/next.html","absHref":"https://novel.example/rel","absSrc":"https://novel.example/book/10/img/a.png"}',
    );
  });
}
