import 'dart:convert';

import 'package:core_domain/core_domain.dart';
import 'package:core_network/core_network.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;
import 'package:rule_engine/src/cached_source_js.dart';
import 'package:rule_engine/src/legado_js_runtime.dart';
import 'package:rule_engine/src/qysg_executor_port.dart';
import 'package:rule_engine/src/rule_analyzer.dart';
import 'package:rule_engine/src/source_executor.dart';
import 'package:rule_engine/src/toc_rule_worker.dart';

class _ParsedPageCache {
  _ParsedPageCache(this.raw);

  final String raw;
  dom.Element? _htmlRoot;
  bool _htmlParsed = false;
  dynamic _json;
  bool _jsonAttempted = false;

  dom.Element? get htmlRoot {
    if (!_htmlParsed) {
      _htmlParsed = true;
      final doc = html_parser.parse(raw);
      _htmlRoot = doc.documentElement ?? doc.body;
    }
    return _htmlRoot;
  }

  dynamic get jsonValue {
    if (!_jsonAttempted) {
      _jsonAttempted = true;
      final trimmed = raw.trimLeft();
      if (trimmed.startsWith('{') || trimmed.startsWith('[')) {
        try {
          final decoded = jsonDecode(raw);
          if (decoded is Map || decoded is List) {
            _json = decoded;
          }
        } catch (_) {}
      }
    }
    return _json;
  }

  dynamic nodeForRule(String? rule) {
    if (rule == null) {
      return raw;
    }
    final trimmed = rule.trim();
    if (trimmed.isEmpty ||
        LegadoJsRuntime.containsJs(trimmed) ||
        LegadoRuleAnalyzer.hasTemplateOrPutGet(trimmed)) {
      return raw;
    }
    final lower = trimmed.toLowerCase();
    if (trimmed.startsWith(r'$.') ||
        trimmed.startsWith(r'$[') ||
        lower.startsWith('@json:')) {
      return jsonValue ?? raw;
    }
    if (!lower.startsWith('@css:') &&
        !lower.startsWith('@xpath:') &&
        !trimmed.startsWith('@@') &&
        !trimmed.startsWith('//') &&
        !trimmed.startsWith('./') &&
        !lower.startsWith('class.') &&
        !lower.startsWith('id.') &&
        !lower.startsWith('tag.') &&
        !lower.startsWith('text.') &&
        lower != 'children' &&
        !trimmed.contains('@') &&
        jsonValue != null) {
      return jsonValue;
    }
    return htmlRoot ?? raw;
  }
}

class LocalRuleExecutor implements SourceExecutor {
  LocalRuleExecutor({
    HttpClientPort? httpClient,
    CookieStorePort? cookieStore,
    WebViewBridgePort? webViewBridge,
    QysgSourceExecutorPort? qysgExecutor,
    HostUserAgentStore? userAgentStore,
    LegadoJsRuntime? jsRuntime,
    bool backgroundToc = false,
    void Function(BookSource source, QysgCoverHint hint)? onCoverHint,
  })  : _httpClient = httpClient,
        _cookieStore = cookieStore,
        _backgroundToc = backgroundToc,
        _webViewBridge = webViewBridge,
        _qysgExecutor = qysgExecutor,
        _userAgentStore = userAgentStore,
        _onCoverHint = onCoverHint,
        _jsRuntime = jsRuntime ??
            LegadoJsRuntime(
              httpClient: httpClient,
              cookieStore: cookieStore,
              webViewBridge: webViewBridge,
              compilationCache: SourceJsCompilationCache(),
            );

  final HttpClientPort? _httpClient;
  final CookieStorePort? _cookieStore;
  final bool _backgroundToc;
  final WebViewBridgePort? _webViewBridge;
  final QysgSourceExecutorPort? _qysgExecutor;
  final HostUserAgentStore? _userAgentStore;
  final void Function(BookSource source, QysgCoverHint hint)? _onCoverHint;
  final LegadoJsRuntime _jsRuntime;

  static Map<String, String> _staticSourceHeaders(BookSource source) {
    final raw = source.header?.trim();
    if (raw == null || raw.isEmpty || LegadoJsRuntime.containsJs(raw)) {
      return const <String, String>{};
    }
    return QysgBridgeHelpers.unwrapHeadersJson(raw);
  }

  String? _resolveCoverUrlWithHint(
    BookSource source,
    String baseUrl,
    String rawCover,
  ) {
    final trimmed = rawCover.trim();
    if (trimmed.isEmpty) return null;
    final opts = QysgBridgeHelpers.parseQysgImageOptions(trimmed);
    if (opts.url.isEmpty) return null;
    final resolved = LegadoRuleAnalyzer.resolveUrl(baseUrl, opts.url);
    final callback = _onCoverHint;
    if (callback != null) {
      final baseHeaders = _staticSourceHeaders(source);
      final mergedHeaders = <String, String>{
        if (baseHeaders.isNotEmpty) ...baseHeaders,
        if (opts.headers.isNotEmpty) ...opts.headers,
      };
      final needsDecrypt =
          (source.coverDecodeJs?.trim().isNotEmpty ?? false) || opts.imageDecode;
      if (needsDecrypt || mergedHeaders.isNotEmpty) {
        callback(
          source,
          QysgCoverHint(
            rawUrl: trimmed,
            resolvedUrl: resolved,
            headers: mergedHeaders,
            imageDecode: needsDecrypt,
          ),
        );
      }
    }
    return resolved;
  }

  QysgSourceExecutorPort _requireQysg() {
    final exec = _qysgExecutor;
    if (exec == null) {
      throw const UnsupportedRuleException(
        '未配置轻悦时光 (QYSG) WebView 运行时',
      );
    }
    return exec;
  }

