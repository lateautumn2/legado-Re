import 'dart:async';
import 'dart:convert';

import 'package:core_domain/core_domain.dart';
import 'package:core_network/core_network.dart';
import 'package:rule_engine/rule_engine.dart';
import 'package:test/test.dart';

class _MockHttpClient implements HttpClientPort {
  _MockHttpClient(this.routes);

  final Map<String, NetworkResponse> routes;
  final List<NetworkRequest> requests = <NetworkRequest>[];

  @override
  Future<NetworkResponse> send(NetworkRequest request) async {
    requests.add(request);
    final response = routes[request.url];
    if (response == null) {
      return NetworkResponse(
        statusCode: 404,
        body: 'Not Found: ${request.url}',
        finalUrl: request.url,
      );
    }
    return response;
  }
}

class _FakeRemoteExecutor implements SourceExecutor {
  @override
  RuleExecutionOrigin get origin => RuleExecutionOrigin.remoteProxy;

  @override
  Future<List<SearchResultItem>> search(
    BookSource source,
    String keyword, {
    int page = 1,
  }) async {
    return <SearchResultItem>[
      SearchResultItem(
        title: '$keyword (Proxy)',
        author: '远端作者',
        bookUrl: 'https://proxy.example/book/1',
        sourceUrl: source.url,
      ),
    ];
  }

  @override
  Future<List<SearchResultItem>> explore(
    BookSource source,
    String exploreUrl, {
    int page = 1,
  }) async =>
      const <SearchResultItem>[];

