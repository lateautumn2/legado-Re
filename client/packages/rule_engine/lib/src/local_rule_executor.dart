import 'dart:convert';

import 'package:core_domain/core_domain.dart';
import 'package:core_network/core_network.dart';
import 'package:html/parser.dart' as html_parser;
import 'package:rule_engine/src/legado_js_runtime.dart';
import 'package:rule_engine/src/qysg_executor_port.dart';
import 'package:rule_engine/src/rule_analyzer.dart';
import 'package:rule_engine/src/source_executor.dart';

class LocalRuleExecutor implements SourceExecutor {
  LocalRuleExecutor({
    HttpClientPort? httpClient,
    CookieStorePort? cookieStore,
    WebViewBridgePort? webViewBridge,
    QysgSourceExecutorPort? qysgExecutor,
    LegadoJsRuntime? jsRuntime,
  })  : _httpClient = httpClient,
        _webViewBridge = webViewBridge,
        _qysgExecutor = qysgExecutor,
        _jsRuntime = jsRuntime ??
            LegadoJsRuntime(
              httpClient: httpClient,
              cookieStore: cookieStore,
              webViewBridge: webViewBridge,
            );

  final HttpClientPort? _httpClient;
  final WebViewBridgePort? _webViewBridge;
  final QysgSourceExecutorPort? _qysgExecutor;
  final LegadoJsRuntime _jsRuntime;

  QysgSourceExecutorPort _requireQysg() {
    final exec = _qysgExecutor;
    if (exec == null) {
      throw const UnsupportedRuleException(
        '未配置轻悦时光 (QYSG) WebView 运行时',
      );
    }
    return exec;
  }

  Future<NetworkResponse> _sendRequest(NetworkRequest request) async {
    final bridge = _webViewBridge;
    if (request.useWebView && bridge != null) {
      final fetched = await bridge.fetchWithHeadlessWebView(
        url: request.url,
        body: request.body?.toString(),
        headers: request.headers,
        timeout: request.timeout,
      );
      return NetworkResponse(
        statusCode: 200,
        body: fetched.html,
        finalUrl: fetched.finalUrl.isNotEmpty ? fetched.finalUrl : request.url,
      );
    }
    return _requireHttp().send(request);
  }

  void _checkAntiBotResponse(
    NetworkResponse response,
    NetworkRequest request,
  ) {
    final finalUrl =
        response.finalUrl.isNotEmpty ? response.finalUrl : request.url;
    if (QysgBridgeHelpers.isAntiBotChallenge(
      statusCode: response.statusCode,
      headers: response.headers,
      body: response.body,
    )) {
      throw AntiBotChallengeException(
        '目标站点触发人机验证 / Cloudflare 防护 (${response.statusCode})',
        challengeUrl: finalUrl,
        statusCode: response.statusCode,
        headers: request.headers,
      );
    }
  }

  @override
  RuleExecutionOrigin get origin => RuleExecutionOrigin.local;

  HttpClientPort _requireHttp() {
    final client = _httpClient;
    if (client == null) {
      throw const UnsupportedRuleException(
        'HttpClientPort is not configured for LocalRuleExecutor',
      );
    }
    return client;
  }

  Future<List<ExploreKind>> resolveExploreKinds(BookSource source) async {
    if (source.isQysg) {
      return _requireQysg().getFinds(source);
    }
    if (!source.hasExplore) {
      return const <ExploreKind>[];
    }
    if (!source.hasJsExplore) {
      return BookSource.parseExploreKinds(source.exploreUrl);
    }
    final evaluated = await _jsRuntime.evaluateRuleChain(
      rule: source.exploreUrl!,
      initialInput: source.url,
      source: source,
      baseUrl: source.url,
    );
    final rawText = evaluated is String
        ? evaluated
        : (evaluated is List || evaluated is Map
            ? jsonEncode(evaluated)
            : evaluated?.toString() ?? '');
    if (rawText.trim().isEmpty) {
      return const <ExploreKind>[];
    }
    return BookSource.parseExploreKinds(rawText);
  }