  static NetworkResponse _decodeDataUrlResponse(String dataUrl) {
    final commaIdx = dataUrl.indexOf(',');
    if (commaIdx < 0) {
      return NetworkResponse(statusCode: 200, body: '', finalUrl: dataUrl);
    }
    final meta = dataUrl.substring(5, commaIdx).toLowerCase();
    var payload = dataUrl.substring(commaIdx + 1).trim();
    final optionIdx = payload.indexOf(',{');
    if (optionIdx > 0) {
      final candidate = payload.substring(optionIdx + 1).trim();
      try {
        final decoded = jsonDecode(candidate);
        if (decoded is Map) {
          payload = payload.substring(0, optionIdx).trim();
        }
      } catch (_) {
        // Keep full payload if trailing text is not a JSON option object.
      }
    }
    if (meta.contains('base64')) {
      final compact = payload.replaceAll(RegExp(r'\s+'), '');
      final normalized = base64.normalize(
        compact.replaceAll('-', '+').replaceAll('_', '/'),
      );
      final bytes = base64Decode(normalized);
      final hexStr = bytes
          .map((b) => b.toRadixString(16).padLeft(2, '0'))
          .join();
      return NetworkResponse(
        statusCode: 200,
        body: hexStr,
        rawBytes: bytes,
        finalUrl: dataUrl,
      );
    }
    String decoded;
    try {
      decoded = Uri.decodeComponent(payload);
    } catch (_) {
      decoded = payload;
    }
    return NetworkResponse(
      statusCode: 200,
      body: decoded,
      finalUrl: dataUrl,
    );
  }

  Future<NetworkResponse> _sendRequest(NetworkRequest request) async {
    SourceRequestDeadline.check();
    if (request.url.trim().toLowerCase().startsWith('data:')) {
      return _decodeDataUrlResponse(request.url.trim());
    }
    if (_httpPageUrl(request.url) == null) {
      throw const FormatException('书源请求地址无效，需要 HTTP 或 HTTPS');
    }
    final bridge = _webViewBridge;
    if (request.useWebView && bridge != null) {
      final fetched = await bridge.fetchWithHeadlessWebView(
        url: request.url,
        body: request.body?.toString(),
        headers: request.headers,
        timeout: SourceRequestDeadline.limitTransportTimeout(request.timeout)!,
      );
      return NetworkResponse(
        statusCode: 200,
        body: fetched.html,
        finalUrl: fetched.finalUrl.isNotEmpty ? fetched.finalUrl : request.url,
      );
    }
    final response = await _requireHttp().send(request);
    if (bridge != null &&
        _userAgentStore != null &&
        QysgBridgeHelpers.isAntiBotChallenge(
          statusCode: response.statusCode,
          headers: response.headers,
          body: response.body,
        )) {
      final reqUri = Uri.tryParse(DioHttpClient.normalizeUrlScheme(request.url));
      final finalUri = response.finalUrl.isNotEmpty
          ? Uri.tryParse(DioHttpClient.normalizeUrlScheme(response.finalUrl))
          : null;
      final isVerified = (reqUri != null && _userAgentStore.isRecentlyVerified(reqUri)) ||
          (finalUri != null && _userAgentStore.isRecentlyVerified(finalUri));
      CloudflareDiagnostics.instance.record('http_cf', <String, Object?>{
        'origin': CloudflareDiagnostics.sanitizeOrigin(request.url),
        'final': CloudflareDiagnostics.sanitizeOrigin(response.finalUrl),
        'code': response.statusCode,
        'method': request.method.toUpperCase(),
        'verified': isVerified,
      });
      if (isVerified) {
        SourceRequestDeadline.check();
        final methodUpper = request.method.toUpperCase();
        final fetched = await bridge.fetchWithHeadlessWebView(
          url: request.url,
          body: methodUpper == 'GET' || methodUpper == 'HEAD'
              ? null
              : request.body?.toString(),
          headers: request.headers,
          timeout: SourceRequestDeadline.limitTransportTimeout(request.timeout)!,
        );
        final fallbackReason = QysgBridgeHelpers.antiBotChallengeReason(
          statusCode: 200,
          body: fetched.html,
        );
        final fallbackChallenged = fallbackReason != null;
        CloudflareDiagnostics.instance.record('http_cf_fb', <String, Object?>{
          'origin': CloudflareDiagnostics.sanitizeOrigin(request.url),
          'htmlLen': fetched.html.length,
          'cfPage': fallbackChallenged,
          'reason': fallbackReason ?? 'none',
        });
        if (fetched.html.isNotEmpty && !fallbackChallenged) {
          return NetworkResponse(
            statusCode: 200,
            body: fetched.html,
            finalUrl: fetched.finalUrl.isNotEmpty
                ? fetched.finalUrl
                : request.url,
          );
        }
      }
    }
    return response;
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

  static String? _httpPageUrl(String url) {
    final uri = Uri.tryParse(DioHttpClient.normalizeUrlScheme(url));
    if (uri == null ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty) {
      return null;
    }
    return uri.removeFragment().toString();
  }

  // A fragment never changes what an HTTP GET retrieves. Preserve WebView
  // route fragments and distinguish same-URL POSTs with different options.
  static bool _isPlainGet(NetworkRequest request) =>
      !request.useWebView &&
      request.method.toUpperCase() == 'GET' &&
      request.body == null;

  static String? _requestPageKey(NetworkRequest request) {
    final http = _httpPageUrl(request.url);
    if (http == null) return null;
    return _pageKey(request, _isPlainGet(request) ? http : request.url);
  }

  static String? _responsePageKey(NetworkRequest request, String finalUrl) {
    if (!_isPlainGet(request)) return null;
    final http = _httpPageUrl(finalUrl);
    return http == null ? null : _pageKey(request, http);
  }

  static String _pageKey(NetworkRequest request, String url) {
    final headers = request.headers.keys.toList()..sort();
    return jsonEncode([
      url,
      request.method.toUpperCase(),
      request.body,
      request.charset,
      request.followRedirects,
      request.useWebView,
      for (final name in headers) [name, request.headers[name]],
    ]);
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
        (source.isQysg || source.ruleSearch != null)) {
      final results = await search(source, keyword);
      return results.isNotEmpty;
    }
    if (source.hasExplore) {
      final kinds = await resolveExploreKinds(source);
      for (final kind in kinds) {
        if (kind.isContentCategory && kind.hasUrl) {
          final results = await explore(source, kind.url!);
          return results.isNotEmpty;
        }
      }
    }
    return false;
  }