  @override
  Future<Book> getBookInfo(BookSource source, String bookUrl) async => Book(
        id: bookUrl,
        title: 'ProxyBook',
        author: 'Author',
        mediaType: BookMediaType.text,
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
      'proxy content';
}

void main() {
  test('failing TOC pagination does not return a partial directory', () async {
    const first = 'https://toc.example/list';
    const second = 'https://toc.example/next';
    final client = _MockHttpClient({
      first: const NetworkResponse(
        statusCode: 200,
        finalUrl: first,
        body: '<ul><li><a href="/chapter/1">One</a></li></ul>'
            '<a id="next" href="/next">Next</a>',
      ),
      second: const NetworkResponse(statusCode: 503, body: 'Unavailable'),
    });
    const source = BookSource(
      url: 'https://toc.example',
      name: 'Fixture',
      ruleToc: BookTocRule(
        chapterList: 'li a',
        chapterName: 'text',
        chapterUrl: 'href',
        nextTocUrl: '#next@href',
      ),
    );
    await expectLater(
      LocalRuleExecutor(httpClient: client).getChapterList(
        source,
        const Book(
          id: 'toc', title: 'Book', author: '', mediaType: BookMediaType.text,
          tocUrl: first,
        ),
      ),
      throwsA(isA<TocHttpStatusException>().having((e) => e.statusCode, 'status', 503)),
    );
    expect(client.requests.map((req) => req.url), [first, second]);
  });
  const paginationBook = Book(
    id: 'pagination',
    title: 'Book',
    author: 'Author',
    mediaType: BookMediaType.text,
    tocUrl: 'https://novel.test/toc',
  );
  const paginationSource = BookSource(
    url: 'https://novel.test',
    name: 'Pages',
    ruleToc: BookTocRule(
      chapterList: '.chapter',
      chapterName: 'text',
      chapterUrl: 'href',
      nextTocUrl: '.next@href',
    ),
    ruleContent: BookContentRule(
      content: '#body@text',
      nextContentUrl: '.next@href',
    ),
  );
  const chapter = BookChapter(
    id: 'pagination:0',
    bookId: 'pagination',
    index: 0,
    title: 'Chapter',
    url: 'https://novel.test/ch/1',
  );

  test('never fetches an unused page past the chapter page cap', () async {
    final http = _MockHttpClient({
      for (var page = 1; page <= 26; page++)
        'https://novel.test/ch/$page': NetworkResponse(
          statusCode: 200,
          finalUrl: 'https://novel.test/ch/$page',
          body:
              '<div id="body">[page $page]</div><a class="next" href="/ch/${page + 1}">Next</a>',
        ),
    });
    final executor = LocalRuleExecutor(httpClient: http);
    final text = await executor.getContent(
      paginationSource,
      paginationBook,
      chapter,
    );
    expect(http.requests, hasLength(25));
    expect(text, contains('[page 25]'));
    expect(text, isNot(contains('[page 26]')));
  });

  for (final next in [
    '#more',
    'javascript:void(0)',
    'mailto:test@example.test',
  ]) {
    test('skips invalid or fragment-only chapter pagination: $next', () async {
      final http = _MockHttpClient({
        chapter.url: NetworkResponse(
          statusCode: 200,
          finalUrl: chapter.url,
          body:
              '<div id="body">Chapter start</div><a class="next" href="$next">Next</a>',
        ),
      });
      final executor = LocalRuleExecutor(httpClient: http);
      final text = await executor.getContent(
        paginationSource,
        paginationBook,
        chapter,
      );
      expect(text.trim(), 'Chapter start');
      expect(http.requests.map((r) => r.url), [chapter.url]);
    });
  }

  test(
    'redirects back to an already parsed chapter do not append repeated content',
    () async {
      const body =
          '<div id="body">Chapter start</div><a class="next" href="/alias">Next</a>';
      final http = _MockHttpClient({
        chapter.url: NetworkResponse(
          statusCode: 200,
          finalUrl: chapter.url,
          body: body,
        ),
        'https://novel.test/alias': NetworkResponse(
          statusCode: 200,
          finalUrl: '${chapter.url}#again',
          body: body,
        ),
      });
      final executor = LocalRuleExecutor(httpClient: http);
      expect(
        (await executor.getContent(
          paginationSource,
          paginationBook,
          chapter,
        )).trim(),
        'Chapter start',
      );
      expect(http.requests, hasLength(2));
    },
  );

  test(
    'directory redirects back to an old page neither duplicate chapters nor follow stale links',
    () async {
      final http = _MockHttpClient({
        paginationBook.tocUrl: NetworkResponse(
          statusCode: 200,
          finalUrl: paginationBook.tocUrl,
          body:
              '<a class="chapter" href="/ch/1">First</a><a class="next" href="/toc-alias">Next</a>',
        ),
        'https://novel.test/toc-alias': NetworkResponse(
          statusCode: 200,
          finalUrl: '${paginationBook.tocUrl}#same',
          body:
              '<a class="chapter" href="/ch/1">First</a><a class="next" href="/should-not-fetch">Next</a>',
        ),
      });
      final executor = LocalRuleExecutor(httpClient: http);
      expect(
        (await executor.getChapterList(
          paginationSource,
          paginationBook,
        )).map((c) => c.title),
        ['First'],
      );
      expect(http.requests.map((r) => r.url), [
        paginationBook.tocUrl,
        'https://novel.test/toc-alias',
      ]);
    },
  );

  test(
    'empty or unsupported initial chapter address is rejected before transport',
    () async {
      final http = _MockHttpClient({});
      final executor = LocalRuleExecutor(httpClient: http);
      for (final url in ['', 'javascript:void(0)']) {
        await expectLater(
          executor.getContent(
            paginationSource,
            paginationBook,
            chapter.copyWith(url: url),
          ),
          throwsFormatException,
        );
      }
      expect(http.requests, isEmpty);
    },
  );

  group('LocalRuleExecutor HTML pipeline', () {
    test('runs search -> info -> toc -> content with relative URLs and regex cleanup',
        () async {
      final http = _MockHttpClient(<String, NetworkResponse>{
        'https://novel.test/search?q=%E4%B8%89%E4%BD%93&page=1':
            const NetworkResponse(
          statusCode: 200,
          finalUrl: 'https://novel.test/search?q=%E4%B8%89%E4%BD%93&page=1',
          body: '''
            <html><body>
              <div class="book-item">
                <a class="title" href="/book/101.html">三体全集</a>
                <span class="author">作者：刘慈欣</span>
                <img src="/covers/101.jpg"/>
              </div>
            </body></html>
          ''',
        ),
        'https://novel.test/book/101.html': const NetworkResponse(
          statusCode: 200,
          finalUrl: 'https://novel.test/book/101.html',
          body: '''
            <html><body>
              <h1 id="book-title">三体全集</h1>
              <span class="book-author">刘慈欣</span>
              <a id="toc-link" href="/book/101/toc">查看目录</a>
            </body></html>
          ''',
        ),
        'https://novel.test/book/101/toc': const NetworkResponse(
          statusCode: 200,
          finalUrl: 'https://novel.test/book/101/toc',
          body: '''
            <html><body>
              <ul id="chapters">
                <li><a href="/ch/1.html">第 1 章 科学边界</a></li>
                <li><a href="/ch/2.html">第 2 章 台球桌</a></li>
              </ul>
            </body></html>
          ''',
        ),
        'https://novel.test/ch/1.html': const NetworkResponse(
          statusCode: 200,
          finalUrl: 'https://novel.test/ch/1.html',
          body: '''
            <html><body>
              <div id="content">
                <p>第一段正文内容。</p>
                <p>广告：请记住本站域名！</p>
                <p>第二段正文内容。</p>
              </div>
            </body></html>
          ''',
        ),
      });

      final source = BookSource.parseListFromJson('''
        {
          "bookSourceUrl": "https://novel.test",
          "bookSourceName": "HTML 测试站",
          "searchUrl": "/search?q={{key}}&page={{page}}",
          "ruleSearch": {
            "bookList": "class.book-item",
            "name": "class.title.0@text",
            "author": "class.author.0@text##作者：##",
            "bookUrl": "class.title.0@href",
            "coverUrl": "tag.img.0@src"
          },
          "ruleBookInfo": {
            "name": "id.book-title@text",
            "author": "class.book-author@text",
            "tocUrl": "id.toc-link@href"
          },
          "ruleToc": {
            "chapterList": "#chapters li a",
            "chapterName": "text",
            "chapterUrl": "href"
          },
          "ruleContent": {
            "content": "id.content@html",
            "replaceRegex": "##广告：[^\\n]+##"
          }
        }
      ''').first;

      final executor = LocalRuleExecutor(httpClient: http);

      final searchItems = await executor.search(source, '三体');
      expect(searchItems, hasLength(1));
      expect(searchItems.first.title, '三体全集');
      expect(searchItems.first.author, '刘慈欣');
      expect(searchItems.first.bookUrl, 'https://novel.test/book/101.html');
      expect(searchItems.first.coverUrl, 'https://novel.test/covers/101.jpg');

      final book = await executor.getBookInfo(
        source,
        searchItems.first.bookUrl,
      );
      expect(book.title, '三体全集');
      expect(book.originUrl, 'https://novel.test/book/101/toc');

      final chapters = await executor.getChapterList(source, book);
      expect(chapters, hasLength(2));
      expect(chapters[0].title, '第 1 章 科学边界');
      expect(chapters[0].url, 'https://novel.test/ch/1.html');

      final content = await executor.getContent(source, book, chapters[0]);
      expect(content, contains('第一段正文内容。'));
      expect(content, contains('第二段正文内容。'));
      expect(content, isNot(contains('广告：')));
    });
  });

  group('LocalRuleExecutor JSONPath & JS fallback', () {
    test('parses JSON API book source end to end', () async {
      final http = _MockHttpClient(<String, NetworkResponse>{
        'https://api.test/search?key=Dune': NetworkResponse(
          statusCode: 200,
          finalUrl: 'https://api.test/search?key=Dune',
          body: jsonEncode(<String, Object?>{
            'data': <Map<String, Object?>>[
              <String, Object?>{
                'title': '沙丘',
                'author': '赫伯特',
                'url': 'https://api.test/book/9',
              },
            ],
          }),
        ),
        'https://api.test/book/9': NetworkResponse(
          statusCode: 200,
          finalUrl: 'https://api.test/book/9',
          body: jsonEncode(<String, Object?>{
            'name': '沙丘',
            'author': '赫伯特',
            'chapters': <Map<String, Object?>>[
              <String, Object?>{
                'name': '序言',
                'url': 'https://api.test/ch/9/1',
              },
            ],
          }),
        ),
        'https://api.test/ch/9/1': NetworkResponse(
          statusCode: 200,
          finalUrl: 'https://api.test/ch/9/1',
          body: jsonEncode(<String, Object?>{
            'text': '厄拉科斯是一颗沙漠行星。',
          }),
        ),
      });

      final source = BookSource.parseListFromJson('''
        {
          "bookSourceUrl": "https://api.test",
          "bookSourceName": "JSON 书源",
          "searchUrl": "https://api.test/search?key={{key}}",
          "ruleSearch": {
            "bookList": "\$.data[*]",
            "name": "\$.title",
            "author": "\$.author",
            "bookUrl": "\$.url"
          },
          "ruleBookInfo": {
            "name": "\$.name",
            "author": "\$.author"
          },
          "ruleToc": {
            "chapterList": "\$.chapters[*]",
            "chapterName": "\$.name",
            "chapterUrl": "\$.url"
          },
          "ruleContent": {
            "content": "\$.text"
          }
        }
      ''').first;

      final executor = LocalRuleExecutor(httpClient: http);
      final search = await executor.search(source, 'Dune');
      expect(search.single.title, '沙丘');

      final info = await executor.getBookInfo(source, search.single.bookUrl);
      final chapters = await executor.getChapterList(source, info);
      expect(chapters.single.title, '序言');

      final content = await executor.getContent(source, info, chapters.single);
      expect(content, '厄拉科斯是一颗沙漠行星。');
    });

    test('JVM-only rules trigger UnsupportedRuleException and fall back to remote proxy',
        () async {
      final source = BookSource.parseListFromJson('''
        {
          "bookSourceUrl": "https://js.test",
          "bookSourceName": "JVM 加密书源",
          "searchUrl": "https://js.test/s@js:Packages.java.lang.System.currentTimeMillis()",
          "ruleSearch": {
            "bookList": ".item",
            "name": "a@text",
            "bookUrl": "a@href"
          }
        }
      ''').first;

      final router = SourceExecutorRouter(
        localExecutor: LocalRuleExecutor(
          httpClient: _MockHttpClient(const <String, NetworkResponse>{}),
        ),
        remoteExecutor: _FakeRemoteExecutor(),
        isRemoteAvailable: true,
      );

      final result = await router.search(source, '沙丘');
      expect(result.origin, RuleExecutionOrigin.remoteProxy);
      expect(result.data.single.title, '沙丘 (Proxy)');
    });

    test('ReplaceRuleEngine purifies text by regex and plain text', () {
      const engine = ReplaceRuleEngine();
      const raw = '正文第一句。\n本章完，求收藏。\n正文第二句。';
      final cleaned = engine.apply(
        raw,
        const <ReplaceRule>[
          ReplaceRule(
            id: 'r1',
            name: '去求收藏',
            pattern: r'本章完[^\n]*\n?',
            isRegex: true,
          ),
          ReplaceRule(
            id: 'r2',
            name: '停用规则',
            pattern: '正文',
            replacement: '跳过',
            isRegex: false,
            enabled: false,
          ),
        ],
      );

      expect(cleaned, '正文第一句。\n正文第二句。');
    });

    test('parses GBK POST searchUrl body templates and simple XPath selectors',
        () async {
      final request = LegadoRuleAnalyzer.parseRequestUrl(
        'https://gbk.test/search.php,{"method":"POST","charset":"gbk","body":"searchkey={{key}}&page={{page}}"}',
        baseUrl: 'https://gbk.test',
        keyword: '三体',
        page: 2,
      );
      expect(request.method, 'POST');
      expect(request.charset, 'gbk');
      expect(request.url, 'https://gbk.test/search.php');
      expect(request.body, 'searchkey=%C8%FD%CC%E5&page=2');

      final source = BookSource.parseListFromJson('''
        {
          "bookSourceUrl": "https://xpath.test",
          "bookSourceName": "XPath书源",
          "searchUrl": "https://xpath.test/search.php,{\\"method\\":\\"POST\\",\\"charset\\":\\"gbk\\",\\"body\\":\\"k={{key}}\\"}",
          "ruleSearch": {
            "bookList": "//div[@class=\\"book-item\\"]",
            "name": "./a[1]/text()",
            "author": "./span[@class=\\"author\\"]/text()",
            "bookUrl": "./a[1]/@href"
          }
        }
      ''').first;

      final http = _MockHttpClient(<String, NetworkResponse>{
        'https://xpath.test/search.php': const NetworkResponse(
          statusCode: 200,
          finalUrl: 'https://xpath.test/search.php',
          body: '''
            <html><body>
              <div class="book-item">
                <a href="/book/99.html">三体全集</a>
                <a href="/book/99/alt">备用</a>
                <span class="author">刘慈欣</span>
              </div>
            </body></html>
          ''',
        ),
      });

      final executor = LocalRuleExecutor(httpClient: http);
      final items = await executor.search(source, '三体');
      expect(items, hasLength(1));
      expect(items.single.title, '三体全集');
      expect(items.single.author, '刘慈欣');
      expect(items.single.bookUrl, 'https://xpath.test/book/99.html');
      expect(http.requests.single.body, 'k=%C8%FD%CC%E5');

      expect(
        () => LegadoRuleAnalyzer.selectElements(
          '<div class="a">hi</div>',
          '//div[contains(@class,"a")]',
        ),
        throwsA(isA<UnsupportedRuleException>()),
      );
    });

    test('explore merges ruleExplore with ruleSearch fallback and populates intro/kind',
        () async {
      final source = BookSource.parseListFromJson('''
        {
          "bookSourceUrl": "https://explore.test",
          "bookSourceName": "发现合并源",
          "exploreUrl": "排行榜::/rank?page={{page}}",
          "ruleSearch": {
            "bookList": ".card",
            "name": "a@text",
            "bookUrl": "a@href"
          },
          "ruleExplore": {
            "author": ".author@text",
            "kind": ".tag@text"
          },
          "ruleBookInfo": {
            "intro": ".intro@text",
            "kind": ".tag@text",
            "tocUrl": "a.toc@href"
          }
        }
      ''').first;

      final http = _MockHttpClient(<String, NetworkResponse>{
        'https://explore.test/rank?page=1': const NetworkResponse(
          statusCode: 200,
          finalUrl: 'https://explore.test/rank?page=1',
          body: '''
            <html><body>
              <div class="card">
                <a href="/book/88">我不是戏神</a>
                <span class="author">三九音域</span>
                <span class="tag">已完结</span>
              </div>
            </body></html>
          ''',
        ),
        'https://explore.test/book/88': const NetworkResponse(
          statusCode: 200,
          finalUrl: 'https://explore.test/book/88',
          body: '''
            <html><body>
              <span class="tag">都市高武</span>
              <p class="intro">赤色流星划破夜空。</p>
              <a class="toc" href="/book/88/chapters">目录</a>
            </body></html>
          ''',
        ),
      });

      final executor = LocalRuleExecutor(httpClient: http);
      final kinds = BookSource.parseExploreKinds(source.exploreUrl);
      final items = await executor.explore(source, kinds.single.url!);
      expect(items.single.title, '我不是戏神');
      expect(items.single.author, '三九音域');
      expect(items.single.kind, '已完结');

      final info = await executor.getBookInfo(source, items.single.bookUrl);
      expect(info.intro, '赤色流星划破夜空。');
      expect(info.kind, '都市高武');
      expect(info.sourceUrl, 'https://explore.test');
      expect(info.tocUrl, 'https://explore.test/book/88/chapters');
    });

    test('executes @js:, <js>, java.md5Encode, java.ajax and SourceDebugger locally',
        () async {
      final source = BookSource.parseListFromJson('''
        {
          "bookSourceUrl": "https://js-local.test",
          "bookSourceName": "本地 JS 书源",
          "searchUrl": "@js:'https://js-local.test/api?k=' + java.encodeURI(key) + '&sig=' + java.md5Encode16(key)",
          "exploreUrl": "<js>var list = [{title:'热门榜', url:'https://js-local.test/rank?p={{page}}'}]; JSON.stringify(list);</js>",
          "ruleSearch": {
            "bookList": "<js>var obj = JSON.parse(result); obj.items;</js>",
            "name": "@js:result.name.trim()",
            "author": "@js:result.author",
            "bookUrl": "@js:'https://js-local.test/book/' + result.id"
          },
          "ruleBookInfo": {
            "name": "@js:JSON.parse(result).title",
            "author": "@js:JSON.parse(result).author",
            "intro": "@js:JSON.parse(result).intro",
            "tocUrl": "@js:'https://js-local.test/toc/' + JSON.parse(result).id"
          },
          "ruleToc": {
            "chapterList": "@js:JSON.parse(result).chapters",
            "chapterName": "@js:result.title",
            "chapterUrl": "@js:'https://js-local.test/ch/' + result.cid"
          },
          "ruleContent": {
            "content": "<js>var extra = java.ajax('https://js-local.test/extra'); java.log('fetched-extra'); JSON.parse(result).body + extra;</js>"
          }
        }
      ''').first;

      const keyWord = '三体';
      final expectedSig = RegExp(r'^[0-9a-f]{16}$');
      final http = _MockHttpClient(<String, NetworkResponse>{
        'https://js-local.test/extra': const NetworkResponse(
          statusCode: 200,
          finalUrl: 'https://js-local.test/extra',
          body: '（附加尾注）',
        ),
      });

      final executor = LocalRuleExecutor(
        httpClient: _DynamicJsMockClient(
          base: http,
          sigMatcher: expectedSig,
        ),
      );

      final kinds = await executor.resolveExploreKinds(source);
      expect(kinds.single.title, '热门榜');
      expect(kinds.single.url, 'https://js-local.test/rank?p={{page}}');

      final searchResults = await executor.search(source, keyWord);
      expect(searchResults.single.title, 'JS 解析书目');
      expect(searchResults.single.bookUrl, 'https://js-local.test/book/42');

      final events = <SourceDebugEvent>[];
      final debugger = SourceDebugger(
        httpClient: _DynamicJsMockClient(base: http, sigMatcher: expectedSig),
      );
      await debugger.debug(source, keyWord, onEvent: events.add);
      expect(events.any((e) => e.message.contains('[java.log] fetched-extra')), isTrue);
      expect(events.any((e) => e.message.contains('调试流程全部通过')), isTrue);
      expect(events.any((e) => e.isError), isFalse);
    });

    test('handles nested return in <js>, java.getElements Jsoup chain & || inside JS',
        () async {
      final source = BookSource.parseListFromJson(r'''
        {
          "bookSourceUrl": "https://xchina.mock",
          "bookSourceName": "小黄书测试",
          "exploreUrl": "<js>\nvar d = {};\ntry { d = JSON.parse(source.getVariable() || '{}') || {}; } catch(e){ d = {}; }\nvar t = String(d.searchType || '');\nfunction want(x){ return !t || t === x; }\nvar out = [];\nfunction add(title, url){ out.push({ title: title, url: url }); }\nfunction head(title){ out.push({ title: title, url: '' }); }\nif (want('小说')) {\n  head('📕 小说分类');\n  add('🔥 最新', 'https://xchina.mock/fictions/new/{{page}}');\n}\nJSON.stringify(out)\n</js>",
          "ruleExplore": {
            "bookList": "<js>\nvar b = String(baseUrl || '');\njava.getElements('@css:main > div.grid > a');\n</js>",
            "name": "<js>\nvar n = String(result.select('span.line-clamp-1').text() || '');\nif (!n) n = String(result.attr('title') || '');\nresult = String(n || '').replace(/\\s+/g, ' ').trim();\n</js>",
            "author": "<js>\nvar d = result.select('div.meta > span');\nvar a = d.size() > 0 ? String(d.get(0).text()).trim() : '';\nresult = String(a || '').trim();\n</js>",
            "bookUrl": "<js>\nvar b = String(baseUrl || '');\nvar u = String(result.attr('href') || '');\nif (u && u.indexOf('http') !== 0) u = 'https://xchina.mock' + u;\nresult = u;\n</js>",
            "kind": "<js>\nvar pills = result.select('span.cover-pill');\nvar k = [];\nfor (var i = 0; i < pills.size(); i++) k.push(String(pills.get(i).text()).trim());\nresult = k.join(',');\n</js>"
          }
        }
      ''').first;

      final http = _MockHttpClient(<String, NetworkResponse>{
        'https://xchina.mock/fictions/new/1': const NetworkResponse(
          statusCode: 200,
          finalUrl: 'https://xchina.mock/fictions/new/1',
          body: '''
            <html><body><main><div class="grid">
              <a href="/fiction/101">
                <span class="cover-pill">长篇</span>
                <span class="cover-pill">已完结</span>
                <span class="line-clamp-1">星海漫游指南</span>
                <div class="meta"><span>银河写手</span></div>
              </a>
            </div></main></body></html>
          ''',
        ),
      });

      final executor = LocalRuleExecutor(httpClient: http);
      final kinds = await executor.resolveExploreKinds(source);
      expect(kinds, hasLength(2));
      expect(kinds[0].title, '📕 小说分类');
      expect(kinds[0].hasUrl, isFalse);
      expect(kinds[1].title, '🔥 最新');

      final items = await executor.explore(source, kinds[1].url!);
      expect(items, hasLength(1));
      expect(items.single.title, '星海漫游指南');
      expect(items.single.author, '银河写手');
      expect(items.single.kind, '长篇,已完结');
      expect(items.single.bookUrl, 'https://xchina.mock/fiction/101');
    });

    test('handles ArrayList, jsLib, @js header, org.jsoup.Jsoup.parse & BookInfo.init',
        () async {
      final source = BookSource.parseListFromJson(r'''
        {
          "bookSourceUrl": "https://asw.mock",
          "bookSourceName": "爱丽丝模型源",
          "jsLib": "function ASW_ul(sv) { return 'https://asw.mock'; } function ASW_D(bk) { try { return JSON.parse(String(bk.getVariable('ASW') || '{}')); } catch (e) { return {}; } }",
          "header": "@js:var h={'User-Agent':'TestAgent/1.0','X-Src':'asw'};JSON.stringify(h);",
          "exploreUrl": "@js:\nvar ul = ASW_ul(source);\nvar out = [];\nfunction push(t,u){ out.push({title:String(t),url:u?String(u):''}); }\npush('当前站源: asw.mock', '');\npush('未登录提示', '');\ntry {\n  var cj = JSON.parse(String(java.ajax(ul + '/api/cats')));\n  push('分类', '');\n  for (var i=0;i<cj.data.length;i++){ push(cj.data[i].name, ul + '/api/books?cat=' + cj.data[i].id + '&page={{page}}'); }\n} catch(e) { java.log('err:' + e); }\nJSON.stringify(out);",
          "ruleExplore": {
            "bookList": "@js:\nvar out = new Packages.java.util.ArrayList();\nvar j = JSON.parse(String(result));\nfor (var i = 0; i < j.items.length; i++) {\n  var it = j.items[i];\n  out.add(JSON.stringify({n: it.title, a: it.author, u: 'https://asw.mock/books/id/' + it.id}));\n}\nout;",
            "name": "$.n",
            "author": "$.a",
            "bookUrl": "$.u"
          },
          "ruleBookInfo": {
            "init": "<js>\nvar ul = ASW_ul(source);\nfunction ASW_get(u) { try { return JSON.parse(String(java.ajax(u))).data; } catch(e) { return null; }\n}\nvar d = ASW_get(ul + '/api/book/7');\nif (d) { book.putVariable('ASW', JSON.stringify(d)); book.putVariable('ASWID', String(d.id)); }\n</js>",
            "name": "@js:var d = ASW_D(book); d.title ? String(d.title) : '';",
            "author": "@js:var d = ASW_D(book); String(d.pen_name || d.author_name || '');",
            "tocUrl": "@js:ASW_ul(source) + '/api/book/' + book.getVariable('ASWID') + '/chapters';"
          },
          "ruleSearch": {
            "bookList": "@js:\nvar r = org.jsoup.Jsoup.parse(String(src));\nvar out = new Packages.java.util.ArrayList();\nvar ls = r.select('ul.res li a');\nfor (var i=0;i<ls.size();i++) out.add(JSON.stringify({n: ls.get(i).text(), u: ls.get(i).attr('href')}));\nout;",
            "name": "$.n",
            "bookUrl": "$.u"
          }
        }
      ''').first;

      final http = _MockHttpClient(<String, NetworkResponse>{
        'https://asw.mock/api/cats': const NetworkResponse(
          statusCode: 200,
          finalUrl: 'https://asw.mock/api/cats',
          body: '{"data":[{"id":5,"name":"校园"}]}',
        ),
        'https://asw.mock/api/books?cat=5&page=1': const NetworkResponse(
          statusCode: 200,
          finalUrl: 'https://asw.mock/api/books?cat=5&page=1',
          body: '{"items":[{"id":7,"title":"微风来信","author":"浅草"}]}',
        ),
        'https://asw.mock/books/id/7': const NetworkResponse(
          statusCode: 200,
          finalUrl: 'https://asw.mock/books/id/7',
          body: '{}',
        ),
        'https://asw.mock/api/book/7': const NetworkResponse(
          statusCode: 200,
          finalUrl: 'https://asw.mock/api/book/7',
          body: '{"data":{"id":7,"title":"微风来信（详情）","pen_name":"浅草笔名"}}',
        ),
      });

      final executor = LocalRuleExecutor(httpClient: http);
      final kinds = await executor.resolveExploreKinds(source);
      expect(kinds.map((k) => k.title).toList(), <String>[
        '当前站源: asw.mock',
        '未登录提示',
        '分类',
        '校园',
      ]);

      final items = await executor.explore(source, kinds.last.url!);
      expect(items.single.title, '微风来信');
      expect(items.single.author, '浅草');
      expect(http.requests.last.headers['X-Src'], 'asw');

      final info = await executor.getBookInfo(source, items.single.bookUrl);
      expect(info.title, '微风来信（详情）');
      expect(info.author, '浅草笔名');
      expect(info.tocUrl, 'https://asw.mock/api/book/7/chapters');
    });

    test('explore surfaces clear errors on HTTP 403 and Verify Yourself challenge pages',
        () async {
      final source = BookSource.parseListFromJson('''
        {
          "bookSourceUrl": "https://blocked.test",
          "bookSourceName": "拦截站",
          "exploreUrl": "默认::/list",
          "ruleExplore": {
            "bookList": ".item",
            "name": "a@text",
            "bookUrl": "a@href"
          }
        }
      ''').first;

      final http403 = _MockHttpClient(<String, NetworkResponse>{
        'https://blocked.test/list': const NetworkResponse(
          statusCode: 403,
          body: 'Cloudflare 403 Forbidden',
        ),
      });
      await expectLater(
        () => LocalRuleExecutor(httpClient: http403).explore(source, '/list'),
        throwsA(predicate<Object>((e) => e.toString().contains('HTTP 403'))),
      );

      final httpChallenge = _MockHttpClient(<String, NetworkResponse>{
        'https://blocked.test/list': const NetworkResponse(
          statusCode: 200,
          body: '<html><head><title>Verify Yourself</title></head><body></body></html>',
        ),
      });
      await expectLater(
        () => LocalRuleExecutor(httpClient: httpChallenge).explore(source, '/list'),
        throwsA(predicate<Object>((e) => e.toString().contains('人机验证'))),
      );
    });

    test('throws AntiBotChallengeException on Cloudflare 403 & supports WebView/QYSG bridges',
        () async {
      final doubleEncoded = jsonEncode(
        jsonEncode(<String, String>{'Referer': 'https://qysg.test'}),
      );
      expect(
        QysgBridgeHelpers.unwrapHeadersJson(doubleEncoded)['Referer'],
        'https://qysg.test',
      );
      expect(
        QysgBridgeHelpers.stripQysgUrlOptions(
          "http2://img.test/a.png,{'headers':{'a':'b'}}",
        ),
        'https://img.test/a.png',
      );
      expect(QysgBridgeHelpers.utf8ToGbkUrlEncoded('测试'), '%B2%E2%CA%D4');
      expect(
        QysgBridgeHelpers.isAntiBotChallenge(
          statusCode: 403,
          headers: const <String, String>{
            'server': 'cloudflare',
            'cf-mitigated': 'challenge',
          },
          body: '<html>Just a moment...</html>',
        ),
        isTrue,
      );

      final qysgSource = BookSource.parseSources('''
<!DOCTYPE html>
<html>
<head><title>测试轻悦</title></head>
<script>
  var baseurl = "https://qysg.test";
  async function search(k, p) { return "[]"; }
  async function getfinds() { return "[]"; }
</script>
</html>
''').single;

      final kinds = QysgResultMapper.parseExploreKinds(
        jsonEncode(<Map<String, Object?>>[
          <String, Object?>{'title': '榜单', 'url': '/top', 'type': 0},
          <String, Object?>{'title': '官网验证', 'url': '/login', 'type': 1},
        ]),
      );
      expect(kinds, hasLength(2));
      expect(kinds[1].isWebView, isTrue);

      final books = QysgResultMapper.parseBookList(
        jsonEncode(<Map<String, Object?>>[
          <String, Object?>{
            'name': '轻悦测试书',
            'author': '轻悦作者',
            'bookUrl': '/book/1',
            'coverUrl': "/cover/1.jpg,{'headers':{'Referer':'https://qysg.test'}}",
          },
        ]),
        qysgSource,
      );
      expect(books.single.bookUrl, '/book/1');
      expect(books.single.coverUrl, 'https://qysg.test/cover/1.jpg');

      final parsedInfo = QysgResultMapper.parseBookInfo(
        jsonEncode(<String, Object?>{
          'name': '轻悦测试书',
          'author': '轻悦作者',
          'intro': '@html:<p>第一段</p><p>第二段</p>',
          'type': 0,
        }),
        qysgSource,
        'https://qysg.test/book/1',
      );
      expect(parsedInfo.intro, '第一段\n\n第二段');

      final content = QysgResultMapper.parseContent(
        '正文首行<img src="dp:2,{\'js\':\'noop\'}" /><br><img src="/img/1.png,{\'headers\':{\'a\':\'b\'}}" />',
        qysgSource,
      );
      expect(content, contains('[IMG:https://qysg.test/img/1.png]'));
      expect(content, isNot(contains('dp:2')));

      final cfHttp = _MockHttpClient(<String, NetworkResponse>{
        'https://cf.test/explore': const NetworkResponse(
          statusCode: 403,
          finalUrl: 'https://cf.test/explore',
          headers: <String, String>{
            'server': 'cloudflare',
            'cf-mitigated': 'challenge',
          },
          body: '<html><title>Just a moment...</title></html>',
        ),
      });
      final cfSource = BookSource.parseListFromJson('''
        {
          "bookSourceUrl": "https://cf.test",
          "bookSourceName": "CF站点",
          "exploreUrl": "默认::/explore",
          "ruleExplore": {"bookList": ".b", "name": "a@text", "bookUrl": "a@href"}
        }
      ''').first;
      await expectLater(
        () => LocalRuleExecutor(httpClient: cfHttp).explore(cfSource, '/explore'),
        throwsA(isA<AntiBotChallengeException>()),
      );

      final fakeBridge = _FakeWebViewBridge(
        headlessHtml: '<div class="b"><a href="/1">WebView抓书</a></div>',
        interactiveHtml: '<html>Verified OK</html>',
      );
      final wvSource = BookSource.parseListFromJson('''
        {
          "bookSourceUrl": "https://wv.test",
          "bookSourceName": "WV站点",
          "exploreUrl": "默认::/wv,{\\"webView\\":true}",
          "ruleExplore": {"bookList": ".b", "name": "a@text", "bookUrl": "a@href"}
        }
      ''').first;
      final wvExecutor = LocalRuleExecutor(
        httpClient: cfHttp,
        webViewBridge: fakeBridge,
        qysgExecutor: _FakeQysgExecutor(),
      );
      final wvBooks = await wvExecutor.explore(wvSource, '/wv,{"webView":true}');
      expect(wvBooks.single.title, 'WebView抓书');
      expect(fakeBridge.lastFetchedUrl, 'https://wv.test/wv');

      final qysgResolved = await wvExecutor.resolveExploreKinds(qysgSource);
      expect(qysgResolved.single.title, '轻悦发现');
      final qysgSearched = await wvExecutor.search(qysgSource, '测试');
      expect(qysgSearched.single.title, '轻悦委托书');

      final runtime = LegadoJsRuntime(
        httpClient: cfHttp,
        webViewBridge: fakeBridge,
      );
      final jsOut = await runtime.evaluateRuleChain(
        rule: '@js:java.webView("", "https://wv.test/p", "")',
        initialInput: '',
        source: wvSource,
        baseUrl: 'https://wv.test',
      );
      expect(jsOut.toString(), contains('WebView抓书'));
    });

    test('strict AntiBot detection avoids false-positive 403/prose & supports @put/@get, ###, @@, &&/%%, reverse/next TOC/Content, login actions, verified fallback, and QYSG IDs', () async {
      // 1. Strict AntiBot detection vs normal 403 / 404 / prose mentioning Cloudflare
      expect(
        QysgBridgeHelpers.isAntiBotChallenge(
          statusCode: 403,
          headers: const <String, String>{'cf-mitigated': 'challenge'},
          body: '<html><title>Just a moment...</title></html>',
        ),
        isTrue,
      );
      expect(
        QysgBridgeHelpers.isAntiBotChallenge(
          statusCode: 503,
          headers: const <String, String>{'server': 'cloudflare'},
          body:
              '<html><body><div id="cf-browser-verification">Checking your browser</div></body></html>',
        ),
        isTrue,
      );
      expect(
        QysgBridgeHelpers.isAntiBotChallenge(
          statusCode: 403,
          headers: const <String, String>{'server': 'nginx'},
          body: '<html><title>403 Forbidden</title><body>Access Denied</body></html>',
        ),
        isFalse,
      );
      expect(
        QysgBridgeHelpers.isAntiBotChallenge(
          statusCode: 404,
          headers: const <String, String>{'server': 'cloudflare'},
          body: '<html><title>404 Not Found</title></html>',
        ),
        isFalse,
      );
      expect(
        QysgBridgeHelpers.isAntiBotChallenge(
          statusCode: 200,
          headers: const <String, String>{'server': 'cloudflare'},
          body: '<div id="content"><p>${'今天小说里讨论了 Cloudflare Turnstile challenge 架构设计。' * 20}</p></div>',
        ),
        isFalse,
      );

      // 2. @put/@get/{{...}}, ##...### first-match, @@, &&/%%, - reverse TOC + nextTocUrl + nextContentUrl
      expect(
        LegadoRuleAnalyzer.selectString(
          '<div class="txt">no digits here</div>',
          r'.txt@text##(\d+)##第$1章###',
        ),
        '',
      );
      expect(
        LegadoRuleAnalyzer.selectString(
          '<div class="txt">前缀 88 尾巴</div>',
          r'.txt@text##^\D+##章节:##$',
        ),
        contains('章节:88'),
      );
      expect(
        LegadoRuleAnalyzer.selectString(
          '<div class="txt">abc 45 def 67</div>',
          r'.txt@text##(\d+)##第$1章###',
        ),
        '第45章',
      );

      final dynamicHttp = _CallbackMockHttpClient((request) async {
        switch (request.url) {
          case 'https://norm.test/book/77':
            return const NetworkResponse(
              statusCode: 200,
              finalUrl: 'https://norm.test/book/77',
              body: '''
                <div class="meta">
                  <h1 class="name">正常书源全链路测试</h1>
                  <span class="author">正常作者</span>
                  <span class="kind">玄幻</span>
                  <div class="intro"><p>简介内容，包含 token 信息</p></div>
                  <a class="toc" href="/toc/77?p=1">目录</a>
                </div>
              ''',
            );
          case 'https://norm.test/toc/77?p=1':
            return const NetworkResponse(
              statusCode: 200,
              finalUrl: 'https://norm.test/toc/77?p=1',
              body: '''
                <ul class="chapters">
                  <li><a href="/ch/4">第四章</a></li>
                  <li><a href="/ch/3">第三章</a></li>
                </ul>
                <a class="next-toc" href="/toc/77?p=2">下一页</a>
              ''',
            );
          case 'https://norm.test/toc/77?p=2':
            return const NetworkResponse(
              statusCode: 200,
              finalUrl: 'https://norm.test/toc/77?p=2',
              body: '''
                <ul class="chapters">
                  <li><a href="/ch/2">第二章</a></li>
                  <li><a href="/ch/1">第一章</a></li>
                </ul>
              ''',
            );
          case 'https://norm.test/ch/1':
            return const NetworkResponse(
              statusCode: 200,
              finalUrl: 'https://norm.test/ch/1',
              body: '<div id="c">第一页正文。</div><a class="next-c" href="/ch/1_2">下页</a>',
            );
          case 'https://norm.test/ch/1_2':
            return const NetworkResponse(
              statusCode: 200,
              finalUrl: 'https://norm.test/ch/1_2',
              body: '<div id="c">第二页正文。</div>',
            );
          default:
            return NetworkResponse(statusCode: 404, finalUrl: request.url, body: '');
        }
      });

      final normSource = BookSource.parseListFromJson('''
        {
          "bookSourceUrl": "https://norm.test",
          "bookSourceName": "正常站源",
          "ruleBookInfo": {
            "init": ".meta",
            "name": ".name@text",
            "author": ".author@text",
            "kind": "@put:{k:.kind@text}{{@get:{k}}}&&.author@text",
            "intro": ".intro p@text",
            "tocUrl": ".toc@href"
          },
          "ruleToc": {
            "chapterList": "-.chapters li a",
            "chapterName": "text",
            "chapterUrl": "href",
            "nextTocUrl": ".next-toc@href"
          },
          "ruleContent": {
            "content": "#c@html",
            "nextContentUrl": ".next-c@href"
          }
        }
      ''').single;

      final normExec = LocalRuleExecutor(httpClient: dynamicHttp);
      final info = await normExec.getBookInfo(normSource, 'https://norm.test/book/77');
      expect(info.title, '正常书源全链路测试');
      expect(info.kind, contains('玄幻'));
      expect(info.tocUrl, 'https://norm.test/toc/77?p=1');

      final chapters = await normExec.getChapterList(normSource, info);
      expect(chapters.map((c) => c.title).toList(), <String>['第一章', '第二章', '第三章', '第四章']);
      expect(chapters.first.url, 'https://norm.test/ch/1');

      final content = await normExec.getContent(normSource, info, chapters.first);
      expect(content, contains('第一页正文。'));
      expect(content, contains('第二页正文。'));

      // 3. Dynamic JS loginUi + executeLoginAction (java.startBrowser + source.setVariable)
      String? savedLoginVar;
      final loginBridge = _FakeWebViewBridge(
        headlessHtml: '<div id="verified">ok</div>',
        interactiveHtml: '<html>logged in</html>',
      );
      final loginSource = BookSource.parseListFromJson('''
        {
          "bookSourceUrl": "https://auth.test",
          "bookSourceName": "认证多功能源",
          "loginUrl": "@js:\\nfunction dynLoginUi() {\\n  return JSON.stringify([\\n    {\\"name\\":\\"账号\\",\\"type\\":\\"text\\"},\\n    {\\"name\\":\\"一键认证\\",\\"type\\":\\"button\\",\\"action\\":\\"doAuth()\\"}\\n  ]);\\n}\\nfunction doAuth() {\\n  var u = result['账号'] || '';\\n  source.setVariable(JSON.stringify({user: u, authed: true}));\\n  java.startBrowser('https://auth.test/web', '认证网页');\\n  java.toast('登录成功:' + u);\\n}",
          "loginUi": "@js:dynLoginUi()",
          "exploreUrl": "动态功能::/dyn"
        }
      ''').single;

      final uaStore = HostUserAgentStore();
      final authHttp = _CallbackMockHttpClient((req) async {
        if (req.url == 'https://auth.test/protected') {
          return const NetworkResponse(
            statusCode: 503,
            finalUrl: 'https://auth.test/protected',
            headers: <String, String>{'cf-mitigated': 'challenge'},
            body: '<html><title>Just a moment...</title></html>',
          );
        }
        return NetworkResponse(statusCode: 200, finalUrl: req.url, body: '');
      });
      final authExec = LocalRuleExecutor(
        httpClient: authHttp,
        webViewBridge: loginBridge,
        userAgentStore: uaStore,
      );

      final resolvedUi = await authExec.resolveLoginUi(loginSource);
      expect(resolvedUi.map((e) => e.name).toList(), <String>['账号', '一键认证']);

      final actionRes = await authExec.executeLoginAction(
        loginSource,
        'doAuth()',
        formValues: const <String, String>{'账号': 'alice'},
        onVariableChanged: (v) => savedLoginVar = v,
      );
      expect(actionRes.toasts, contains('登录成功:alice'));
      expect(savedLoginVar, isNotNull);
      expect(jsonDecode(savedLoginVar!), <String, Object?>{'user': 'alice', 'authed': true});

      // 4. Verified host uses headless WebView fallback when static GET hits CF 503
      uaStore.markVerified(Uri.parse('https://auth.test/protected'), 'FakeWebViewUA/1.0');
      final fallbackSource = BookSource.parseListFromJson('''
        {
          "bookSourceUrl": "https://auth.test",
          "bookSourceName": "已验证回退源",
          "ruleContent": {"content": "#verified@text"}
        }
      ''').single;
      final fallbackContent = await authExec.getContent(
        fallbackSource,
        const Book(
          id: 'b1',
          title: 'Book',
          author: 'A',
          mediaType: BookMediaType.text,
          sourceUrl: 'https://auth.test',
        ),
        const BookChapter(
          id: 'c1',
          bookId: 'b1',
          index: 0,
          title: 'C1',
          url: 'https://auth.test/protected',
        ),
      );
      expect(fallbackContent, 'ok');
      expect(loginBridge.lastFetchedUrl, 'https://auth.test/protected');

      // 5. QysgResultMapper preserves numeric/JSON IDs and lastChapter fallback
      const qSource = BookSource(
        url: 'https://qysg-id.test',
        name: 'QYSG ID源',
        qysgHtml: '<html></html>',
      );
      final qBooks = QysgResultMapper.parseBookList(
        jsonEncode(<Map<String, Object?>>[
          <String, Object?>{
            'name': '纯数字ID书',
            'author': '作者',
            'bookUrl': '12345',
            'lastChapter': '第99章',
          },
        ]),
        qSource,
      );
      expect(qBooks.single.bookUrl, '12345');
      expect(qBooks.single.latestChapter, '第99章');
    });

    test('decodes virtual data:;base64 URLs, rewrites escaped template literals & async if/else, isolates loginInfo, and preserves opaque QYSG links', () async {
      // 1. Virtual data:;base64 URL -> hexDecodeToString in init -> $.data Map unwrap
      final encodedPayload = base64Encode(
        utf8.encode(
          jsonEncode(<String, Object?>{
            'data': <String, Object?>{
              'name': '光遇聚合实测书',
              'author': '真实作者',
              'toc_data': <Map<String, Object?>>[
                <String, Object?>{'title': '第一章 起风', 'url': 'https://data-virt.test/ch/1'},
              ],
              'book_info': <String, Object?>{'intro_text': '聚合详情简介'},
            },
          }),
        ),
      );

      final guardedHttp = _CallbackMockHttpClient((req) async {
        if (req.url.startsWith('data:')) {
          fail('data: URL should be decoded locally without HTTP: ${req.url}');
        }
        if (req.url == 'https://data-virt.test/meta') {
          return const NetworkResponse(
            statusCode: 200,
            finalUrl: 'https://data-virt.test/meta',
            body: 'ok',
          );
        }
        if (req.url == 'https://data-virt.test/ch/1') {
          return const NetworkResponse(
            statusCode: 200,
            finalUrl: 'https://data-virt.test/ch/1',
            body: '<div id="c">虚链章节正文</div>',
          );
        }
        if (req.url == 'https://js-env.test/a') {
          return const NetworkResponse(
            statusCode: 200,
            finalUrl: 'https://js-env.test/a',
            body: '<html><div id="ok">OK</div></html>',
          );
        }
        return NetworkResponse(statusCode: 404, finalUrl: req.url, body: '');
      });

      final virtualSource = BookSource.fromLegadoJson(<String, Object?>{
        'bookSourceUrl': '光遇聚合',
        'bookSourceName': '🔅光遇聚合回归',
        'ruleBookInfo': <String, Object?>{
          'init': r'<js>JSON.parse(java.hexDecodeToString(result))</js>$.data',
          'name': 'name',
          'author': 'author',
          'intro': r'''@js:
var info = result.book_info;
if (info) {
  '详情:' + info.intro_text
} else {
  '暂无'
}
''',
          'tocUrl': r'''<js>'data:;base64,' + java.base64Encode(JSON.stringify(result.toc_data))</js>''',
        },
        'ruleToc': <String, Object?>{
          'chapterList': r'''@js:
var meta = java.ajax('https://data-virt.test/meta');
java.put('syncMark', meta);
var list = JSON.parse(java.hexDecodeToString(result));
if (list && list.length > 0) {
  list
} else {
  []
}
''',
          'chapterName': 'title',
          'chapterUrl': 'url',
        },
        'ruleContent': <String, Object?>{
          'title': "@js:java.get('syncMark') + ':' + chapter.title\n",
          'content': '#c@text',
        },
      });

      final exec = LocalRuleExecutor(
        httpClient: guardedHttp,
        webViewBridge: _FakeWebViewBridge(
          headlessHtml: '<html><title>BW</title><body>BrowserBody</body></html>',
          interactiveHtml: 'BrowserBody',
        ),
      );

      final book = await exec.getBookInfo(
        virtualSource,
        'data:;base64,$encodedPayload',
      );
      expect(book.title, '光遇聚合实测书');
      expect(book.author, '真实作者');
      expect(book.intro, '详情:聚合详情简介');

      final chapters = await exec.getChapterList(virtualSource, book);
      expect(chapters, hasLength(1));
      expect(chapters.single.title, '第一章 起风');

      final content = await exec.getContent(
        virtualSource,
        book,
        chapters.single,
      );
      expect(content, contains('虚链章节正文'));

      // 2. jsLib escaped \${...} template literals + async startBrowserAwait + loginInfo/infoMap separation
      final multiFnSource = BookSource.fromLegadoJson(<String, Object?>{
        'bookSourceUrl': 'https://js-env.test',
        'bookSourceName': '模板与环境变量源',
        'variable': '{"line":"v1"}',
        'jsLib': r'''
function renderCfg() {
  let host = 'v1.host';
  return `<script>const url = "\${host}";</script><div>${host}</div>`;
}
function browserTitle() {
  return java.startBrowserAwait('https://js-env.test/a', '标题').body();
}
''',
        'loginUrl': r'''@js:
function dynUi() {
  source.putLoginInfo(JSON.stringify({email: 'u@test.com'}));
  return JSON.stringify([{name: '测试', type: 'button', action: 'checkEnv()'}]);
}
function checkEnv() {
  var html = renderCfg();
  var b = browserTitle();
  source.setVariable('{"line":"v2"}');
  java.toast(html + '|' + infoMap['email'] + '|' + source.bookSourceName + '|' + source.getLoginInfo() + '|' + source.getVariable() + '|' + b);
}
''',
        'loginUi': '@js:dynUi()',
      });

      String? updatedVar;
      final ui = await exec.resolveLoginUi(multiFnSource);
      expect(ui.single.name, '测试');

      final actionRes = await exec.executeLoginAction(
        multiFnSource,
        'checkEnv()',
        onVariableChanged: (String v) => updatedVar = v,
      );
      expect(updatedVar, '{"line":"v2"}');
      expect(
        actionRes.toasts.single,
        contains(r'<script>const url = "${host}";</script><div>v1.host</div>'),
      );
      expect(
        actionRes.toasts.single,
        contains('|u@test.com|模板与环境变量源|{"email":"u@test.com"}|{"line":"v2"}|BrowserBody'),
      );

      // 3. QysgResultMapper opaque path/JSON preservation & htmlToText <style>/<script> stripping
      const qSource = BookSource(
        url: 'https://vip.qingtian618.com#光遇聚合',
        name: '光遇聚合',
        qysgHtml: '<html></html>',
      );
      final mappedBooks = QysgResultMapper.parseBookList(
        jsonEncode(<Map<String, Object?>>[
          <String, Object?>{
            'name': '聚合小说',
            'author': '作者A',
            'bookUrl': '/detail?book_id=99&from=list',
            'coverUrl': '//cdn.qingtian618.com/c.jpg',
          },
        ]),
        qSource,
      );
      expect(mappedBooks.single.bookUrl, '/detail?book_id=99&from=list');
      expect(mappedBooks.single.coverUrl, 'https://cdn.qingtian618.com/c.jpg');

      final mappedInfo = QysgResultMapper.parseBookInfo(
        jsonEncode(<String, Object?>{
          'name': '聚合小说',
          'tocUrl': '{"bid":99}',
          'intro': '@html:<style>.red{color:red}</style><script>bad()</script><p>真实简介</p>',
        }),
        qSource,
        '/detail?book_id=99&from=list',
      );
      expect(mappedInfo.tocUrl, '{"bid":99}');
      expect(mappedInfo.intro, isNot(contains('color:red')));
      expect(mappedInfo.intro, isNot(contains('bad()')));
      expect(mappedInfo.intro, contains('真实简介'));

      final mappedChapters = QysgResultMapper.parseChapters(
        jsonEncode(<Map<String, Object?>>[
          <String, Object?>{'name': '第一章', 'chapterId': '{"bid":99,"cid":1}'},
        ]),
        'b-99',
        baseUrl: 'https://vip.qingtian618.com',
      );
      expect(mappedChapters.single.url, '{"bid":99,"cid":1}');
    });
  });
}

class _CallbackMockHttpClient implements HttpClientPort {
  _CallbackMockHttpClient(this._handler);