  Future<bool> validateSource(
    BookSource source, {
    String keyword = '我的',
  }) async {
    if (source.searchUrl != null &&
        source.searchUrl!.trim().isNotEmpty &&
        source.ruleSearch != null) {
      final results = await search(source, keyword);
      return results.isNotEmpty;
    }
    if (source.hasExplore) {
      final kinds = await resolveExploreKinds(source);
      for (final kind in kinds) {
        if (kind.hasUrl) {
          final results = await explore(source, kind.url!);
          return results.isNotEmpty;
        }
      }
    }
    return false;
  }

  Future<String?> _resolveSourceHeaderJson(BookSource source) async {
    final raw = source.header?.trim();
    if (raw == null || raw.isEmpty) {
      return null;
    }
    if (!LegadoJsRuntime.containsJs(raw)) {
      return raw;
    }
    final evaluated = await _jsRuntime.evaluateRuleChain(
      rule: raw,
      initialInput: source.url,
      source: source,
      baseUrl: source.url,
    );
    if (evaluated is Map) {
      return jsonEncode(evaluated);
    }
    final text = evaluated?.toString().trim() ?? '';
    return text.isEmpty ? null : text;
  }

  Future<NetworkRequest> _buildRequest(
    String templateUrl, {
    required BookSource source,
    String? keyword,
    int page = 1,
  }) async {
    final prepared = LegadoJsRuntime.containsJs(templateUrl) ||
            _hasDynamicJsTemplate(templateUrl)
        ? await _jsRuntime.resolveJsPlaceholders(
            template: templateUrl,
            source: source,
            keyword: keyword,
            page: page,
          )
        : templateUrl;
    final headerJson = await _resolveSourceHeaderJson(source);
    return LegadoRuleAnalyzer.parseRequestUrl(
      prepared,
      baseUrl: source.url,
      keyword: keyword,
      page: page,
      sourceHeaderJson: headerJson,
    );
  }

  static bool _hasDynamicJsTemplate(String raw) {
    for (final m in RegExp(r'\{\{([^}]+)\}\}').allMatches(raw)) {
      final token = (m.group(1) ?? '').trim();
      if (token != 'key' && token != 'page') {
        return true;
      }
    }
    return false;
  }

  Future<List<dynamic>> _selectElementsAsync(
    dynamic body,
    String? rule, {
    required BookSource source,
    String baseUrl = '',
    String? keyword,
    int page = 1,
  }) async {
    if (rule == null || rule.trim().isEmpty) {
      return const <dynamic>[];
    }
    final trimmed = rule.trim();
    if (!LegadoJsRuntime.containsJs(trimmed)) {
      return LegadoRuleAnalyzer.selectElements(body, trimmed);
    }

    final result = await _jsRuntime.evaluateRuleChain(
      rule: trimmed,
      initialInput: body,
      source: source,
      baseUrl: baseUrl,
      keyword: keyword,
      page: page,
      expectElements: true,
    );
    if (result is List && result.isNotEmpty) {
      return result;
    }
    if (result is String && result.trim().isNotEmpty) {
      final decoded = _tryDecodeList(result);
      if (decoded != null && decoded.isNotEmpty) {
        return decoded;
      }
    }
    return const <dynamic>[];
  }