  Future<List<RowUiItem>> resolveLoginUi(BookSource source) async {
    if (source.isQysg) {
      final rawLogin = await _requireQysg().getLoginUrl(source);
      if (rawLogin != null && rawLogin.trim().startsWith('[')) {
        return BookSource.parseLoginUi(rawLogin);
      }
      return const <RowUiItem>[];
    }
    final raw = source.loginUi?.trim() ?? '';
    if (raw.isEmpty) {
      return const <RowUiItem>[];
    }
    if (!source.hasJsLoginUi) {
      return BookSource.parseLoginUi(raw);
    }
    String code = raw;
    final lower = raw.toLowerCase();
    if (lower.startsWith('@js:')) {
      code = raw.substring(4).trim();
    } else if (lower.startsWith('<js>')) {
      final endIdx = lower.lastIndexOf('</js>');
      if (endIdx > 4) {
        code = raw.substring(4, endIdx).trim();
      } else {
        final fallbackEnd = raw.lastIndexOf('<');
        if (fallbackEnd > 4) {
          code = raw.substring(4, fallbackEnd).trim();
        }
      }
    }
    final res = await _jsRuntime.evaluateLoginScript(
      source: source,
      action: code,
      formValues: const <String, String>{},
    );
    final evaluated = res.value;
    final jsonStr = evaluated is String
        ? evaluated
        : (evaluated is List || evaluated is Map
            ? jsonEncode(evaluated)
            : evaluated?.toString() ?? '');
    return BookSource.parseLoginUi(jsonStr);
  }

  Future<LoginScriptExecutionResult> executeLoginAction(
    BookSource source,
    String action, {
    Map<String, String> formValues = const <String, String>{},
    void Function(String variable)? onVariableChanged,
  }) async {
    final trimmed = action.trim();
    if (trimmed.isEmpty) {
      return const LoginScriptExecutionResult();
    }
    if (trimmed.toLowerCase().startsWith('http://') ||
        trimmed.toLowerCase().startsWith('https://')) {
      final bridge = _webViewBridge;
      if (bridge != null) {
        await bridge.openInteractiveBrowser(
          url: trimmed,
          title: source.name,
        );
      }
      return const LoginScriptExecutionResult(refreshExplore: true);
    }
    if (source.isQysg) {
      final res = await _requireQysg().runAction(
        source,
        trimmed,
        loginInfo: formValues,
      );
      return LoginScriptExecutionResult(
        value: res.value,
        refreshExplore: res.refreshExplore,
        toasts: res.toasts,
      );
    }
    return _jsRuntime.evaluateLoginScript(
      source: source,
      action: trimmed,
      formValues: formValues,
      onVariableChanged: onVariableChanged,
    );
  }

  static String _unwrapPureJsAction(String raw) {
    final trimmed = raw.trim();
    if (trimmed.startsWith('{{') && trimmed.endsWith('}}')) {
      return trimmed.substring(2, trimmed.length - 2).trim();
    }
    final lower = trimmed.toLowerCase();
    if (lower.startsWith('@js:')) {
      return trimmed.substring(4).trim();
    }
    if (lower.startsWith('<js>')) {
      final endIdx = lower.lastIndexOf('</js>');
      if (endIdx > 4) {
        return trimmed.substring(4, endIdx).trim();
      }
    }
    return trimmed;
  }