  final Future<NetworkResponse> Function(NetworkRequest request) _handler;

  @override
  Future<NetworkResponse> send(NetworkRequest request) => _handler(request);
}

class _DynamicJsMockClient implements HttpClientPort {
  _DynamicJsMockClient({
    required this.base,
    required this.sigMatcher,
  });

  final _MockHttpClient base;
  final RegExp sigMatcher;

  @override
  Future<NetworkResponse> send(NetworkRequest request) async {
    if (request.url.startsWith('https://js-local.test/api?')) {
      final uri = Uri.parse(request.url);
      final sig = uri.queryParameters['sig'] ?? '';
      assert(sigMatcher.hasMatch(sig));
      return NetworkResponse(
        statusCode: 200,
        finalUrl: request.url,
        body: jsonEncode(<String, Object?>{
          'items': <Map<String, Object?>>[
            <String, Object?>{
              'id': 42,
              'name': '  JS 解析书目  ',
              'author': '脚本作者',
            },
          ],
        }),
      );
    }
    if (request.url == 'https://js-local.test/book/42') {
      return NetworkResponse(
        statusCode: 200,
        finalUrl: request.url,
        body: jsonEncode(<String, Object?>{
          'id': 42,
          'title': 'JS 解析书目',
          'author': '脚本作者',
          'intro': '纯 Dart JS 引擎实测简介。',
        }),
      );
    }
    if (request.url == 'https://js-local.test/toc/42') {
      return NetworkResponse(
        statusCode: 200,
        finalUrl: request.url,
        body: jsonEncode(<String, Object?>{
          'chapters': <Map<String, Object?>>[
            <String, Object?>{'cid': 1001, 'title': '第一章 脚本觉醒'},
          ],
        }),
      );
    }
    if (request.url == 'https://js-local.test/ch/1001') {
      return NetworkResponse(
        statusCode: 200,
        finalUrl: request.url,
        body: jsonEncode(<String, Object?>{
          'body': '这是正文内容',
        }),
      );
    }
    return base.send(request);
  }
}

class _FakeWebViewBridge implements WebViewBridgePort {
  _FakeWebViewBridge({
    required this.headlessHtml,
    required this.interactiveHtml,
  });

  final String headlessHtml;
  final String interactiveHtml;
  String lastFetchedUrl = '';

  @override
  Future<String> getDefaultUserAgent() async => 'FakeWebViewUA/1.0';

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
    lastFetchedUrl = url;
    return WebViewFetchResult(html: headlessHtml, finalUrl: url);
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
    return InteractiveBrowserResult(
      html: interactiveHtml,
      finalUrl: url,
      completed: true,
    );
  }
}

class _FakeQysgExecutor implements QysgSourceExecutorPort {
  @override
  Future<List<ExploreKind>> getFinds(BookSource source) async =>
      const <ExploreKind>[ExploreKind(title: '轻悦发现', url: '/qfind')];

  @override
  Future<List<SearchResultItem>> find(
    BookSource source,
    String url, {
    int page = 1,
  }) async =>
      <SearchResultItem>[
        SearchResultItem(
          title: '轻悦委托书',
          author: '作者',
          bookUrl: 'https://qysg.test/b/1',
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
        id: 'qysg-1',
        title: '轻悦委托书',
        author: '作者',
        mediaType: BookMediaType.text,
        sourceUrl: source.url,
        bookUrl: bookUrl,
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