  static List<dynamic>? _tryDecodeList(String raw) {
    final t = raw.trim();
    if (t.startsWith('[')) {
      try {
        final decoded = jsonDecode(t);
        if (decoded is List) {
          return decoded;
        }
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  Future<String> _selectStringAsync(
    dynamic node,
    String? rule, {
    required BookSource source,
    Book? book,
    BookChapter? chapter,
    required String baseUrl,
    String? keyword,
    int page = 1,
  }) async {
    if (rule == null || rule.trim().isEmpty) {
      return '';
    }
    final trimmed = rule.trim();
    if (!LegadoJsRuntime.containsJs(trimmed)) {
      return LegadoRuleAnalyzer.selectString(node, trimmed, baseUrl: baseUrl);
    }

    final evaluated = await _jsRuntime.evaluateRuleChain(
      rule: trimmed,
      initialInput: node,
      source: source,
      book: book,
      chapter: chapter,
      baseUrl: baseUrl,
      keyword: keyword,
      page: page,
    );
    if (evaluated == null) {
      return '';
    }
    final str = evaluated.toString().trim();
    if (str == 'null' || str == 'undefined') {
      return '';
    }
    return str;
  }

  @override
  Future<List<SearchResultItem>> search(
    BookSource source,
    String keyword, {
    int page = 1,
  }) async {
    if (source.isQysg) {
      return _requireQysg().search(source, keyword, page: page);
    }
    final searchUrl = source.searchUrl;
    final ruleSearch = source.ruleSearch;
    if (searchUrl == null || searchUrl.isEmpty || ruleSearch == null) {
      throw UnsupportedRuleException(
        'Source "${source.name}" has no searchUrl/ruleSearch',
      );
    }

    final request = await _buildRequest(
      searchUrl,
      source: source,
      keyword: keyword,
      page: page,
    );
    final response = await _sendRequest(request);
    _checkAntiBotResponse(response, request);
    if (response.statusCode >= 400) {
      throw StateError(
        '目标站点返回 HTTP ${response.statusCode}，可能触发防爬风控或当前线路失效',
      );
    }
    final baseUrl =
        response.finalUrl.isNotEmpty ? response.finalUrl : request.url;

    return _parseBookList(
      body: response.body,
      baseUrl: baseUrl,
      source: source,
      rule: ruleSearch,
      keyword: keyword,
      page: page,
    );
  }

  static BookSearchRule? _resolveExploreRule(BookSource source) {
    final explore = source.ruleExplore;
    final search = source.ruleSearch;
    if (explore == null) {
      return search;
    }
    if (search == null) {
      return explore;
    }
    return BookSearchRule(
      bookList: explore.bookList ?? search.bookList,
      name: explore.name ?? search.name,
      author: explore.author ?? search.author,
      intro: explore.intro ?? search.intro,
      kind: explore.kind ?? search.kind,
      lastChapter: explore.lastChapter ?? search.lastChapter,
      bookUrl: explore.bookUrl ?? search.bookUrl,
      coverUrl: explore.coverUrl ?? search.coverUrl,
      wordCount: explore.wordCount ?? search.wordCount,
    );
  }

  @override
  Future<List<SearchResultItem>> explore(
    BookSource source,
    String exploreUrl, {
    int page = 1,
  }) async {
    if (source.isQysg) {
      return _requireQysg().find(source, exploreUrl, page: page);
    }
    final rule = _resolveExploreRule(source);
    if (rule == null) {
      throw UnsupportedRuleException(
        'Source "${source.name}" has no bookList rule for explore',
      );
    }

    final request = await _buildRequest(
      exploreUrl,
      source: source,
      page: page,
    );
    final response = await _sendRequest(request);
    _checkAntiBotResponse(response, request);
    if (response.statusCode >= 400) {
      throw StateError(
        '目标站点返回 HTTP ${response.statusCode}，可能触发防爬风控或当前线路失效',
      );
    }
    final baseUrl =
        response.finalUrl.isNotEmpty ? response.finalUrl : request.url;

    final results = await _parseBookList(
      body: response.body,
      baseUrl: baseUrl,
      source: source,
      rule: rule,
      page: page,
    );
    if (results.isEmpty &&
        QysgBridgeHelpers.isAntiBotChallenge(
          statusCode: response.statusCode,
          headers: response.headers,
          body: response.body,
        )) {
      throw AntiBotChallengeException(
        '目标站点触发人机验证 / Cloudflare 防护，请在 WebView 中完成验证',
        challengeUrl: baseUrl,
        statusCode: response.statusCode,
        headers: request.headers,
      );
    }
    return results;
  }

  Future<List<SearchResultItem>> _parseBookList({
    required String body,
    required String baseUrl,
    required BookSource source,
    required BookSearchRule rule,
    String? keyword,
    int page = 1,
  }) async {
    final items = await _selectElementsAsync(
      body,
      rule.bookList,
      source: source,
      baseUrl: baseUrl,
      keyword: keyword,
      page: page,
    );
    final results = <SearchResultItem>[];

    for (final node in items) {
      final title = await _selectStringAsync(
        node,
        rule.name,
        source: source,
        baseUrl: baseUrl,
        keyword: keyword,
        page: page,
      );
      final rawBookUrl = await _selectStringAsync(
        node,
        rule.bookUrl,
        source: source,
        baseUrl: baseUrl,
        keyword: keyword,
        page: page,
      );
      if (title.isEmpty || rawBookUrl.isEmpty) {
        continue;
      }

      final author = await _selectStringAsync(
        node,
        rule.author,
        source: source,
        baseUrl: baseUrl,
        keyword: keyword,
        page: page,
      );
      final coverUrl = await _selectStringAsync(
        node,
        rule.coverUrl,
        source: source,
        baseUrl: baseUrl,
        keyword: keyword,
        page: page,
      );
      final latestChapter = await _selectStringAsync(
        node,
        rule.lastChapter,
        source: source,
        baseUrl: baseUrl,
        keyword: keyword,
        page: page,
      );
      final intro = await _selectStringAsync(
        node,
        rule.intro,
        source: source,
        baseUrl: baseUrl,
        keyword: keyword,
        page: page,
      );
      final kind = await _selectStringAsync(
        node,
        rule.kind,
        source: source,
        baseUrl: baseUrl,
        keyword: keyword,
        page: page,
      );
      final wordCount = await _selectStringAsync(
        node,
        rule.wordCount,
        source: source,
        baseUrl: baseUrl,
        keyword: keyword,
        page: page,
      );

      results.add(
        SearchResultItem(
          title: title,
          author: author.isEmpty ? '未知作者' : author,
          bookUrl: LegadoRuleAnalyzer.resolveUrl(baseUrl, rawBookUrl),
          sourceUrl: source.url,
          coverUrl: coverUrl.isEmpty
              ? null
              : LegadoRuleAnalyzer.resolveUrl(baseUrl, coverUrl),
          latestChapter: latestChapter,
          intro: intro,
          kind: kind,
          wordCount: wordCount,
        ),
      );
    }
    return results;
  }

  @override
  Future<Book> getBookInfo(BookSource source, String bookUrl) async {
    if (source.isQysg) {
      return _requireQysg().getBookInfo(source, bookUrl);
    }
    final request = await _buildRequest(bookUrl, source: source);
    final response = await _sendRequest(request);
    _checkAntiBotResponse(response, request);
    if (response.statusCode >= 400) {
      throw StateError(
        '目标站点返回 HTTP ${response.statusCode}，无法获取书籍详情',
      );
    }
    final finalUrl =
        response.finalUrl.isNotEmpty ? response.finalUrl : request.url;
    final infoRule = source.ruleBookInfo;

    final mediaType = switch (source.type) {
      BookSourceType.manga => BookMediaType.manga,
      BookSourceType.audio => BookMediaType.audio,
      BookSourceType.video => BookMediaType.video,
      BookSourceType.text => BookMediaType.text,
    };
    final tempBook = Book(
      id: _stableOnlineBookId(source.url, finalUrl),
      title: '',
      author: '',
      mediaType: mediaType,
      originUrl: finalUrl,
      originName: source.name,
      bookUrl: finalUrl,
      sourceUrl: source.url,
    );

    dynamic contextNode = response.body;
    final initRule = infoRule?.init;
    if (initRule != null && initRule.trim().isNotEmpty) {
      if (LegadoJsRuntime.containsJs(initRule)) {
        final evaluated = await _jsRuntime.evaluateRuleChain(
          rule: initRule,
          initialInput: response.body,
          source: source,
          book: tempBook,
          baseUrl: finalUrl,
        );
        if (evaluated != null &&
            evaluated.toString().trim().isNotEmpty &&
            evaluated.toString().trim() != 'null') {
          contextNode = evaluated;
        }
      } else {
        final initNodes = await _selectElementsAsync(
          response.body,
          initRule,
          source: source,
          baseUrl: finalUrl,
        );
        if (initNodes.isNotEmpty) {
          contextNode = initNodes.first;
        }
      }
    }

    final title = await _selectStringAsync(
      contextNode,
      infoRule?.name,
      source: source,
      book: tempBook,
      baseUrl: finalUrl,
    );
    final author = await _selectStringAsync(
      contextNode,
      infoRule?.author,
      source: source,
      book: tempBook,
      baseUrl: finalUrl,
    );
    final cover = await _selectStringAsync(
      contextNode,
      infoRule?.coverUrl,
      source: source,
      book: tempBook,
      baseUrl: finalUrl,
    );
    final latest = await _selectStringAsync(
      contextNode,
      infoRule?.lastChapter,
      source: source,
      book: tempBook,
      baseUrl: finalUrl,
    );
    final intro = await _selectStringAsync(
      contextNode,
      infoRule?.intro,
      source: source,
      book: tempBook,
      baseUrl: finalUrl,
    );
    final kind = await _selectStringAsync(
      contextNode,
      infoRule?.kind,
      source: source,
      book: tempBook,
      baseUrl: finalUrl,
    );
    final rawToc = await _selectStringAsync(
      contextNode,
      infoRule?.tocUrl,
      source: source,
      book: tempBook,
      baseUrl: finalUrl,
    );
    final resolvedTocUrl = rawToc.isEmpty
        ? finalUrl
        : LegadoRuleAnalyzer.resolveUrl(finalUrl, rawToc);

    return Book(
      id: tempBook.id,
      title: title.isEmpty ? '未命名书籍' : title,
      author: author.isEmpty ? '未知作者' : author,
      mediaType: mediaType,
      coverUrl: cover.isEmpty
          ? null
          : LegadoRuleAnalyzer.resolveUrl(finalUrl, cover),
      originUrl: resolvedTocUrl,
      originName: source.name,
      latestChapterTitle: latest,
      lastReadAtEpochMs: DateTime.now().millisecondsSinceEpoch,
      isLocal: false,
      intro: intro,
      kind: kind,
      bookUrl: finalUrl,
      sourceUrl: source.url,
      tocUrl: resolvedTocUrl,
    );
  }

  @override
  Future<List<BookChapter>> getChapterList(BookSource source, Book book) async {
    if (source.isQysg) {
      return _requireQysg().getChapterList(source, book);
    }
    final ruleToc = source.ruleToc;
    if (ruleToc == null || ruleToc.chapterList == null) {
      throw UnsupportedRuleException(
        'Source "${source.name}" has no ruleToc',
      );
    }

    final tocUrl = book.tocUrl.isNotEmpty
        ? book.tocUrl
        : (book.originUrl.isNotEmpty ? book.originUrl : book.id);
    final request = await _buildRequest(tocUrl, source: source);
    final response = await _sendRequest(request);
    _checkAntiBotResponse(response, request);
    if (response.statusCode >= 400) {
      throw StateError(
        '目标站点返回 HTTP ${response.statusCode}，无法获取章节目录',
      );
    }
    final finalUrl =
        response.finalUrl.isNotEmpty ? response.finalUrl : request.url;

    final items = await _selectElementsAsync(
      response.body,
      ruleToc.chapterList,
      source: source,
      baseUrl: finalUrl,
    );
    final chapters = <BookChapter>[];

    for (final node in items) {
      final title = await _selectStringAsync(
        node,
        ruleToc.chapterName,
        source: source,
        book: book,
        baseUrl: finalUrl,
      );
      final rawUrl = await _selectStringAsync(
        node,
        ruleToc.chapterUrl,
        source: source,
        book: book,
        baseUrl: finalUrl,
      );
      if (title.isEmpty) {
        continue;
      }

      final resolvedUrl = rawUrl.isEmpty
          ? finalUrl
          : LegadoRuleAnalyzer.resolveUrl(finalUrl, rawUrl);
      final isVolStr = await _selectStringAsync(
        node,
        ruleToc.isVolume,
        source: source,
        book: book,
        baseUrl: finalUrl,
      );
      final index = chapters.length;
      chapters.add(
        BookChapter(
          id: '${book.id}:$index',
          bookId: book.id,
          index: index,
          title: title,
          url: resolvedUrl,
          isVolume: isVolStr.toLowerCase() == 'true' || isVolStr == '1',
        ),
      );
    }

    return chapters;
  }

  @override
  Future<String> getContent(
    BookSource source,
    Book book,
    BookChapter chapter,
  ) async {
    if (source.isQysg) {
      return _requireQysg().getContent(source, book, chapter);
    }
    final ruleContent = source.ruleContent;
    if (ruleContent == null || ruleContent.content == null) {
      throw UnsupportedRuleException(
        'Source "${source.name}" has no ruleContent',
      );
    }

    final request = await _buildRequest(chapter.url, source: source);
    final response = await _sendRequest(request);
    _checkAntiBotResponse(response, request);
    if (response.statusCode >= 400) {
      throw StateError(
        '目标站点返回 HTTP ${response.statusCode}，无法获取章节正文',
      );
    }
    final finalUrl =
        response.finalUrl.isNotEmpty ? response.finalUrl : request.url;

    final rawContent = await _selectStringAsync(
      response.body,
      ruleContent.content,
      source: source,
      book: book,
      chapter: chapter,
      baseUrl: finalUrl,
    );

    if (source.type == BookSourceType.manga) {
      return _extractMangaImageUrls(rawContent, baseUrl: finalUrl);
    }

    var cleaned = LegadoRuleAnalyzer.cleanContentHtml(rawContent);
    final replaceRegex = ruleContent.replaceRegex;
    if (replaceRegex != null && replaceRegex.trim().isNotEmpty) {
      cleaned = _applyInlineReplaceRegex(cleaned, replaceRegex.trim());
    }
    return cleaned;
  }

  static String _extractMangaImageUrls(
    String rawHtmlOrUrls, {
    required String baseUrl,
  }) {
    final urls = <String>[];
    if (rawHtmlOrUrls.contains('<img') || rawHtmlOrUrls.contains('<IMG')) {
      final doc = html_parser.parse(rawHtmlOrUrls);
      for (final img in doc.querySelectorAll('img')) {
        final rawSrc = img.attributes['data-original'] ??
            img.attributes['data-src'] ??
            img.attributes['src'] ??
            '';
        if (rawSrc.trim().isNotEmpty) {
          urls.add(LegadoRuleAnalyzer.resolveUrl(baseUrl, rawSrc.trim()));
        }
      }
    }
    if (urls.isNotEmpty) {
      return urls.join('\n');
    }
    for (final line in LineSplitter.split(rawHtmlOrUrls)) {
      final trimmed = line.trim();
      if (trimmed.isNotEmpty) {
        urls.add(LegadoRuleAnalyzer.resolveUrl(baseUrl, trimmed));
      }
    }
    return urls.join('\n');
  }

  String _applyInlineReplaceRegex(String text, String replaceSpec) {
    final trimmed = replaceSpec.startsWith('##')
        ? replaceSpec.substring(2)
        : replaceSpec;
    final parts = trimmed.split('##');
    final pattern = parts[0];
    final replacement = parts.length >= 2 ? parts[1] : '';
    if (pattern.isEmpty) {
      return text;
    }
    try {
      return text.replaceAll(RegExp(pattern, multiLine: true), replacement);
    } catch (_) {
      return text;
    }
  }

  String _stableOnlineBookId(String sourceUrl, String bookUrl) {
    final input = '$sourceUrl|$bookUrl';
    var hash = 0x811C9DC5;
    for (final unit in input.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0x7FFFFFFF;
    }
    return 'net-${hash.toRadixString(16)}';
  }
}