  Future<LoginScriptExecutionResult> executeExploreAction(
    BookSource source,
    ExploreKind kind, {
    Map<String, String> formValues = const <String, String>{},
    void Function(String variable)? onVariableChanged,
  }) async {
    if (source.isQysg) {
      if (kind.isWebView && kind.hasUrl && !kind.hasJs) {
        final target = LegadoRuleAnalyzer.resolveUrl(
          QysgBridgeHelpers.normalizeQysgUrl(source.url),
          kind.url!,
        );
        final res = await _requireQysg().runAction(
          source,
          'if (typeof startUrl === "function") { startUrl(${jsonEncode(target)}, ${jsonEncode(kind.title)}); } else { await flutterBridge.startBrowserWithShouldOverrideUrlLoading(${jsonEncode(target)}, ${jsonEncode(kind.title)}, "{}"); }',
        );
        return LoginScriptExecutionResult(
          value: res.value,
          refreshExplore: true,
          toasts: res.toasts,
        );
      }
      if (kind.hasAction) {
        final cacheUpdates = <String, String>{};
        if (formValues.containsKey(kind.title)) {
          cacheUpdates[kind.title] = formValues[kind.title]!;
        }
        final res = await _requireQysg().runAction(
          source,
          kind.action!,
          cacheUpdates: cacheUpdates,
          loginInfo: formValues,
        );
        return LoginScriptExecutionResult(
          value: res.value,
          refreshExplore: res.refreshExplore || kind.isSelectControl,
          toasts: res.toasts,
        );
      }
      if (kind.hasJs) {
        final res = await _requireQysg().runAction(source, kind.js!);
        return LoginScriptExecutionResult(
          value: res.value,
          refreshExplore: true,
          toasts: res.toasts,
        );
      }
      return const LoginScriptExecutionResult();
    }

    if (kind.isWebView && kind.hasUrl) {
      final bridge = _webViewBridge;
      if (bridge != null) {
        final target = LegadoRuleAnalyzer.resolveUrl(
          QysgBridgeHelpers.normalizeQysgUrl(source.url),
          kind.url!,
        );
        await bridge.openInteractiveBrowser(
          url: target,
          title: kind.title,
        );
      }
      return const LoginScriptExecutionResult(refreshExplore: true);
    }
    if (kind.hasAction) {
      return executeLoginAction(
        source,
        kind.action!,
        formValues: formValues,
        onVariableChanged: onVariableChanged,
      );
    }
    if (kind.hasJs) {
      return _jsRuntime.evaluateLoginScript(
        source: source,
        action: kind.js!,
        formValues: formValues,
        onVariableChanged: onVariableChanged,
      );
    }
    if (kind.hasUrl && kind.isActionButton) {
      return executeLoginAction(
        source,
        _unwrapPureJsAction(kind.url!),
        formValues: formValues,
        onVariableChanged: onVariableChanged,
      );
    }
    return const LoginScriptExecutionResult();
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
    SourceRequestDeadline.check();
    final hasDynamicUrl =
        LegadoJsRuntime.containsJs(templateUrl) ||
        _hasDynamicJsTemplate(templateUrl);
    final prepared = hasDynamicUrl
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
      coalescingScope:
          hasDynamicUrl ||
              LegadoJsRuntime.containsJs(source.header ?? '') ||
              _hasDynamicJsTemplate(source.header ?? '')
          ? null
          : jsonEncode([source.url, source.variable]),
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

  String _resolveGetTokens(
    String input, {
    Book? book,
    BookChapter? chapter,
  }) {
    return input.replaceAllMapped(
      RegExp(r'@get:\{([^}]+?)\}', caseSensitive: false),
      (match) {
        final key = (match.group(1) ?? '').trim();
        if (key == 'bookName' && book != null && book.title.isNotEmpty) {
          return book.title;
        }
        if (key == 'title' && chapter != null && chapter.title.isNotEmpty) {
          return chapter.title;
        }
        return _jsRuntime.getContextVar(key);
      },
    );
  }

  bool _looksLikeSelectorBranch(String rawBranch) {
    final trimmed = rawBranch.trim();
    if (trimmed.isEmpty) {
      return false;
    }
    final lower = trimmed.toLowerCase();
    if (lower.startsWith('@css:') ||
        lower.startsWith('@xpath:') ||
        lower.startsWith('@json:') ||
        trimmed.startsWith('@@') ||
        trimmed.startsWith('//') ||
        trimmed.startsWith('./') ||
        trimmed.startsWith(r'$.') ||
        trimmed.startsWith(r'$[') ||
        trimmed.startsWith('.') ||
        trimmed.startsWith('#') ||
        lower.startsWith('class.') ||
        lower.startsWith('id.') ||
        lower.startsWith('tag.') ||
        lower.startsWith('text.') ||
        lower == 'children') {
      return true;
    }
    final withoutTemplates = trimmed
        .replaceAll(RegExp(r'@get:\{[^}]+?\}', caseSensitive: false), '')
        .replaceAll(RegExp(r'\{\{[\s\S]*?\}\}'), '');
    if (withoutTemplates.trim().isEmpty) {
      return false;
    }
    if (RegExp(
      r'@(?:text|html|all|outerhtml|owntext|textnodes|href|src|data-src|attr\.)\b',
      caseSensitive: false,
    ).hasMatch(withoutTemplates)) {
      return true;
    }
    return false;
  }

  Future<String> _resolveTemplatesAndPutGet(
    dynamic node,
    String rule, {
    required BookSource source,
    Book? book,
    BookChapter? chapter,
    required String baseUrl,
    String? keyword,
    int page = 1,
  }) async {
    final extracted = LegadoRuleAnalyzer.extractPutRules(rule);
    for (final entry in extracted.putRules.entries) {
      final putVal = await _selectStringAsync(
        node,
        entry.value,
        source: source,
        book: book,
        chapter: chapter,
        baseUrl: baseUrl,
        keyword: keyword,
        page: page,
      );
      _jsRuntime.putContextVar(entry.key, putVal);
    }

    final working = extracted.cleanedRule;
    if (working.isEmpty) {
      return '';
    }

    Future<String> evaluateSingleBranch(String branch) async {
      final trimmedBranch = branch.trim();
      if (trimmedBranch.isEmpty) {
        return '';
      }
      final treatAsSelector = _looksLikeSelectorBranch(trimmedBranch);
      final withGetResolved = _resolveGetTokens(
        trimmedBranch,
        book: book,
        chapter: chapter,
      );

      if (!withGetResolved.contains('{{')) {
        if (treatAsSelector) {
          return LegadoRuleAnalyzer.selectString(
            node,
            withGetResolved,
            baseUrl: baseUrl,
          );
        }
        final hashIdx = withGetResolved.indexOf('##');
        if (hashIdx >= 0) {
          return LegadoRuleAnalyzer.selectString(
            withGetResolved.substring(0, hashIdx),
            withGetResolved.substring(hashIdx),
            baseUrl: baseUrl,
          );
        }
        return withGetResolved.trim();
      }

      final getOnlyInsideTemplate =
          RegExp(r'^@get:\{([^}]+?)\}$', caseSensitive: false);
      final buffer = StringBuffer();
      var cursor = 0;
      while (cursor < trimmedBranch.length) {
        final openIdx = trimmedBranch.indexOf('{{', cursor);
        if (openIdx < 0) {
          buffer.write(
            _resolveGetTokens(
              trimmedBranch.substring(cursor),
              book: book,
              chapter: chapter,
            ),
          );
          break;
        }
        buffer.write(
          _resolveGetTokens(
            trimmedBranch.substring(cursor, openIdx),
            book: book,
            chapter: chapter,
          ),
        );
        var innerBraceDepth = 0;
        String? quote;
        var scan = openIdx + 2;
        var closeIdx = -1;
        while (scan < trimmedBranch.length) {
          final ch = trimmedBranch[scan];
          if (quote != null) {
            if (ch == r'\' && scan + 1 < trimmedBranch.length) {
              scan += 2;
              continue;
            }
            if (ch == quote) {
              quote = null;
            }
            scan++;
            continue;
          }
          if (ch == '"' || ch == "'") {
            quote = ch;
            scan++;
            continue;
          }
          if (ch == '{') {
            innerBraceDepth++;
            scan++;
            continue;
          }
          if (ch == '}') {
            if (innerBraceDepth > 0) {
              innerBraceDepth--;
              scan++;
              continue;
            }
            if (scan + 1 < trimmedBranch.length &&
                trimmedBranch[scan + 1] == '}') {
              closeIdx = scan;
              break;
            }
          }
          scan++;
        }
        if (closeIdx < 0) {
          buffer.write(
            _resolveGetTokens(
              trimmedBranch.substring(openIdx),
              book: book,
              chapter: chapter,
            ),
          );
          break;
        }
        final rawExpr = trimmedBranch.substring(openIdx + 2, closeIdx).trim();
        if (rawExpr.isEmpty) {
          cursor = closeIdx + 2;
          continue;
        }
        final getMatch = getOnlyInsideTemplate.firstMatch(rawExpr);
        if (getMatch != null) {
          final k = (getMatch.group(1) ?? '').trim();
          if (k == 'bookName' && book != null && book.title.isNotEmpty) {
            buffer.write(book.title);
          } else if (k == 'title' &&
              chapter != null &&
              chapter.title.isNotEmpty) {
            buffer.write(chapter.title);
          } else {
            buffer.write(_jsRuntime.getContextVar(k));
          }
          cursor = closeIdx + 2;
          continue;
        }
        final expr = _resolveGetTokens(
          rawExpr,
          book: book,
          chapter: chapter,
        ).trim();
        if (expr.isEmpty) {
          cursor = closeIdx + 2;
          continue;
        }
        if (expr == 'key') {
          buffer.write(keyword ?? '');
        } else if (expr == 'page') {
          buffer.write('$page');
        } else if (expr.startsWith('@') ||
            expr.startsWith(r'$.') ||
            expr.startsWith(r'$[') ||
            expr.startsWith('//') ||
            _looksLikeSelectorBranch(expr)) {
          buffer.write(
            LegadoRuleAnalyzer.selectString(node, expr, baseUrl: baseUrl),
          );
        } else {
          final evaluated = await _jsRuntime.evaluateScript(
            script: expr,
            result: node,
            source: source,
            book: book,
            chapter: chapter,
            baseUrl: baseUrl,
            keyword: keyword,
            page: page,
          );
          final text = evaluated?.toString() ?? '';
          if (text != 'null' && text != 'undefined') {
            buffer.write(text);
          }
        }
        cursor = closeIdx + 2;
      }
      final substituted = buffer.toString();

      if (!treatAsSelector) {
        final hashIdx = substituted.indexOf('##');
        if (hashIdx >= 0) {
          return LegadoRuleAnalyzer.selectString(
            substituted.substring(0, hashIdx),
            substituted.substring(hashIdx),
            baseUrl: baseUrl,
          );
        }
        return substituted.trim();
      }

      return LegadoRuleAnalyzer.selectString(
        node,
        substituted,
        baseUrl: baseUrl,
      );
    }

    final alternatives =
        LegadoRuleAnalyzer.splitTopLevelCombinators(working, const <String>['||']);
    for (final alt in alternatives) {
      final branch = alt.trim();
      if (branch.isEmpty) {
        continue;
      }
      if (LegadoRuleAnalyzer.splitTopLevelCombinators(branch, const <String>['%%']).length > 1) {
        final lists = <List<String>>[];
        for (final part
            in LegadoRuleAnalyzer.splitTopLevelCombinators(branch, const <String>['%%'])) {
          final val = await evaluateSingleBranch(part);
          if (val.isNotEmpty) {
            lists.add(val.split('\n'));
          }
        }
        if (lists.isNotEmpty) {
          final maxLen = lists
              .map((l) => l.length)
              .reduce((a, b) => a > b ? a : b);
          final out = <String>[];
          for (var i = 0; i < maxLen; i++) {
            for (final l in lists) {
              if (i < l.length) {
                out.add(l[i]);
              }
            }
          }
          final joined = out.join('\n').trim();
          if (joined.isNotEmpty) {
            return joined;
          }
        }
      } else if (LegadoRuleAnalyzer.splitTopLevelCombinators(branch, const <String>['&&']).length > 1) {
        final parts = <String>[];
        for (final part
            in LegadoRuleAnalyzer.splitTopLevelCombinators(branch, const <String>['&&'])) {
          final val = await evaluateSingleBranch(part);
          if (val.isNotEmpty) {
            parts.add(val);
          }
        }
        final joined = parts.join('\n').trim();
        if (joined.isNotEmpty) {
          return joined;
        }
      } else {
        final single = await evaluateSingleBranch(branch);
        if (single.isNotEmpty) {
          return single;
        }
      }
    }
    return '';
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
      if (LegadoRuleAnalyzer.hasTemplateOrPutGet(trimmed)) {
        return _resolveTemplatesAndPutGet(
          node,
          trimmed,
          source: source,
          book: book,
          chapter: chapter,
          baseUrl: baseUrl,
          keyword: keyword,
          page: page,
        );
      }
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
      templateStringSelector: (ctxNode, segment) => _resolveTemplatesAndPutGet(
        ctxNode,
        segment,
        source: source,
        book: book,
        chapter: chapter,
        baseUrl: baseUrl,
        keyword: keyword,
        page: page,
      ),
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
  }) =>
      _jsRuntime.runWithIsolatedContext(
        () => _searchImpl(source, keyword, page: page),
      );

  Future<List<SearchResultItem>> _searchImpl(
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
  }) =>
      _jsRuntime.runWithIsolatedContext(
        () => _exploreImpl(source, exploreUrl, page: page),
      );

  Future<List<SearchResultItem>> _exploreImpl(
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
          coverUrl: _resolveCoverUrlWithHint(source, baseUrl, coverUrl),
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
  Future<Book> getBookInfo(BookSource source, String bookUrl) =>
      _jsRuntime.runWithIsolatedContext(
        () => _getBookInfoImpl(source, bookUrl),
      );

  Future<Book> _getBookInfoImpl(BookSource source, String bookUrl) async {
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
          expectElements: true,
        );
        if (evaluated is List && evaluated.isNotEmpty) {
          contextNode = evaluated.first;
        } else if (evaluated is Map) {
          contextNode = evaluated;
        } else if (evaluated != null &&
            evaluated.toString().trim().isNotEmpty &&
            evaluated.toString().trim() != 'null') {
          // Keep JSON string results as String so downstream <js> rules like
          // `JSON.parse(result)` work identically to Android Legado, while
          // LegadoRuleAnalyzer still evaluates JSONPath rules on JSON strings.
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

    final bool hasInitRule = initRule != null && initRule.trim().isNotEmpty;
    final bookInfoPage = (!hasInitRule && contextNode is String)
        ? _ParsedPageCache(contextNode)
        : null;
    dynamic nodeFor(String? rule) =>
        bookInfoPage != null ? bookInfoPage.nodeForRule(rule) : contextNode;

    final title = await _selectStringAsync(
      nodeFor(infoRule?.name),
      infoRule?.name,
      source: source,
      book: tempBook,
      baseUrl: finalUrl,
    );
    final author = await _selectStringAsync(
      nodeFor(infoRule?.author),
      infoRule?.author,
      source: source,
      book: tempBook,
      baseUrl: finalUrl,
    );
    final cover = await _selectStringAsync(
      nodeFor(infoRule?.coverUrl),
      infoRule?.coverUrl,
      source: source,
      book: tempBook,
      baseUrl: finalUrl,
    );
    final latest = await _selectStringAsync(
      nodeFor(infoRule?.lastChapter),
      infoRule?.lastChapter,
      source: source,
      book: tempBook,
      baseUrl: finalUrl,
    );
    final intro = await _selectStringAsync(
      nodeFor(infoRule?.intro),
      infoRule?.intro,
      source: source,
      book: tempBook,
      baseUrl: finalUrl,
    );
    final kind = await _selectStringAsync(
      nodeFor(infoRule?.kind),
      infoRule?.kind,
      source: source,
      book: tempBook,
      baseUrl: finalUrl,
    );
    final rawToc = await _selectStringAsync(
      nodeFor(infoRule?.tocUrl),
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
      coverUrl: _resolveCoverUrlWithHint(source, finalUrl, cover),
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
    final candidateToc = source.ruleToc;
    if (_backgroundToc &&
        (candidateToc?.formatJs?.trim().isNotEmpty == true ||
            [
              candidateToc?.chapterList,
              candidateToc?.chapterName,
              candidateToc?.chapterUrl,
              candidateToc?.isVolume,
              candidateToc?.nextTocUrl,
              source.header,
              book.tocUrl,
              book.bookUrl,
              book.originUrl,
            ].any((rule) =>
                LegadoJsRuntime.containsJs(rule) ||
                rule?.contains('{{') == true))) {
      return TocRuleWorker.run(
        source: source,
        book: book,
        runtime: _jsRuntime,
        http: _httpClient,
        cookies: _cookieStore,
        webView: _webViewBridge,
        userAgent: _userAgentStore,
      );
    }
    return _jsRuntime.runWithIsolatedContext(
      () => _getChapterListImpl(source, book),
    );
  }

  Future<List<BookChapter>> _getChapterListImpl(
    BookSource source,
    Book book,
  ) async {
    final ruleToc = source.ruleToc;
    if (ruleToc == null || ruleToc.chapterList == null) {
      throw UnsupportedRuleException(
        'Source "${source.name}" has no ruleToc',
      );
    }

    // Async selectors may resolve immediately and fill the microtask queue.
    // Let the event loop handle input, frames and cancellation on long TOCs.
    const sliceBudget = Duration(milliseconds: 8);
    final slice = Stopwatch()..start();
    Future<void> yieldToFrames() async {
      await Future<void>.delayed(Duration.zero);
      SourceRequestDeadline.check();
      slice.reset();
    }

    var reverseList = false;
    var listRule = ruleToc.chapterList!.trim();
    if (listRule.startsWith('-')) {
      reverseList = true;
      listRule = listRule.substring(1).trim();
    } else if (listRule.startsWith('+')) {
      listRule = listRule.substring(1).trim();
    }

    final tocUrl = book.tocUrl.isNotEmpty
        ? book.tocUrl
        : (book.bookUrl.isNotEmpty
            ? book.bookUrl
            : (book.originUrl.isNotEmpty ? book.originUrl : book.id));
    final request = await _buildRequest(tocUrl, source: source);
    final response = await _sendRequest(request);
    _checkAntiBotResponse(response, request);
    if (response.statusCode >= 400) {
      throw TocHttpStatusException(response.statusCode);
    }
    final firstFinalUrl =
        response.finalUrl.isNotEmpty ? response.finalUrl : request.url;

    Future<List<String>> extractNextUrls(
      _ParsedPageCache pageCache,
      String pageFinalUrl,
    ) async {
      final nextRule = ruleToc.nextTocUrl?.trim() ?? '';
      if (nextRule.isEmpty) {
        return const <String>[];
      }
      final raw = await _selectStringAsync(
        pageCache.nodeForRule(nextRule),
        nextRule,
        source: source,
        book: book,
        baseUrl: pageFinalUrl,
      );
      if (raw.isEmpty) {
        return const <String>[];
      }
      final urls = <String>[];
      for (final line in LineSplitter.split(raw)) {
        final t = line.trim();
        if (t.isEmpty) {
          continue;
        }
        final resolved = LegadoRuleAnalyzer.resolveUrl(pageFinalUrl, t);
        if (resolved.isNotEmpty && resolved != pageFinalUrl) {
          urls.add(resolved);
        }
      }
      return urls;
    }

    Future<void> parsePageChapters(
      _ParsedPageCache pageCache,
      String pageFinalUrl,
      List<({String title, String url, bool isVolume})> out,
    ) async {
      final items = await _selectElementsAsync(
        pageCache.nodeForRule(listRule),
        listRule,
        source: source,
        baseUrl: pageFinalUrl,
      );
      for (final node in items) {
        if (slice.elapsed >= sliceBudget) await yieldToFrames();
        final title = await _selectStringAsync(
          node,
          ruleToc.chapterName,
          source: source,
          book: book,
          baseUrl: pageFinalUrl,
        );
        if (title.isEmpty) {
          continue;
        }
        final rawUrl = await _selectStringAsync(
          node,
          ruleToc.chapterUrl,
          source: source,
          book: book,
          baseUrl: pageFinalUrl,
        );
        final resolvedUrl = rawUrl.isEmpty
            ? pageFinalUrl
            : LegadoRuleAnalyzer.resolveUrl(pageFinalUrl, rawUrl);
        final isVolStr = await _selectStringAsync(
          node,
          ruleToc.isVolume,
          source: source,
          book: book,
          baseUrl: pageFinalUrl,
        );
        out.add(
          (
            title: title,
            url: resolvedUrl,
            isVolume: isVolStr.toLowerCase() == 'true' || isVolStr == '1',
          ),
        );
      }
    }

    final rawChapters = <({String title, String url, bool isVolume})>[];
    final firstPageCache = _ParsedPageCache(response.body);
    await parsePageChapters(firstPageCache, firstFinalUrl, rawChapters);

    final visitedRequests = <String>{?_requestPageKey(request)};
    final parsedPages = <String>{?_responsePageKey(request, firstFinalUrl)};
    final firstNextUrls = await extractNextUrls(firstPageCache, firstFinalUrl);

    Future<(_ParsedPageCache, String)?> loadNextPage(String url) async {
      final nextReq = await _buildRequest(url, source: source);
      final key = _requestPageKey(nextReq);
      if (key == null ||
          parsedPages.contains(key) ||
          !visitedRequests.add(key)) {
        return null;
      }
      final nextRes = await _sendRequest(nextReq);
      _checkAntiBotResponse(nextRes, nextReq);
      if (nextRes.statusCode >= 400) {
        // Never overwrite an existing complete directory with a partial one
        // simply because a subsequent page failed.
        throw TocHttpStatusException(nextRes.statusCode);
      }
      final nextFinal = nextRes.finalUrl.isNotEmpty
          ? nextRes.finalUrl
          : nextReq.url;
      final finalKey = _responsePageKey(nextReq, nextFinal);
      if (finalKey != null && !parsedPages.add(finalKey)) return null;
      final nextPageCache = _ParsedPageCache(nextRes.body);
      await parsePageChapters(nextPageCache, nextFinal, rawChapters);
      return (nextPageCache, nextFinal);
    }

    if (firstNextUrls.length == 1) {
      var nextUrl = firstNextUrls.first;
      for (var i = 0; i < 29 && nextUrl.isNotEmpty; i++) {
        final next = await loadNextPage(nextUrl);
        if (next == null) break;
        final more = await extractNextUrls(next.$1, next.$2);
        nextUrl = more.isNotEmpty ? more.first : '';
      }
    } else {
      for (final nextUrl in firstNextUrls.take(29)) {
        await loadNextPage(nextUrl);
      }
    }

    final ordered =
        reverseList ? rawChapters.reversed.toList(growable: false) : rawChapters;

    final formatJs = ruleToc.formatJs?.trim() ?? '';
    final chapters = <BookChapter>[];
    for (var i = 0; i < ordered.length; i++) {
      if (slice.elapsed >= sliceBudget) await yieldToFrames();
      final entry = ordered[i];
      var chapterTitle = entry.title;
      final candidate = BookChapter(
        id: '${book.id}:$i',
        bookId: book.id,
        index: i,
        title: chapterTitle,
        url: entry.url,
        isVolume: entry.isVolume,
      );
      if (formatJs.isNotEmpty) {
        try {
          final formatted = await _jsRuntime.evaluateScript(
            script: formatJs,
            result: chapterTitle,
            source: source,
            book: book,
            chapter: candidate,
            baseUrl: firstFinalUrl,
            page: i + 1,
          );
          final text = formatted?.toString().trim() ?? '';
          if (text.isNotEmpty && text != 'null' && text != 'undefined') {
            chapterTitle = text;
          }
        } catch (_) {
          // Keep original title if optional formatJs fails.
        }
      }
      chapters.add(
        BookChapter(
          id: candidate.id,
          bookId: book.id,
          index: i,
          title: chapterTitle,
          url: entry.url,
          isVolume: entry.isVolume,
        ),
      );
    }

    SourceRequestDeadline.check();
    return chapters;
  }

  @override
  Future<String> getContent(
    BookSource source,
    Book book,
    BookChapter chapter,
  ) =>
      _jsRuntime.runWithIsolatedContext(
        () => _getContentImpl(source, book, chapter),
      );

  Future<String> _getContentImpl(
    BookSource source,
    Book book,
    BookChapter chapter,
  ) async {
    if (source.isQysg) {
      return _requireQysg().getContent(source, book, chapter);
    }
    final ruleContent = source.ruleContent;
    final contentRule = ruleContent?.content?.trim() ?? '';
    final sourceRegex = ruleContent?.sourceRegex?.trim() ?? '';
    final webJs = ruleContent?.webJs?.trim() ?? '';
    if (contentRule.isEmpty) {
      if ((sourceRegex.isNotEmpty || webJs.isNotEmpty) &&
          _webViewBridge != null) {
        final request = await _buildRequest(chapter.url, source: source);
        final fetched = await _webViewBridge.fetchWithHeadlessWebView(
          url: request.url,
          body: request.body?.toString(),
          headers: request.headers,
          js: webJs.isEmpty ? null : webJs,
          sourceRegex: sourceRegex.isEmpty ? null : sourceRegex,
          timeout: SourceRequestDeadline.limitTransportTimeout(request.timeout)!,
        );
        final candidate = (fetched.matchedResource ?? '').trim();
        if (candidate.isNotEmpty) {
          return candidate;
        }
        if (source.type == BookSourceType.audio ||
            source.type == BookSourceType.video) {
          final extracted = _extractMediaStreamContent(
            fetched.html,
            baseUrl: fetched.finalUrl.isNotEmpty ? fetched.finalUrl : request.url,
          );
          if (extracted.isNotEmpty) {
            return extracted;
          }
        }
      }
      if (source.type == BookSourceType.audio ||
          source.type == BookSourceType.video) {
        final direct = chapter.url.trim();
        if (direct.isNotEmpty) {
          return direct;
        }
      }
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
    final firstFinalUrl =
        response.finalUrl.isNotEmpty ? response.finalUrl : request.url;

    final rawPages = <String>[];
    final visited = <String>{?_requestPageKey(request)};
    final parsedPages = <String>{?_responsePageKey(request, firstFinalUrl)};

    var currentBody = response.body;
    var currentFinalUrl = firstFinalUrl;

    for (var pageIdx = 0; pageIdx < 25; pageIdx++) {
      final pageCache = _ParsedPageCache(currentBody);
      final pageRaw = await _selectStringAsync(
        pageCache.nodeForRule(contentRule),
        contentRule,
        source: source,
        book: book,
        chapter: chapter,
        baseUrl: currentFinalUrl,
      );
      if (pageRaw.isNotEmpty) {
        rawPages.add(pageRaw);
      }

      final nextContentRule = ruleContent?.nextContentUrl?.trim() ?? '';
      // The final iteration parses, but never fetches an unused page.
      if (nextContentRule.isEmpty || pageIdx == 24) {
        break;
      }
      final rawNext = await _selectStringAsync(
        pageCache.nodeForRule(nextContentRule),
        nextContentRule,
        source: source,
        book: book,
        chapter: chapter,
        baseUrl: currentFinalUrl,
      );
      final firstLine = rawNext
          .split('\n')
          .map((l) => l.trim())
          .firstWhere((l) => l.isNotEmpty, orElse: () => '');
      if (firstLine.isEmpty) {
        break;
      }
      final nextUrl = LegadoRuleAnalyzer.resolveUrl(currentFinalUrl, firstLine);
      if (nextUrl.isEmpty) break;
      final nextReq = await _buildRequest(nextUrl, source: source);
      final key = _requestPageKey(nextReq);
      if (key == null || parsedPages.contains(key) || !visited.add(key)) break;
      final nextRes = await _sendRequest(nextReq);
      _checkAntiBotResponse(nextRes, nextReq);
      if (nextRes.statusCode >= 400) {
        break;
      }
      currentFinalUrl = nextRes.finalUrl.isNotEmpty
          ? nextRes.finalUrl
          : nextReq.url;
      final finalKey = _responsePageKey(nextReq, currentFinalUrl);
      if (finalKey != null && !parsedPages.add(finalKey)) break;
      currentBody = nextRes.body;
    }

    final combinedRaw = rawPages.join('\n');
    if (source.type == BookSourceType.manga) {
      return _extractMangaImageUrls(combinedRaw, baseUrl: firstFinalUrl);
    }
    if (source.type == BookSourceType.audio ||
        source.type == BookSourceType.video) {
      return _extractMediaStreamContent(combinedRaw, baseUrl: firstFinalUrl);
    }

    final preservedImages = _preserveImgTagsAsTokens(
      combinedRaw,
      baseUrl: firstFinalUrl,
    );
    var cleaned = LegadoRuleAnalyzer.cleanContentHtml(preservedImages);
    final replaceRegex = ruleContent?.replaceRegex;
    if (replaceRegex != null && replaceRegex.trim().isNotEmpty) {
      cleaned = _applyInlineReplaceRegex(cleaned, replaceRegex.trim());
    }
    return cleaned;
  }

  static final RegExp _imgTagPattern = RegExp(
    r'<img\b([^>]*)/?>',
    caseSensitive: false,
  );

  static String? _extractImgAttribute(String attrs) {
    final optionAware = RegExp(
      r'''(?:data-original|data-src|src)\s*=\s*(?:"([^"]*,\s*\{[\s\S]*?\})"|'([^']*,\s*\{[\s\S]*?\})'|"([^"]*)"|'([^']*)')''',
      caseSensitive: false,
    ).firstMatch(attrs);
    if (optionAware == null) {
      return null;
    }
    for (var g = 1; g <= 4; g++) {
      final val = optionAware.group(g);
      if (val != null && val.trim().isNotEmpty) {
        return val.trim();
      }
    }
    return null;
  }

  static String _resolveMediaUrlPreservingOptions(String baseUrl, String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    final target = MediaStreamTarget.parse(trimmed);
    if (target.url.isEmpty) return '';
    final resolvedUrl = target.url.startsWith('data:')
        ? target.url
        : LegadoRuleAnalyzer.resolveUrl(baseUrl, target.url);
    final commaIdx = trimmed.indexOf(',{');
    if (commaIdx > 0) {
      return '$resolvedUrl${trimmed.substring(commaIdx)}';
    }
    return resolvedUrl;
  }

  static String _preserveImgTagsAsTokens(
    String rawHtml, {
    required String baseUrl,
  }) {
    if (!rawHtml.contains('<img') && !rawHtml.contains('<IMG')) {
      return rawHtml;
    }
    return ParagraphCommentMarker.replaceImgTagsBraceAware(rawHtml, (rawSrc) {
      final trimmedSrc = rawSrc.trim();
      if (trimmedSrc.isEmpty) {
        return '';
      }
      final dp = ParagraphCommentMarker.tryParseDpSrc(trimmedSrc) ??
          ParagraphCommentMarker.tryParseSvgCommentSrc(trimmedSrc) ??
          ParagraphCommentMarker.tryParseChapterReviewSrc(trimmedSrc);
      if (dp != null) {
        return dp.encode();
      }
      if (trimmedSrc.toLowerCase().startsWith('dp:') ||
          ParagraphCommentMarker.isChapterReviewSrc(trimmedSrc) ||
          (trimmedSrc.contains('showCmt(') &&
              DataImageUri.isSvgDataImage(trimmedSrc))) {
        return '';
      }
      final resolved = _resolveMediaUrlPreservingOptions(baseUrl, trimmedSrc);
      if (resolved.isEmpty) {
        return '';
      }
      if (DataImageUri.isSvgDataImage(resolved)) {
        final svgText = DataImageUri.extractSvgText(resolved);
        if (svgText != null && svgText.trim().isNotEmpty) {
          return '\n$svgText\n';
        }
      }
      return '\n[IMG:$resolved]\n';
    });
  }

  static String _extractMediaStreamContent(
    String raw, {
    required String baseUrl,
  }) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return '';
    }
    final tagMatch = RegExp(
      r'''<(?:video|audio|source|iframe)\b[^>]*src\s*=\s*(?:"([^"]*)"|'([^']*)')''',
      caseSensitive: false,
    ).firstMatch(trimmed);
    if (tagMatch != null) {
      final src = (tagMatch.group(1) ?? tagMatch.group(2) ?? '').trim();
      if (src.isNotEmpty) {
        return _resolveMediaUrlPreservingOptions(baseUrl, src);
      }
    }
    final playAttr = RegExp(
      r'''data-play\s*=\s*(?:"([^"]+)"|'([^']+)')''',
      caseSensitive: false,
    ).firstMatch(trimmed);
    if (playAttr != null) {
      final src = (playAttr.group(1) ?? playAttr.group(2) ?? '').trim();
      if (src.isNotEmpty) {
        return _resolveMediaUrlPreservingOptions(baseUrl, src);
      }
    }
    final directHttp = RegExp(
      r'https?://[^\s"\x27<>]+(?:,\s*\{[^\r\n<>]*\})?',
    ).firstMatch(trimmed);
    if (directHttp != null) {
      return directHttp.group(0)!.trim();
    }
    return LegadoRuleAnalyzer.cleanContentHtml(trimmed);
  }

  static String _extractMangaImageUrls(
    String rawHtmlOrUrls, {
    required String baseUrl,
  }) {
    final urls = <String>[];
    final seen = <String>{};
    void addCandidate(String rawSrc) {
      final resolved = _resolveMediaUrlPreservingOptions(baseUrl, rawSrc);
      if (resolved.isNotEmpty && seen.add(resolved)) {
        urls.add(resolved);
      }
    }

    if (rawHtmlOrUrls.contains('<img') || rawHtmlOrUrls.contains('<IMG')) {
      for (final match in _imgTagPattern.allMatches(rawHtmlOrUrls)) {
        final rawSrc = _extractImgAttribute(match.group(1) ?? '');
        if (rawSrc != null && !rawSrc.startsWith('dp:')) {
          addCandidate(rawSrc);
        }
      }
      if (urls.isEmpty) {
        final doc = html_parser.parse(rawHtmlOrUrls);
        for (final img in doc.querySelectorAll('img')) {
          final rawSrc = img.attributes['data-original'] ??
              img.attributes['data-src'] ??
              img.attributes['src'] ??
              '';
          if (rawSrc.trim().isNotEmpty) {
            addCandidate(rawSrc.trim());
          }
        }
      }
    }
    if (urls.isNotEmpty) {
      return urls.join('\n');
    }
    for (final line in LineSplitter.split(rawHtmlOrUrls)) {
      final trimmed = line.trim();
      if (trimmed.isNotEmpty) {
        addCandidate(trimmed);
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
