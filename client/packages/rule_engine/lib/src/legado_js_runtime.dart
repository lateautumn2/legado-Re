import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:core_domain/core_domain.dart';
import 'package:core_network/core_network.dart';
import 'package:crypto/crypto.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;
import 'package:rule_engine/src/cached_source_js.dart';
import 'package:rule_engine/src/qysg_executor_port.dart';
import 'package:rule_engine/src/rule_analyzer.dart';
import 'package:rule_engine/src/source_executor.dart';
import 'package:rule_engine/src/symmetric_crypto.dart';

class LoginScriptExecutionResult {
  const LoginScriptExecutionResult({
    this.value,
    this.updatedVariable,
    this.updatedUiData,
    this.refreshUi = false,
    this.refreshExplore = false,
    this.toasts = const <String>[],
  });

  final dynamic value;
  final String? updatedVariable;
  final Map<String, String>? updatedUiData;
  final bool refreshUi;
  final bool refreshExplore;
  final List<String> toasts;
}

class TocBindingSnapshot {
  const TocBindingSnapshot(this.cache, this.context, this.variables, this.login);

  final Map<String, String> cache;
  final Map<String, String> context;
  final Map<String, String> variables;
  final Map<String, String> login;
}

class LegadoJsRuntime {
  LegadoJsRuntime({
    HttpClientPort? httpClient,
    CookieStorePort? cookieStore,
    WebViewBridgePort? webViewBridge,
    void Function(String message)? onLog,
    SourceJsCompilationCache? compilationCache,
    Map<String, String>? initialCacheStore,
    Map<String, String>? initialLoginInfoStore,
    void Function(Map<String, String> cache)? onCacheChanged,
    void Function(Map<String, String> loginInfo)? onLoginInfoChanged,
  })  : _httpClient = httpClient,
        _cookieStore = cookieStore,
        _webViewBridge = webViewBridge,
        _onLog = onLog,
        _compilationCache = compilationCache,
        _onCacheChanged = onCacheChanged,
        _onLoginInfoChanged = onLoginInfoChanged {
    if (initialCacheStore != null && initialCacheStore.isNotEmpty) {
      _cacheStore.addAll(initialCacheStore);
    }
    if (initialLoginInfoStore != null && initialLoginInfoStore.isNotEmpty) {
      _loginInfoStore.addAll(initialLoginInfoStore);
    }
  }

  static final Object _contextVarsZoneKey = Object();
  static final Object _preloadedCookieHostsZoneKey = Object();
  static const String _cacheNsSeparator = '\u0000';
  static const int _maxCandidateHostsCacheEntries = 16;
  static const int _maxPreparedLibrariesEntries = 16;
  static const int _maxPreparedLibrariesChars = 2 * 1024 * 1024;

  final HttpClientPort? _httpClient;
  final CookieStorePort? _cookieStore;
  final WebViewBridgePort? _webViewBridge;
  final void Function(String message)? _onLog;
  final SourceJsCompilationCache? _compilationCache;
  final void Function(Map<String, String> cache)? _onCacheChanged;
  final void Function(Map<String, String> loginInfo)? _onLoginInfoChanged;
  final Map<String, String> _cacheStore = <String, String>{};
  final Map<String, String> _memoryCacheStore = <String, String>{};
  final Map<String, String> _contextStore = <String, String>{};
  final Map<String, String> _runtimeVariables = <String, String>{};
  final Map<String, String> _loginInfoStore = <String, String>{};
  final _preparedLibraries = <String, ({String code, Set<String> asyncFns})>{};
  int _preparedLibrariesChars = 0;
  final _candidateHostsCache =
      <String, ({String variable, String jsLib, List<String> hosts})>{};

  Set<String>? get _activePreloadedCookieHosts {
    final scoped = Zone.current[_preloadedCookieHostsZoneKey];
    if (scoped is Set<String>) {
      return scoped;
    }
    return null;
  }

  void _invalidatePreloadedCookieHost(String? rawTarget) {
    final preloaded = _activePreloadedCookieHosts;
    if (preloaded == null || preloaded.isEmpty) {
      return;
    }
    if (rawTarget == null || rawTarget.trim().isEmpty) {
      preloaded.clear();
      return;
    }
    final uri = _tryParseCookieUri(rawTarget);
    if (uri != null && uri.host.isNotEmpty) {
      preloaded.remove(uri.host.toLowerCase());
    }
  }

  Map<String, String> get _activeContextStore {
    final scoped = Zone.current[_contextVarsZoneKey];
    if (scoped is Map<String, String>) {
      return scoped;
    }
    return _contextStore;
  }

  /// Runs [action] inside an isolated request-level `contextVars` map so
  /// concurrent executions using `@put`/`@get` or `java.put`/`java.get` never
  /// overwrite each other across async suspension points.
  Future<T> runWithIsolatedContext<T>(
    Future<T> Function() action, {
    Map<String, String>? initialContext,
  }) {
    final inherited = Zone.current[_contextVarsZoneKey];
    if (inherited is Map<String, String> && initialContext == null) {
      return action();
    }
    final store = <String, String>{
      ..._contextStore,
      if (initialContext != null) ...initialContext,
    };
    return runZoned(
      action,
      zoneValues: <Object, Object>{
        _contextVarsZoneKey: store,
        _preloadedCookieHostsZoneKey: <String>{},
      },
    );
  }

  String _scopedCacheKey(BookSource? source, String rawKey) {
    final ns = source?.url.trim() ?? '';
    if (ns.isEmpty) {
      return rawKey;
    }
    return '$ns$_cacheNsSeparator$rawKey';
  }

  void _notifyCacheChanged() {
    _onCacheChanged?.call(Map<String, String>.unmodifiable(_cacheStore));
  }

  void _notifyLoginInfoChanged() {
    _onLoginInfoChanged?.call(
      Map<String, String>.unmodifiable(_loginInfoStore),
    );
  }

  Map<String, String> exportCacheStore() =>
      Map<String, String>.unmodifiable(_cacheStore);

  Map<String, String> exportLoginInfoStore() =>
      Map<String, String>.unmodifiable(_loginInfoStore);

  ({String code, Set<String> asyncFns}) _prepareLibrary(String source) {
    // Large jsLibs are repeated for every chapter field. Only reuse normalized
    // source text, never VM state, script results, login state or callbacks.
    final cached = _preparedLibraries.remove(source);
    if (cached != null) {
      _preparedLibraries[source] = cached;
      return cached;
    }
    final prepared = _rewriteAsyncJs(_normalizeTemplateEscapes(source));
    final entryChars = source.length + prepared.code.length;
    if (entryChars > _maxPreparedLibrariesChars) {
      return prepared;
    }
    while (_preparedLibraries.isNotEmpty &&
        (_preparedLibraries.length >= _maxPreparedLibrariesEntries ||
            _preparedLibrariesChars + entryChars > _maxPreparedLibrariesChars)) {
      final oldestKey = _preparedLibraries.keys.first;
      final oldest = _preparedLibraries.remove(oldestKey)!;
      _preparedLibrariesChars -= oldestKey.length + oldest.code.length;
    }
    _preparedLibraries[source] = prepared;
    _preparedLibrariesChars += entryChars;
    return prepared;
  }

  TocBindingSnapshot snapshotTocBindings(String sourceUrl, String bookId) {
    final cachePrefix = '$sourceUrl$_cacheNsSeparator';
    return TocBindingSnapshot(
      Map.fromEntries(_cacheStore.entries.where((entry) =>
          entry.key.startsWith(cachePrefix) ||
          !entry.key.contains(_cacheNsSeparator))),
      Map.of(_activeContextStore),
      Map.fromEntries(_runtimeVariables.entries.where((entry) =>
          entry.key.startsWith('$sourceUrl:') ||
          entry.key.startsWith('book:$bookId:') ||
          entry.key == 'loginHeader:$sourceUrl')),
      {if (_loginInfoStore.containsKey(sourceUrl))
        sourceUrl: _loginInfoStore[sourceUrl]!},
    );
  }

  void restoreTocBindings(TocBindingSnapshot snapshot) {
    _cacheStore.addAll(snapshot.cache);
    _activeContextStore.addAll(snapshot.context);
    _runtimeVariables.addAll(snapshot.variables);
    _loginInfoStore.addAll(snapshot.login);
  }

  void mergeTocBindings(TocBindingSnapshot before, TocBindingSnapshot after) {
    bool merge(
      Map<String, String> target,
      Map<String, String> original,
      Map<String, String> next,
    ) {
      var changed = false;
      for (final key in {...original.keys, ...next.keys}) {
        if (original[key] == next[key] || target[key] != original[key]) continue;
        final value = next[key];
        if (value == null) {
          if (target.remove(key) != null) {
            changed = true;
          }
        } else {
          target[key] = value;
          changed = true;
        }
      }
      return changed;
    }

    final cacheChanged = merge(_cacheStore, before.cache, after.cache);
    merge(_activeContextStore, before.context, after.context);
    merge(_runtimeVariables, before.variables, after.variables);
    final loginChanged = merge(_loginInfoStore, before.login, after.login);
    if (cacheChanged) {
      _notifyCacheChanged();
    }
    if (loginChanged) {
      _notifyLoginInfoChanged();
    }
  }

  String getContextVar(String key) => _activeContextStore[key] ?? '';

  void putContextVar(String key, String value) {
    _activeContextStore[key] = value;
  }

  static const Set<String> _asyncJavaMethodNames = <String>{
    'ajax',
    'ajaxAll',
    'post',
    'connect',
    'webView',
    'webViewGetSource',
    'webViewGetOverrideUrl',
    'startBrowser',
    'startBrowserAwait',
    'startBrowserDp',
    'showBrowser',
    'showReadingBrowser',
    'openUrl',
    'open',
  };
  static final RegExp _jvmOnlyPattern = RegExp(
    r'\b(?:java\.lang\.Thread|java\.lang\.Runtime|java\.lang\.Process|java\.io\.File|javax\.crypto|android\.|dalvik\.)\b',
  );
  static final RegExp _jsBlockTagPattern = RegExp(
    r'<js>([\s\S]*?)</js>',
    caseSensitive: false,
  );
  static final RegExp _atJsPattern = RegExp(
    r'@js:',
    caseSensitive: false,
  );
  static final RegExp _placeholderPattern = RegExp(r'\{\{([^}]+)\}\}');

  static bool containsJs(String? text) {
    if (text == null || text.isEmpty) {
      return false;
    }
    return _atJsPattern.hasMatch(text) || _jsBlockTagPattern.hasMatch(text);
  }

  static void _collectCandidateHostsFromText(
    String? raw,
    Set<String> out, {
    int limit = 24,
  }) {
    if (raw == null || raw.isEmpty || out.length >= limit) {
      return;
    }
    for (final match
        in RegExp(r'https?://[A-Za-z0-9._\-]+(?::\d+)?').allMatches(raw)) {
      if (out.length >= limit) {
        break;
      }
      final u = match.group(0);
      if (u != null && u.isNotEmpty) {
        out.add(u);
      }
    }
  }

  List<String> _cachedSourceCandidateHosts(BookSource source) {
    final variable = source.variable;
    final jsLib = source.jsLib ?? '';
    final key = source.url;
    final cached = _candidateHostsCache.remove(key);
    if (cached != null &&
        cached.variable == variable &&
        cached.jsLib == jsLib) {
      _candidateHostsCache[key] = cached;
      return cached.hosts;
    }
    final extracted = <String>{};
    _collectCandidateHostsFromText(variable, extracted);
    _collectCandidateHostsFromText(jsLib, extracted);
    final hosts = extracted.toList(growable: false);
    while (_candidateHostsCache.length >= _maxCandidateHostsCacheEntries) {
      _candidateHostsCache.remove(_candidateHostsCache.keys.first);
    }
    _candidateHostsCache[key] = (
      variable: variable,
      jsLib: jsLib,
      hosts: hosts,
    );
    return hosts;
  }

  Future<void> _preloadCookies(
    BookSource? source,
    String baseUrl, {
    bool forceRefresh = false,
  }) async {
    final store = _cookieStore;
    if (store == null) {
      return;
    }
    if (forceRefresh) {
      _invalidatePreloadedCookieHost(baseUrl);
    }
    final candidates = <String>{
      if (baseUrl.isNotEmpty) baseUrl,
      if (source != null && source.url.isNotEmpty) source.url,
    };
    if (source != null) {
      for (final host in _cachedSourceCandidateHosts(source)) {
        if (candidates.length >= 24) break;
        candidates.add(host);
      }
    }
    final preloadedHosts = _activePreloadedCookieHosts;
    for (final raw in candidates) {
      final normalized = DioHttpClient.normalizeUrlScheme(raw);
      var uri = Uri.tryParse(normalized);
      if ((uri == null || !uri.hasScheme || uri.host.isEmpty) &&
          !normalized.contains('://') &&
          normalized.contains('.')) {
        uri = Uri.tryParse('https://$normalized');
      }
      if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
        continue;
      }
      final hostKey = uri.host.toLowerCase();
      if (!forceRefresh &&
          preloadedHosts != null &&
          preloadedHosts.contains(hostKey)) {
        continue;
      }
      final map = await store.loadCookies(uri);
      preloadedHosts?.add(hostKey);
      if (map.isNotEmpty) {
        final cookieHeader = map.entries
            .map((e) => '${e.key}=${e.value}')
            .join('; ');
        _runtimeVariables['cookie:$raw'] = cookieHeader;
        _runtimeVariables['cookie:$hostKey'] = cookieHeader;
        for (final entry in map.entries) {
          _runtimeVariables['cookieKey:$hostKey:${entry.key}'] = entry.value;
          _runtimeVariables['cookieKey:$raw:${entry.key}'] = entry.value;
        }
      }
    }
  }

  static Uri? _tryParseCookieUri(String target) {
    final normalized = DioHttpClient.normalizeUrlScheme(target.trim());
    if (normalized.isEmpty) {
      return null;
    }
    final direct = Uri.tryParse(normalized);
    if (direct != null && direct.hasScheme && direct.host.isNotEmpty) {
      return direct;
    }
    if (!normalized.contains('://') && !normalized.contains(' ')) {
      return Uri.tryParse('https://$normalized');
    }
    return null;
  }

  String _readCookieSync(Object? rawTarget) {
    final key = rawTarget?.toString().trim() ?? '';
    if (key.isEmpty) {
      return '';
    }
    final direct = _runtimeVariables['cookie:$key'];
    if (direct != null && direct.isNotEmpty) {
      return direct;
    }
    final uri = _tryParseCookieUri(key);
    if (uri != null && uri.host.isNotEmpty) {
      final byHost = _runtimeVariables['cookie:${uri.host.toLowerCase()}'];
      if (byHost != null && byHost.isNotEmpty) {
        return byHost;
      }
    }
    return '';
  }

  String _readCookieKeySync(Object? rawTarget, Object? cookieName) {
    final name = cookieName?.toString().trim() ?? '';
    if (name.isEmpty) {
      return _readCookieSync(rawTarget);
    }
    final key = rawTarget?.toString().trim() ?? '';
    final direct = _runtimeVariables['cookieKey:$key:$name'];
    if (direct != null && direct.isNotEmpty) {
      return direct;
    }
    final uri = _tryParseCookieUri(key);
    if (uri != null && uri.host.isNotEmpty) {
      final byHost =
          _runtimeVariables['cookieKey:${uri.host.toLowerCase()}:$name'];
      if (byHost != null && byHost.isNotEmpty) {
        return byHost;
      }
    }
    final full = _readCookieSync(rawTarget);
    for (final part in full.split(';')) {
      final eq = part.indexOf('=');
      if (eq > 0 && part.substring(0, eq).trim() == name) {
        return part.substring(eq + 1).trim();
      }
    }
    return '';
  }

  void _writeCookieSync(Object? rawTarget, String cookieStr) {
    final target = rawTarget?.toString().trim() ?? '';
    if (target.isEmpty) {
      return;
    }
    _runtimeVariables['cookie:$target'] = cookieStr;
    final uri = _tryParseCookieUri(target);
    final map = <String, String>{};
    for (final part in cookieStr.split(';')) {
      final eq = part.indexOf('=');
      if (eq > 0) {
        final name = part.substring(0, eq).trim();
        final value = part.substring(eq + 1).trim();
        if (name.isNotEmpty) {
          map[name] = value;
        }
      }
    }
    if (uri != null && uri.host.isNotEmpty) {
      final host = uri.host.toLowerCase();
      _invalidatePreloadedCookieHost(host);
      _runtimeVariables['cookie:$host'] = cookieStr;
      for (final entry in map.entries) {
        _runtimeVariables['cookieKey:$host:${entry.key}'] = entry.value;
        _runtimeVariables['cookieKey:$target:${entry.key}'] = entry.value;
      }
      if (_cookieStore != null && map.isNotEmpty) {
        unawaited(_cookieStore.saveCookies(uri, map).catchError((_) {}));
      }
    }
  }

  Future<LoginScriptExecutionResult> evaluateLoginScript({
    required BookSource source,
    required String action,
    required Map<String, String> formValues,
    Book? book,
    BookChapter? chapter,
    void Function(String variable)? onVariableChanged,
  }) async {
    final loginJs = source.loginJs ?? '';
    final combined = loginJs.isEmpty ? action : '$loginJs\n$action';
    String? latestVar;
    Map<String, String>? updatedUiData;
    var refreshUi = false;
    var refreshExplore = false;
    final toasts = <String>[];

    final existingLogin = <String, dynamic>{};
    final storedLogin = _loginInfoStore[source.url];
    if (storedLogin != null && storedLogin.trim().startsWith('{')) {
      try {
        final decoded = jsonDecode(storedLogin);
        if (decoded is Map) {
          for (final entry in decoded.entries) {
            if (entry.key != null) {
              existingLogin[entry.key.toString()] = entry.value;
            }
          }
        }
      } catch (_) {}
    }
    for (final entry in formValues.entries) {
      if (entry.value.isNotEmpty || !existingLogin.containsKey(entry.key)) {
        existingLogin[entry.key] = entry.value;
      }
    }
    final initialLoginJson =
        existingLogin.isEmpty ? '{}' : jsonEncode(existingLogin);

    final value = await evaluateScript(
      script: combined,
      result: Map<String, String>.from(formValues),
      source: source,
      book: book,
      chapter: chapter,
      baseUrl: source.url,
      initialLoginInfo: initialLoginJson,
      infoMapValues: formValues,
      onVariableChanged: (nextVar) {
        latestVar = nextVar;
        onVariableChanged?.call(nextVar);
      },
      onLoginInfoChanged: (nextLogin) {
        if (_loginInfoStore[source.url] != nextLogin) {
          _loginInfoStore[source.url] = nextLogin;
          _notifyLoginInfoChanged();
        }
      },
      onToast: toasts.add,
      onUpLoginData: (data) {
        updatedUiData = data;
      },
      onReLoginView: () {
        refreshUi = true;
      },
      onRefreshExplore: () {
        refreshExplore = true;
      },
    );

    return LoginScriptExecutionResult(
      value: value,
      updatedVariable: latestVar,
      updatedUiData: updatedUiData,
      refreshUi: refreshUi,
      refreshExplore: refreshExplore,
      toasts: toasts,
    );
  }

  static bool _hasJvmOnlyCode(String script) {
    if (!_jvmOnlyPattern.hasMatch(script)) {
      return false;
    }
    final mask = _computeCodeMask(script);
    final codeOnly = StringBuffer();
    for (var i = 0; i < script.length; i++) {
      codeOnly.write(mask[i] == _maskCode ? script[i] : ' ');
    }
    return _jvmOnlyPattern.hasMatch(codeOnly.toString());
  }

  Future<dynamic> evaluateScript({
    required String script,
    dynamic result,
    BookSource? source,
    Book? book,
    BookChapter? chapter,
    String baseUrl = '',
    String? keyword,
    int page = 1,
    String? initialLoginInfo,
    Map<String, String>? infoMapValues,
    void Function(String variable)? onVariableChanged,
    void Function(String loginInfo)? onLoginInfoChanged,
    void Function(String message)? onToast,
    void Function(Map<String, String> data)? onUpLoginData,
    void Function()? onReLoginView,
    void Function()? onRefreshExplore,
  }) async {
    final trimmed = script.trim();
    if (trimmed.isEmpty) {
      return result;
    }
    if (_hasJvmOnlyCode(trimmed)) {
      throw const UnsupportedRuleException(
        'JVM-only Java class invocation requires remote proxy',
      );
    }

    await _preloadCookies(source, baseUrl);
    final cachedWebViewUa = _webViewBridge != null
        ? await _webViewBridge.getDefaultUserAgent()
        : DioHttpClient.defaultUserAgent;

    // One tick per source-script evaluation prevents adjacent interpreter
    // initializations from monopolizing Flutter's merged Android UI thread.
    if (SourceRequestDeadline.isActive) {
      await Future<void>.delayed(Duration.zero);
      SourceRequestDeadline.check();
    }
    final cache = _compilationCache;
    final SourceJsEngine interpreter = cache == null
        ? StandardSourceJsEngine()
        : CachedSourceJsEngine(cache: cache);
    try {
      return await _evaluatePreparedScript(
        interpreter: interpreter,
        trimmed: trimmed,
        result: result,
        source: source,
        book: book,
        chapter: chapter,
        baseUrl: baseUrl,
        keyword: keyword,
        page: page,
        initialLoginInfo: initialLoginInfo,
        infoMapValues: infoMapValues,
        onVariableChanged: onVariableChanged,
        onLoginInfoChanged: onLoginInfoChanged,
        onToast: onToast,
        onUpLoginData: onUpLoginData,
        onReLoginView: onReLoginView,
        onRefreshExplore: onRefreshExplore,
        cachedWebViewUa: cachedWebViewUa,
      );
    } finally {
      interpreter.dispose();
    }
  }

  Future<dynamic> _evaluatePreparedScript({
    required SourceJsEngine interpreter,
    required String trimmed,
    required dynamic result,
    required BookSource? source,
    required Book? book,
    required BookChapter? chapter,
    required String baseUrl,
    required String? keyword,
    required int page,
    required String? initialLoginInfo,
    required Map<String, String>? infoMapValues,
    required void Function(String variable)? onVariableChanged,
    required void Function(String loginInfo)? onLoginInfoChanged,
    required void Function(String message)? onToast,
    required void Function(Map<String, String> data)? onUpLoginData,
    required void Function()? onReLoginView,
    required void Function()? onRefreshExplore,
    required String cachedWebViewUa,
  }) async {
    final domRegistry = <dom.Element>[];
    final bytesRegistry = <Uint8List>[];
    var currentContent = result;
    var effectiveBaseUrl = baseUrl;
    var currentSourceVar = source?.variable ?? '';
    final sourceKey = source?.url ?? baseUrl;
    var currentLoginInfo =
        initialLoginInfo ?? _loginInfoStore[sourceKey] ?? '{}';
    AntiBotChallengeException? lastChallenge;
    var openedInteractiveBrowser = false;

    int registerDomElement(dom.Element element) {
      final id = domRegistry.length;
      domRegistry.add(element);
      return id;
    }

    dom.Element? resolveDomElement(Object? rawId) {
      final id = rawId is num ? rawId.toInt() : int.tryParse('$rawId');
      if (id == null || id < 0 || id >= domRegistry.length) {
        return null;
      }
      return domRegistry[id];
    }

    int registerBytes(Uint8List data) {
      final id = bytesRegistry.length;
      bytesRegistry.add(data);
      return id;
    }

    Uint8List? resolveBytesToken(Object? raw) {
      if (raw is Uint8List) return raw;
      int? id;
      if (raw is Map && raw['__legadoBytesId'] != null) {
        final rawId = raw['__legadoBytesId'];
        id = rawId is num ? rawId.toInt() : int.tryParse('$rawId');
      } else if (raw is String && raw.startsWith('__legadoBytesId:')) {
        id = int.tryParse(raw.substring('__legadoBytesId:'.length));
      }
      if (id != null && id >= 0 && id < bytesRegistry.length) {
        return bytesRegistry[id];
      }
      return null;
    }

    Uint8List coerceCryptoBytes(Object? raw) {
      final token = resolveBytesToken(raw);
      if (token != null) return token;
      if (raw is List<int>) return Uint8List.fromList(raw);
      if (raw is List) {
        return Uint8List.fromList(
          raw.map((e) => e is num ? e.toInt() & 0xFF : 0).toList(growable: false),
        );
      }
      return Uint8List.fromList(utf8.encode(raw?.toString() ?? ''));
    }

    interpreter.onMessage('__http__', (dynamic args) async {
      final list = args is List ? args : <dynamic>[args];
      final op = list.isNotEmpty ? list[0]?.toString() ?? 'ajax' : 'ajax';
      final rawUrl = list.length > 1 ? list[1]?.toString() ?? '' : '';
      final client = _httpClient;
      if (client == null && _webViewBridge == null) {
        throw const UnsupportedRuleException(
          'HttpClientPort is not configured for JS network calls',
        );
      }
      final effectiveBase =
          effectiveBaseUrl.isNotEmpty ? effectiveBaseUrl : (source?.url ?? '');
      final targetUrl = LegadoRuleAnalyzer.resolveUrl(effectiveBase, rawUrl);
      final safeHeaderJson = containsJs(source?.header) ? null : source?.header;

      Future<NetworkResponse> dispatchReq(NetworkRequest req) async {
        SourceRequestDeadline.check();
        if (req.useWebView && _webViewBridge != null) {
          final fetched = await _webViewBridge.fetchWithHeadlessWebView(
            url: req.url,
            body: req.body?.toString(),
            headers: req.headers,
            timeout: SourceRequestDeadline.limitTransportTimeout(req.timeout)!,
          );
          return NetworkResponse(
            statusCode: 200,
            body: fetched.html,
            finalUrl: fetched.finalUrl.isNotEmpty ? fetched.finalUrl : req.url,
          );
        }
        if (client == null) {
          throw const UnsupportedRuleException(
            'HttpClientPort is not configured for JS network calls',
          );
        }
        return client.send(req);
      }

      if (op == 'ajaxAll') {
        final rawUrls = list.length > 1 && list[1] is List
            ? (list[1] as List).map((e) => e?.toString() ?? '').toList()
            : <String>[if (rawUrl.isNotEmpty) rawUrl];
        const maxConcurrency = 6;
        final results = List<Map<String, Object?>>.filled(
          rawUrls.length,
          const <String, Object?>{
            '__legadoHttpResponse': true,
            'body': '',
            'url': '',
            'code': 0,
            'headers': <String, String>{},
            'cookies': '',
          },
        );
        var nextIndex = 0;
        Future<void> worker() async {
          while (nextIndex < rawUrls.length) {
            final idx = nextIndex++;
            final itemUrl = rawUrls[idx].trim();
            if (itemUrl.isEmpty) continue;
            try {
              final resolved = LegadoRuleAnalyzer.resolveUrl(
                effectiveBase,
                itemUrl,
              );
              final req = LegadoRuleAnalyzer.parseRequestUrl(
                resolved,
                baseUrl: effectiveBase,
                sourceHeaderJson: safeHeaderJson,
              );
              final resp = await dispatchReq(
                NetworkRequest(
                  url: req.url,
                  method: req.method,
                  headers: req.headers,
                  body: req.body,
                  charset: req.charset,
                  timeout: const Duration(seconds: 20),
                  useWebView: req.useWebView,
                ),
              );
              final finalUrl =
                  resp.finalUrl.isNotEmpty ? resp.finalUrl : resolved;
              await _preloadCookies(source, finalUrl, forceRefresh: true);
              results[idx] = <String, Object?>{
                '__legadoHttpResponse': true,
                'body': resp.body,
                'url': finalUrl,
                'code': resp.statusCode,
                'headers': resp.headers,
                'cookies': resp.headers['set-cookie'] ?? '',
              };
            } catch (_) {
              results[idx] = <String, Object?>{
                '__legadoHttpResponse': true,
                'body': '',
                'url': itemUrl,
                'code': 0,
                'headers': const <String, String>{},
                'cookies': '',
              };
            }
          }
        }
        final workerCount = rawUrls.length < maxConcurrency
            ? rawUrls.length
            : maxConcurrency;
        await Future.wait(
          List<Future<void>>.generate(workerCount, (_) => worker()),
        );
        return results;
      }

      NetworkResponse res;
      if (op == 'post') {
        final body = list.length > 2 ? list[2] : '';
        final headers = _toStringMap(list.length > 3 ? list[3] : null);
        res = await dispatchReq(
          NetworkRequest(
            url: targetUrl,
            method: 'POST',
            headers: headers,
            body: body is Map ? jsonEncode(body) : body?.toString() ?? '',
            timeout: const Duration(seconds: 20),
          ),
        );
      } else if (op == 'get') {
        final headers = _toStringMap(list.length > 2 ? list[2] : null);
        res = await dispatchReq(
          NetworkRequest(
            url: targetUrl,
            method: 'GET',
            headers: headers,
            timeout: const Duration(seconds: 20),
          ),
        );
      } else {
        final req = LegadoRuleAnalyzer.parseRequestUrl(
          targetUrl,
          baseUrl: effectiveBase,
          sourceHeaderJson: safeHeaderJson,
        );
        res = await dispatchReq(
          NetworkRequest(
            url: req.url,
            method: req.method,
            headers: req.headers,
            body: req.body,
            charset: req.charset,
            timeout: const Duration(seconds: 20),
            useWebView: req.useWebView,
          ),
        );
      }

      final resolvedFinalUrl =
          res.finalUrl.isNotEmpty ? res.finalUrl : targetUrl;
      await _preloadCookies(source, resolvedFinalUrl, forceRefresh: true);
      if (QysgBridgeHelpers.isAntiBotChallenge(
        statusCode: res.statusCode,
        headers: res.headers,
        body: res.body,
      )) {
        lastChallenge = AntiBotChallengeException(
          '目标站点触发人机验证 / Cloudflare 防护 (${res.statusCode})',
          challengeUrl: resolvedFinalUrl,
          statusCode: res.statusCode,
        );
      }

      if (op == 'ajax') {
        return res.body;
      }
      return <String, Object?>{
        '__legadoHttpResponse': true,
        'body': res.body,
        'url': resolvedFinalUrl,
        'code': res.statusCode,
        'headers': res.headers,
        'cookies': res.headers['set-cookie'] ?? '',
      };
    });

    interpreter.onMessage('__webview__', (dynamic args) async {
      final bridge = _webViewBridge;
      if (bridge == null) {
        return '';
      }
      SourceRequestDeadline.check();
      final list = args is List ? args : <dynamic>[args];
      final op = list.isNotEmpty ? (list[0]?.toString() ?? 'webView') : 'webView';
      final htmlArg = list.length > 1 ? list[1]?.toString() : null;
      final urlArg = list.length > 2 ? list[2]?.toString() ?? '' : '';
      final ruleArg = list.length > 3 ? list[3]?.toString() : null;
      final targetUrl = LegadoRuleAnalyzer.resolveUrl(
        baseUrl.isNotEmpty ? baseUrl : (source?.url ?? ''),
        urlArg,
      );
      final webViewTimeout = SourceRequestDeadline.limitTransportTimeout(
            const Duration(seconds: 20),
          ) ??
          const Duration(seconds: 20);
      if (op == 'webViewGetSource') {
        final res = await bridge.fetchWithHeadlessWebView(
          url: targetUrl,
          html: (htmlArg == null || htmlArg.isEmpty) ? null : htmlArg,
          sourceRegex: (ruleArg == null || ruleArg.isEmpty) ? null : ruleArg,
          timeout: webViewTimeout,
        );
        return res.matchedResource ?? res.html;
      }
      if (op == 'webViewGetOverrideUrl') {
        final res = await bridge.fetchWithHeadlessWebView(
          url: targetUrl,
          html: (htmlArg == null || htmlArg.isEmpty) ? null : htmlArg,
          overrideUrlRegex:
              (ruleArg == null || ruleArg.isEmpty) ? null : ruleArg,
          timeout: webViewTimeout,
        );
        return res.matchedResource ?? res.html;
      }
      final res = await bridge.fetchWithHeadlessWebView(
        url: targetUrl,
        html: (htmlArg == null || htmlArg.isEmpty) ? null : htmlArg,
        js: (ruleArg == null || ruleArg.isEmpty) ? null : ruleArg,
        timeout: webViewTimeout,
      );
      return res.html;
    });

    interpreter.onMessage('__browser__', (dynamic args) async {
      final bridge = _webViewBridge;
      if (bridge == null) {
        return '';
      }
      final list = args is List ? args : <dynamic>[args];
      final op = list.isNotEmpty ? (list[0]?.toString() ?? 'browser') : 'browser';
      final rawUrl = list.length > 1 ? (list[1]?.toString() ?? '') : '';
      final rawTitle = list.length > 2 ? (list[2]?.toString() ?? '') : '';
      final title = rawTitle.isNotEmpty ? rawTitle : '浏览器验证';
      var candidateUrl = rawUrl.trim();
      if (op == 'open' && candidateUrl.isEmpty && source != null && source.hasWebLoginUrl) {
        candidateUrl = source.loginUrl!.trim();
      }
      if (candidateUrl.isEmpty) {
        return '';
      }
      final candidateTrimmed = candidateUrl.trim();
      final targetUrl = candidateTrimmed.toLowerCase().startsWith('data:')
          ? candidateTrimmed
          : LegadoRuleAnalyzer.resolveUrl(
              baseUrl.isNotEmpty ? baseUrl : (source?.url ?? ''),
              candidateTrimmed,
            );
      openedInteractiveBrowser = true;
      final res = await bridge.openInteractiveBrowser(
        url: targetUrl,
        title: title,
      );
      if (!targetUrl.toLowerCase().startsWith('data:')) {
        await _preloadCookies(source, targetUrl);
      }
      if (op == 'startBrowserAwait') {
        return <String, Object?>{
          '__legadoHttpResponse': true,
          'body': res.html,
          'url': res.finalUrl.isNotEmpty ? res.finalUrl : targetUrl,
          'code': 200,
          'headers': const <String, String>{},
          'cookies': '',
        };
      }
      return res.html;
    });

    interpreter.setGlobal('__dom_parse', ([Object? html]) {
      final doc = html_parser.parse(html?.toString() ?? '');
      final root = doc.body ?? doc.documentElement;
      if (root == null) {
        return -1;
      }
      return registerDomElement(root);
    });

    interpreter.setGlobal('__dom_select', ([Object? rawId, Object? selector]) {
      final elem = resolveDomElement(rawId);
      final rule = selector?.toString().trim() ?? '';
      if (elem == null || rule.isEmpty) {
        return <int>[];
      }
      final matched = containsJs(rule)
          ? <dynamic>[]
          : LegadoRuleAnalyzer.selectElements(elem, rule);
      final ids = <int>[];
      for (final node in matched) {
        if (node is dom.Element) {
          ids.add(registerDomElement(node));
        }
      }
      if (ids.isEmpty && !rule.startsWith('@')) {
        try {
          for (final node in elem.querySelectorAll(rule)) {
            ids.add(registerDomElement(node));
          }
        } catch (_) {}
      }
      return ids;
    });

    interpreter.setGlobal('__dom_attr', ([Object? rawId, Object? attr]) {
      final elem = resolveDomElement(rawId);
      final name = attr?.toString().trim() ?? '';
      if (elem == null || name.isEmpty) {
        return '';
      }
      if (name.startsWith('abs:')) {
        final actualAttr = name.substring(4);
        final rawVal = elem.attributes[actualAttr] ?? '';
        if (rawVal.isEmpty) {
          return '';
        }
        final base = effectiveBaseUrl.isNotEmpty
            ? effectiveBaseUrl
            : (source?.url ?? '');
        return LegadoRuleAnalyzer.resolveUrl(base, rawVal);
      }
      return elem.attributes[name] ?? '';
    });

    interpreter.setGlobal('__dom_text', ([Object? rawId]) {
      final elem = resolveDomElement(rawId);
      return elem?.text ?? '';
    });

    interpreter.setGlobal('__dom_ownText', ([Object? rawId]) {
      final elem = resolveDomElement(rawId);
      if (elem == null) {
        return '';
      }
      final buf = StringBuffer();
      for (final node in elem.nodes) {
        if (node.nodeType == dom.Node.TEXT_NODE) {
          buf.write(node.text ?? '');
        }
      }
      return buf.toString();
    });

    interpreter.setGlobal('__dom_html', ([Object? rawId]) {
      return resolveDomElement(rawId)?.innerHtml ?? '';
    });

    interpreter.setGlobal('__dom_outerHtml', ([Object? rawId]) {
      return resolveDomElement(rawId)?.outerHtml ?? '';
    });

    interpreter.setGlobal('__dom_children', ([Object? rawId]) {
      final elem = resolveDomElement(rawId);
      if (elem == null) {
        return <int>[];
      }
      return elem.children.map(registerDomElement).toList(growable: false);
    });

    interpreter.setGlobal('__dom_tagName', ([Object? rawId]) {
      return resolveDomElement(rawId)?.localName ?? '';
    });

    interpreter.setGlobal('__dom_getElements', ([Object? rule]) {
      final ruleText = rule?.toString() ?? '';
      final selected = containsJs(ruleText)
          ? <dynamic>[]
          : LegadoRuleAnalyzer.selectElements(currentContent, ruleText);
      if (selected.isEmpty) {
        return <String, Object?>{'domIds': <int>[]};
      }
      if (selected.every((e) => e is dom.Element)) {
        final ids = selected
            .cast<dom.Element>()
            .map(registerDomElement)
            .toList(growable: false);
        return <String, Object?>{'domIds': ids};
      }
      return selected.map(_stringifyDynamic).toList(growable: false);
    });

    interpreter.setGlobal('baseUrl', baseUrl);
    interpreter.setGlobal('key', keyword ?? '');
    interpreter.setGlobal('page', page);

    interpreter.setGlobal('source', <String, Object?>{
      'getKey': () => source?.url ?? '',
      'getTag': () => source?.name ?? '',
      'bookSourceName': source?.name ?? '',
      'bookSourceUrl': source?.url ?? '',
      'loginUi': source?.loginUi ?? '',
      'getVariable': () => currentSourceVar,
      'setVariable': ([Object? val]) {
        currentSourceVar = val?.toString() ?? '';
        onVariableChanged?.call(currentSourceVar);
        return currentSourceVar;
      },
      'putVariable': ([Object? val]) {
        currentSourceVar = val?.toString() ?? '';
        onVariableChanged?.call(currentSourceVar);
        return currentSourceVar;
      },
      'getLoginInfo': () => currentLoginInfo,
      'putLoginInfo': ([Object? val]) {
        currentLoginInfo = val?.toString() ?? '{}';
        if (sourceKey.isNotEmpty && _loginInfoStore[sourceKey] != currentLoginInfo) {
          _loginInfoStore[sourceKey] = currentLoginInfo;
          _notifyLoginInfoChanged();
        }
        onLoginInfoChanged?.call(currentLoginInfo);
        return currentLoginInfo;
      },
      'removeLoginInfo': () {
        currentLoginInfo = '{}';
        if (sourceKey.isNotEmpty && _loginInfoStore.remove(sourceKey) != null) {
          _notifyLoginInfoChanged();
        }
        onLoginInfoChanged?.call('{}');
        return true;
      },
      'getLoginHeader': () =>
          _runtimeVariables['loginHeader:${source?.url ?? ''}'] ??
          source?.header ??
          '',
      'putLoginHeader': ([Object? headerStr]) {
        final raw = headerStr?.toString() ?? '';
        _runtimeVariables['loginHeader:${source?.url ?? ''}'] = raw;
        try {
          final decoded = jsonDecode(raw);
          if (decoded is Map) {
            final cookieVal = decoded['Cookie'] ?? decoded['cookie'];
            if (cookieVal != null && cookieVal.toString().isNotEmpty) {
              _writeCookieSync(source?.url ?? baseUrl, cookieVal.toString());
            }
          }
        } catch (_) {}
        return raw;
      },
      'removeLoginHeader': () {
        _runtimeVariables.remove('loginHeader:${source?.url ?? ''}');
        return true;
      },
      'refreshExplore': () {
        onRefreshExplore?.call();
        return true;
      },
      'get': ([Object? k]) =>
          _runtimeVariables['${source?.url ?? ''}:${k ?? ''}'] ?? '',
      'put': ([Object? k, Object? v]) {
        final val = v?.toString() ?? '';
        _runtimeVariables['${source?.url ?? ''}:${k ?? ''}'] = val;
        return val;
      },
    });

    interpreter.setGlobal('book', <String, Object?>{
      'name': book?.title ?? '',
      'author': book?.author ?? '',
      'coverUrl': book?.coverUrl ?? '',
      'bookUrl': book?.bookUrl ?? '',
      'tocUrl': book?.tocUrl ?? '',
      'origin': book?.sourceUrl ?? source?.url ?? '',
      'durChapterIndex': book?.currentChapterIndex ?? 0,
      'durChapterTitle': book?.currentChapterTitle ?? '',
      'order': 0,
      'imageStyle': 'TEXT',
      'readConfig': <String, Object?>{'useReplaceRule': null},
      'setUseReplaceRule': ([Object? v]) => v,
      'getVariable': ([Object? k]) =>
          _runtimeVariables['book:${book?.id ?? ''}:${k ?? 'var'}'] ?? '',
      'putVariable': ([Object? k, Object? v]) {
        final val = v?.toString() ?? '';
        _runtimeVariables['book:${book?.id ?? ''}:${k ?? 'var'}'] = val;
        return val;
      },
      'setVariable': ([Object? k, Object? v]) {
        final val = v?.toString() ?? '';
        _runtimeVariables['book:${book?.id ?? ''}:${k ?? 'var'}'] = val;
        return val;
      },
    });

    interpreter.setGlobal('chapter', <String, Object?>{
      'title': chapter?.title ?? '',
      'url': chapter?.url ?? '',
      'index': chapter?.index ?? 0,
    });

    interpreter.setGlobal('cookie', <String, Object?>{
      'getCookie': ([Object? url]) => _readCookieSync(url),
      'getKey': ([Object? url, Object? key]) => _readCookieKeySync(url, key),
      'removeCookie': ([Object? url]) {
        final target = url?.toString().trim() ?? '';
        _runtimeVariables.remove('cookie:$target');
        _runtimeVariables.removeWhere(
          (k, _) => k.startsWith('cookieKey:$target:'),
        );
        final uri = _tryParseCookieUri(target);
        if (uri != null && uri.host.isNotEmpty) {
          final hostLower = uri.host.toLowerCase();
          _invalidatePreloadedCookieHost(hostLower);
          _runtimeVariables.remove('cookie:$hostLower');
          _runtimeVariables.removeWhere(
            (k, _) => k.startsWith('cookieKey:$hostLower:'),
          );
          final store = _cookieStore;
          if (store != null) {
            unawaited(store.removeCookies(uri).catchError((_) {}));
          }
        }
        return true;
      },
      'setCookie': ([Object? url, Object? value]) {
        final str = value?.toString() ?? '';
        _writeCookieSync(url, str);
        return str;
      },
    });

    interpreter.setGlobal('cache', <String, Object?>{
      'get': ([Object? k]) {
        final scoped = _scopedCacheKey(source, k?.toString() ?? '');
        return _cacheStore[scoped];
      },
      'put': ([Object? k, Object? v]) {
        final scoped = _scopedCacheKey(source, k?.toString() ?? '');
        final val = v?.toString() ?? '';
        _cacheStore[scoped] = val;
        _memoryCacheStore[scoped] = val;
        _notifyCacheChanged();
        return val;
      },
      'delete': ([Object? k]) {
        final scoped = _scopedCacheKey(source, k?.toString() ?? '');
        final removed = _cacheStore.remove(scoped) != null;
        _memoryCacheStore.remove(scoped);
        if (removed) {
          _notifyCacheChanged();
        }
        return true;
      },
      'getFromMemory': ([Object? k]) {
        final scoped = _scopedCacheKey(source, k?.toString() ?? '');
        return _memoryCacheStore[scoped] ?? _cacheStore[scoped];
      },
      'putMemory': ([Object? k, Object? v]) {
        final scoped = _scopedCacheKey(source, k?.toString() ?? '');
        final val = v?.toString() ?? '';
        _memoryCacheStore[scoped] = val;
        return val;
      },
    });

    interpreter.setGlobal('java', <String, Object?>{
      'base64Encode': ([Object? s]) =>
          base64Encode(utf8.encode(s?.toString() ?? '')),
      'base64Decode': ([Object? s]) {
        try {
          return utf8.decode(base64Decode((s?.toString() ?? '').trim()));
        } catch (_) {
          return '';
        }
      },
      'base64DecodeToByteArray': ([Object? s]) {
        try {
          final cleaned = (s?.toString() ?? '').replaceAll(RegExp(r'\s+'), '');
          final decoded = base64Decode(cleaned);
          return <String, Object?>{'__legadoBytesId': registerBytes(decoded)};
        } catch (_) {
          return <String, Object?>{'__legadoBytesId': registerBytes(Uint8List(0))};
        }
      },
      '__symmetricCryptoOp': ([
        Object? opRaw,
        Object? transformationRaw,
        Object? keyRaw,
        Object? ivRaw,
        Object? dataRaw,
      ]) {
        final op = opRaw?.toString() ?? 'decrypt';
        final crypto = SymmetricCrypto(
          transformation: transformationRaw?.toString() ?? 'AES/ECB/PKCS5Padding',
          key: coerceCryptoBytes(keyRaw),
          iv: ivRaw == null ? null : coerceCryptoBytes(ivRaw),
        );
        if (op == 'encrypt') {
          final out = crypto.encryptBytes(coerceCryptoBytes(dataRaw));
          return <String, Object?>{'__legadoBytesId': registerBytes(out)};
        }
        if (op == 'encryptBase64') {
          final out = crypto.encryptBytes(coerceCryptoBytes(dataRaw));
          return base64Encode(out);
        }
        if (op == 'decryptBase64') {
          final rawStr = (dataRaw?.toString() ?? '').replaceAll(RegExp(r'\s+'), '');
          final out = crypto.decryptBytes(base64Decode(rawStr));
          return <String, Object?>{'__legadoBytesId': registerBytes(out)};
        }
        if (op == 'decryptStr') {
          final input = dataRaw is String
              ? base64Decode(dataRaw.replaceAll(RegExp(r'\s+'), ''))
              : coerceCryptoBytes(dataRaw);
          return utf8.decode(crypto.decryptBytes(input), allowMalformed: true);
        }
        final out = crypto.decryptBytes(coerceCryptoBytes(dataRaw));
        return <String, Object?>{'__legadoBytesId': registerBytes(out)};
      },
      'strToBytes': ([Object? s, Object? charset]) =>
          utf8.encode(s?.toString() ?? ''),
      'bytesToStr': ([Object? raw, Object? charset]) {
        if (raw is List) {
          final bytes = raw
              .map((e) => e is num ? e.toInt() & 0xFF : 0)
              .toList(growable: false);
          return utf8.decode(bytes, allowMalformed: true);
        }
        return raw?.toString() ?? '';
      },
      'hexEncodeToString': ([Object? s]) => utf8
          .encode(s?.toString() ?? '')
          .map((b) => b.toRadixString(16).padLeft(2, '0'))
          .join(),
      'hexDecodeToString': ([Object? hex]) =>
          _hexDecode(hex?.toString() ?? ''),
      'md5Encode': ([Object? s]) =>
          md5.convert(utf8.encode(s?.toString() ?? '')).toString(),
      'md5Encode16': ([Object? s]) {
        final hash = md5.convert(utf8.encode(s?.toString() ?? '')).toString();
        return hash.length >= 24 ? hash.substring(8, 24) : hash;
      },
      'encodeURI': ([Object? s]) => Uri.encodeComponent(s?.toString() ?? ''),
      'decodeURI': ([Object? s]) {
        try {
          return Uri.decodeComponent(s?.toString() ?? '');
        } catch (_) {
          return s?.toString() ?? '';
        }
      },
      'toURL': ([Object? rawUrl, Object? customBase]) =>
          LegadoRuleAnalyzer.resolveUrl(
            customBase?.toString().isNotEmpty == true
                ? customBase.toString()
                : (effectiveBaseUrl.isNotEmpty
                    ? effectiveBaseUrl
                    : (source?.url ?? '')),
            rawUrl?.toString() ?? '',
          ),
      'htmlFormat': ([Object? html]) =>
          LegadoRuleAnalyzer.cleanContentHtml(html?.toString() ?? ''),
      'timeFormat': ([Object? ms]) => _formatTimestamp(ms),
      'androidId': () =>
          'legado-android-${(source?.url ?? "app").hashCode.abs()}',
      'put': ([Object? k, Object? v]) {
        final val = v?.toString() ?? '';
        _activeContextStore[k?.toString() ?? ''] = val;
        return val;
      },
      'get': ([Object? k]) => _activeContextStore[k?.toString() ?? ''] ?? '',
      'getCookie': ([Object? tag, Object? key]) =>
          _readCookieKeySync(tag, key),
      'log': ([Object? msg]) {
        final text = msg?.toString() ?? '';
        _onLog?.call(text);
        return text;
      },
      'toast': ([Object? msg]) {
        final text = msg?.toString() ?? '';
        _onLog?.call('[toast] $text');
        onToast?.call(text);
        return text;
      },
      'longToast': ([Object? msg]) {
        final text = msg?.toString() ?? '';
        _onLog?.call('[toast] $text');
        onToast?.call(text);
        return text;
      },
      'copyText': ([Object? text]) => text?.toString() ?? '',
      'upLoginData': ([Object? raw]) {
        if (raw is Map) {
          onUpLoginData?.call(<String, String>{
            for (final entry in raw.entries)
              if (entry.key != null)
                entry.key.toString(): entry.value?.toString() ?? '',
          });
        }
        return true;
      },
      'reLoginView': ([Object? deltaUp]) {
        onReLoginView?.call();
        return true;
      },
      'refreshExplore': () {
        onRefreshExplore?.call();
        return true;
      },
      'getWebViewUA': () => cachedWebViewUa,
      'refreshTocUrl': () => '',
      'setContent': ([Object? content, Object? newBaseUrl]) {
        currentContent = content;
        final nextBase = newBaseUrl?.toString().trim() ?? '';
        if (nextBase.isNotEmpty) {
          effectiveBaseUrl = nextBase;
        }
        return _sanitizeForJs(content);
      },
      'getString': ([Object? rule]) => LegadoRuleAnalyzer.selectString(
        currentContent,
        rule?.toString(),
        baseUrl: effectiveBaseUrl,
      ),
      'getStringList': ([Object? rule]) => LegadoRuleAnalyzer.selectElements(
        currentContent,
        rule?.toString(),
      ).map(_stringifyDynamic).toList(growable: false),
      'getElements': ([Object? rule]) => LegadoRuleAnalyzer.selectElements(
        currentContent,
        rule?.toString(),
      )
          .map((e) => e is dom.Element ? e.outerHtml : e.toString())
          .toList(growable: false),
    });

    interpreter.eval(_bootstrapJsShims);

    if (infoMapValues != null && infoMapValues.isNotEmpty) {
      interpreter.setGlobal('__legadoInfoInit', infoMapValues);
      interpreter.eval('var infoMap = new __JavaHashMap(__legadoInfoInit);');
    } else {
      interpreter.eval('var infoMap = source.getLoginInfoMap();');
    }

    if (result is Uint8List) {
      final bytesId = registerBytes(result);
      interpreter.setGlobal(
        'result',
        <String, Object?>{'__legadoBytesId': bytesId},
      );
      interpreter.setGlobal('src', effectiveBaseUrl);
    } else if (result is dom.Element) {
      final rootId = registerDomElement(result);
      interpreter.eval('var result = new __JsoupElement($rootId); var src = result;');
    } else if (result is dom.Document) {
      final root = result.body ?? result.documentElement;
      if (root != null) {
        final rootId = registerDomElement(root);
        interpreter.eval(
          'var result = new __JsoupElement($rootId); var src = result;',
        );
      } else {
        interpreter.setGlobal('result', '');
        interpreter.setGlobal('src', '');
      }
    } else {
      final sanitized = _sanitizeForJs(result);
      interpreter.setGlobal('result', sanitized);
      interpreter.setGlobal('src', sanitized);
    }

    final jsLib = source?.jsLib?.trim() ?? '';
    var jsLibAsyncFns = const <String>{};
    if (jsLib.isNotEmpty && !jsLib.startsWith('{') && !jsLib.startsWith('[')) {
      try {
        final rewrittenLib = _prepareLibrary(jsLib);
        jsLibAsyncFns = rewrittenLib.asyncFns;
        interpreter.eval(rewrittenLib.code);
      } catch (err) {
        _onLog?.call('[jsLib error] $err');
      }
    }

    final safeTrimmed = _normalizeTemplateEscapes(trimmed);
    final needsAsync = _needsAsyncExecution(safeTrimmed, jsLibAsyncFns);

    try {
      dynamic out;
      if (needsAsync) {
        final rewritten = _rewriteAsyncJs(
          safeTrimmed,
          initialAsyncFns: jsLibAsyncFns,
        );
        final wrapped = _wrapAsyncBody(
          rewritten.code,
          hasTopLevelReturn: _hasTopLevelReturn(rewritten.code),
        );
        out = await interpreter.evalAsyncToDart(wrapped);
      } else if (_hasTopLevelReturn(safeTrimmed)) {
        out = interpreter.evalToDart('(function() {\n$safeTrimmed\n})();');
      } else {
        out = interpreter.evalToDart(safeTrimmed);
      }

      if (out == null) {
        out = interpreter.getGlobal('result');
      }
      final unwrapped = _unwrapJsReturn(out, domRegistry, bytesRegistry);
      if (lastChallenge != null &&
          !openedInteractiveBrowser &&
          _isEmptyJsOutput(unwrapped)) {
        throw lastChallenge!;
      }
      return unwrapped;
    } on AntiBotChallengeException {
      rethrow;
    } catch (error) {
      if (lastChallenge != null && !openedInteractiveBrowser) {
        throw lastChallenge!;
      }
      throw UnsupportedRuleException('JS rule execution failed: $error');
    }
  }

  static final RegExp _simpleSymmetricCoverPattern = RegExp(
    r'''^(?:return\s+)?java\.createSymmetricCrypto\(\s*(['"])([^'"]+)\1\s*,\s*(['"])([^'"]*)\3(?:\s*,\s*(['"])([^'"]*)\5)?\s*\)\.(decrypt|encrypt)\(\s*result\s*\)\s*;?\s*$''',
    dotAll: true,
  );

  static String _stripJsWrapper(String raw) {
    final trimmed = raw.trim();
    final lower = trimmed.toLowerCase();
    if (lower.startsWith('@js:')) {
      return trimmed.substring(4).trim();
    }
    if (lower.startsWith('<js>')) {
      final end = lower.lastIndexOf('</js>');
      if (end > 4) {
        return trimmed.substring(4, end).trim();
      }
    }
    return trimmed;
  }

  /// Decrypts cover image bytes using a Legado 3.0 `coverDecodeJs` rule.
  ///
  /// Uses a fast zero-VM path for the common literal
  /// `java.createSymmetricCrypto(transformation, key, iv).decrypt(result)` form
  /// and falls back to executing the rule inside [LegadoJsRuntime] with an
  /// opaque `result` byte handle for arbitrary JS expressions.
  Future<Uint8List?> decryptCoverBytes(
    BookSource source,
    String imageUrl,
    Uint8List bytes,
  ) async {
    final rawRule = source.coverDecodeJs?.trim() ?? '';
    if (rawRule.isEmpty) {
      return bytes;
    }
    final script = _stripJsWrapper(rawRule);
    if (script.isEmpty) {
      return bytes;
    }
    final fastMatch = _simpleSymmetricCoverPattern.firstMatch(script);
    if (fastMatch != null) {
      try {
        final transformation = fastMatch.group(2)!;
        final key = fastMatch.group(4)!;
        final iv = fastMatch.group(6);
        final op = fastMatch.group(7)!;
        final crypto = SymmetricCrypto(
          transformation: transformation,
          key: key,
          iv: iv,
        );
        return op == 'encrypt'
            ? crypto.encryptBytes(bytes)
            : crypto.decryptBytes(bytes);
      } catch (err) {
        _onLog?.call('[coverDecodeJs error] $err');
        return null;
      }
    }

    try {
      final out = await evaluateScript(
        script: script,
        source: source,
        result: bytes,
        baseUrl: imageUrl,
      );
      if (out == null) return null;
      if (out is Uint8List) return out;
      if (out is List<int>) return Uint8List.fromList(out);
      if (out is List) {
        return Uint8List.fromList(
          out.map((e) => e is num ? e.toInt() & 0xFF : 0).toList(growable: false),
        );
      }
      if (out is String) {
        var cleaned = out.trim();
        if (cleaned.isEmpty) return null;
        final commaIdx = cleaned.indexOf(',');
        if (cleaned.startsWith('data:') && commaIdx > 0) {
          cleaned = cleaned.substring(commaIdx + 1);
        }
        cleaned = cleaned.replaceAll(RegExp(r'\s+'), '');
        return base64Decode(cleaned);
      }
      return null;
    } catch (err) {
      _onLog?.call('[coverDecodeJs error] $err');
      return null;
    }
  }

  static bool _isEmptyJsOutput(dynamic value) {
    if (value == null) {
      return true;
    }
    if (value is String) {
      final t = value.trim();
      return t.isEmpty || t == '[]' || t == '{}' || t == 'null';
    }
    if (value is List) {
      return value.isEmpty;
    }
    if (value is Map) {
      return value.isEmpty;
    }
    return false;
  }

  static const String _bootstrapJsShims = r'''
    function __HttpResponse(raw) {
      if (raw && typeof raw === 'object' && raw.__legadoHttpResponse) {
        this._body = raw.body == null ? '' : String(raw.body);
        this._url = raw.url == null ? '' : String(raw.url);
        this._code = typeof raw.code === 'number' ? raw.code : Number(raw.code || 0);
        this._headers = raw.headers || {};
        this._cookies = raw.cookies == null ? '' : String(raw.cookies);
      } else {
        this._body = raw == null ? '' : String(raw);
        this._url = '';
        this._code = 200;
        this._headers = {};
        this._cookies = '';
      }
    }
    __HttpResponse.prototype.body = function() { return this._body; };
    __HttpResponse.prototype.url = function() { return this._url; };
    __HttpResponse.prototype.finalUrl = function() { return this._url; };
    __HttpResponse.prototype.code = function() { return this._code; };
    __HttpResponse.prototype.statusCode = function() { return this._code; };
    __HttpResponse.prototype.headers = function() { return this._headers; };
    __HttpResponse.prototype.header = function(name) {
      if (!name) return '';
      var target = String(name).toLowerCase();
      var keys = Object.keys(this._headers || {});
      for (var i = 0; i < keys.length; i++) {
        if (keys[i].toLowerCase() === target) return this._headers[keys[i]];
      }
      return '';
    };
    __HttpResponse.prototype.cookies = function() { return this._cookies; };
    __HttpResponse.prototype.toString = function() { return this._body; };

    function __unwrapBytesArg(v) {
      if (v && typeof v === 'object' && v.__legadoBytesId != null) {
        return '__legadoBytesId:' + String(v.__legadoBytesId);
      }
      return v;
    }
    function __SymmetricCrypto(transformation, key, iv) {
      this._transformation = String(transformation == null ? 'AES/ECB/PKCS5Padding' : transformation);
      this._key = key;
      this._iv = iv == null ? null : iv;
    }
    __SymmetricCrypto.prototype.decrypt = function(data) {
      return java.__symmetricCryptoOp('decrypt', this._transformation, __unwrapBytesArg(this._key), __unwrapBytesArg(this._iv), __unwrapBytesArg(data));
    };
    __SymmetricCrypto.prototype.encrypt = function(data) {
      return java.__symmetricCryptoOp('encrypt', this._transformation, __unwrapBytesArg(this._key), __unwrapBytesArg(this._iv), __unwrapBytesArg(data));
    };
    __SymmetricCrypto.prototype.decryptStr = function(data) {
      return java.__symmetricCryptoOp('decryptStr', this._transformation, __unwrapBytesArg(this._key), __unwrapBytesArg(this._iv), __unwrapBytesArg(data));
    };
    __SymmetricCrypto.prototype.decryptBase64 = function(data) {
      return java.__symmetricCryptoOp('decryptBase64', this._transformation, __unwrapBytesArg(this._key), __unwrapBytesArg(this._iv), __unwrapBytesArg(data));
    };
    __SymmetricCrypto.prototype.encryptBase64 = function(data) {
      return java.__symmetricCryptoOp('encryptBase64', this._transformation, __unwrapBytesArg(this._key), __unwrapBytesArg(this._iv), __unwrapBytesArg(data));
    };
    java.createSymmetricCrypto = function(transformation, key, iv) {
      return new __SymmetricCrypto(transformation, key, iv);
    };

    java.ajax = function(u) { return sendMessageAsync('__http__', 'ajax', String(u == null ? '' : u)); };
    java.ajaxAll = function(urls) {
      var list = Array.isArray(urls) ? urls.map(function(u) { return String(u == null ? '' : u); }) : (urls == null ? [] : [String(urls)]);
      return Promise.resolve(sendMessageAsync('__http__', 'ajaxAll', list)).then(function(arr) {
        if (!Array.isArray(arr)) return [];
        return arr.map(function(r) { return new __HttpResponse(r); });
      });
    };
    java.post = function(u, b, h) {
      return Promise.resolve(sendMessageAsync('__http__', 'post', String(u == null ? '' : u), b == null ? '' : b, h || {})).then(function(r) {
        return new __HttpResponse(r);
      });
    };
    java.connect = function(u) {
      return Promise.resolve(sendMessageAsync('__http__', 'connect', String(u == null ? '' : u))).then(function(r) {
        return new __HttpResponse(r);
      });
    };
    java.webView = function(html, url, js) { return sendMessageAsync('__webview__', 'webView', html == null ? '' : String(html), url == null ? '' : String(url), js == null ? '' : String(js)); };
    java.webViewGetSource = function(html, url, regex) { return sendMessageAsync('__webview__', 'webViewGetSource', html == null ? '' : String(html), url == null ? '' : String(url), regex == null ? '' : String(regex)); };
    java.webViewGetOverrideUrl = function(html, url, regex) { return sendMessageAsync('__webview__', 'webViewGetOverrideUrl', html == null ? '' : String(html), url == null ? '' : String(url), regex == null ? '' : String(regex)); };
    java.startBrowser = function(url, title) { return sendMessageAsync('__browser__', 'startBrowser', url == null ? '' : String(url), title == null ? '' : String(title)); };
    java.startBrowserAwait = function(url, title) {
      return Promise.resolve(sendMessageAsync('__browser__', 'startBrowserAwait', url == null ? '' : String(url), title == null ? '' : String(title))).then(function(r) {
        return new __HttpResponse(r);
      });
    };
    java.startBrowserDp = function(url, title) { return sendMessageAsync('__browser__', 'startBrowserDp', url == null ? '' : String(url), title == null ? '' : String(title)); };
    java.showBrowser = function(url, html, preloadJs, config) { return sendMessageAsync('__browser__', 'showBrowser', url == null ? '' : String(url), source.getTag() || '网页登录'); };
    java.showReadingBrowser = function(url, title) { return sendMessageAsync('__browser__', 'showReadingBrowser', url == null ? '' : String(url), title == null ? '' : String(title)); };
    java.openUrl = function(url, title) { return sendMessageAsync('__browser__', 'openUrl', url == null ? '' : String(url), title == null ? '' : String(title)); };
    java.open = function(name, url, title, origin) { return sendMessageAsync('__browser__', name == 'login' ? 'open' : 'openUrl', url == null ? '' : String(url), title == null ? '' : String(title)); };
    java.searchBook = function(key, origin) { java.log('[searchBook] ' + String(key || '')); return true; };
    var __origTimeFormat = java.timeFormat;
    java.timeFormat = function(v) {
      if (v instanceof Date) v = v.getTime();
      return __origTimeFormat(v);
    };

    function __JavaArrayList(init) {
      this.__legadoArrayList = true;
      this._items = Array.isArray(init) ? init.slice() : [];
    }
    __JavaArrayList.prototype.add = function(item) { this._items.push(item); return true; };
    __JavaArrayList.prototype.addAll = function(other) {
      var list = other && other._items ? other._items : (Array.isArray(other) ? other : []);
      for (var i = 0; i < list.length; i++) this._items.push(list[i]);
      return true;
    };
    __JavaArrayList.prototype.get = function(i) { return this._items[i]; };
    __JavaArrayList.prototype.set = function(i, v) { var old = this._items[i]; this._items[i] = v; return old; };
    __JavaArrayList.prototype.size = function() { return this._items.length; };
    __JavaArrayList.prototype.isEmpty = function() { return this._items.length === 0; };
    __JavaArrayList.prototype.contains = function(v) { return this._items.indexOf(v) >= 0; };
    __JavaArrayList.prototype.indexOf = function(v) { return this._items.indexOf(v); };
    __JavaArrayList.prototype.clear = function() { this._items = []; };
    __JavaArrayList.prototype.toArray = function() { return this._items.slice(); };

    function __JavaHashMap(initObj) {
      this._map = {};
      if (initObj && typeof initObj === 'object') {
        var ks = Object.keys(initObj);
        for (var i = 0; i < ks.length; i++) {
          var k = ks[i];
          this._map[k] = initObj[k];
          if (k !== '_map' && typeof this[k] !== 'function') {
            this[k] = initObj[k];
          }
        }
      }
    }
    __JavaHashMap.prototype.put = function(k, v) {
      var ks = String(k);
      this._map[ks] = v;
      if (ks !== '_map' && typeof this[ks] !== 'function') this[ks] = v;
      return v;
    };
    __JavaHashMap.prototype.get = function(k) { return this._map[String(k)]; };
    __JavaHashMap.prototype.containsKey = function(k) { return Object.prototype.hasOwnProperty.call(this._map, String(k)); };
    __JavaHashMap.prototype.keySet = function() {
      var keys = Object.keys(this._map);
      return {
        iterator: function() {
          var idx = 0;
          return {
            hasNext: function() { return idx < keys.length; },
            next: function() { return keys[idx++]; }
          };
        }
      };
    };

    source.getLoginInfoMap = function() {
      var parsed = {};
      try {
        var vObj = JSON.parse(String(source.getVariable() || ''));
        if (vObj && typeof vObj === 'object') {
          var vKeys = Object.keys(vObj);
          for (var vi = 0; vi < vKeys.length; vi++) parsed[vKeys[vi]] = vObj[vKeys[vi]];
        }
      } catch (e) {}
      try {
        var lObj = JSON.parse(String(source.getLoginInfo() || ''));
        if (lObj && typeof lObj === 'object') {
          var lKeys = Object.keys(lObj);
          for (var li = 0; li < lKeys.length; li++) parsed[lKeys[li]] = lObj[lKeys[li]];
        }
      } catch (e) {}
      return new __JavaHashMap(parsed);
    };
    source.getLoginHeaderMap = function() {
      var raw = String(source.getLoginHeader() || '');
      var parsed = {};
      try {
        var obj = JSON.parse(raw);
        if (obj && typeof obj === 'object') parsed = obj;
      } catch (e) {}
      return new __JavaHashMap(parsed);
    };

    function __JsoupElement(id) {
      this.__legadoDomId = Number(id);
    }
    __JsoupElement.prototype.select = function(css) {
      return new __JsoupElements(__dom_select(this.__legadoDomId, String(css == null ? '' : css)));
    };
    __JsoupElement.prototype.attr = function(name) {
      return __dom_attr(this.__legadoDomId, String(name == null ? '' : name));
    };
    __JsoupElement.prototype.text = function() {
      return __dom_text(this.__legadoDomId);
    };
    __JsoupElement.prototype.ownText = function() {
      return __dom_ownText(this.__legadoDomId);
    };
    __JsoupElement.prototype.html = function() {
      return __dom_html(this.__legadoDomId);
    };
    __JsoupElement.prototype.outerHtml = function() {
      return __dom_outerHtml(this.__legadoDomId);
    };
    __JsoupElement.prototype.children = function() {
      return new __JsoupElements(__dom_children(this.__legadoDomId));
    };
    __JsoupElement.prototype.tagName = function() {
      return __dom_tagName(this.__legadoDomId);
    };
    __JsoupElement.prototype.toString = function() {
      return __dom_outerHtml(this.__legadoDomId);
    };

    function __JsoupElements(ids) {
      this.__legadoDomIds = Array.isArray(ids) ? ids : [];
      this.length = this.__legadoDomIds.length;
    }
    __JsoupElements.prototype.size = function() { return this.__legadoDomIds.length; };
    __JsoupElements.prototype.isEmpty = function() { return this.__legadoDomIds.length === 0; };
    __JsoupElements.prototype.get = function(i) {
      if (i < 0 || i >= this.__legadoDomIds.length) return null;
      return new __JsoupElement(this.__legadoDomIds[i]);
    };
    __JsoupElements.prototype.first = function() {
      return this.__legadoDomIds.length > 0 ? new __JsoupElement(this.__legadoDomIds[0]) : null;
    };
    __JsoupElements.prototype.last = function() {
      return this.__legadoDomIds.length > 0 ? new __JsoupElement(this.__legadoDomIds[this.__legadoDomIds.length - 1]) : null;
    };
    __JsoupElements.prototype.select = function(css) {
      var merged = [];
      for (var i = 0; i < this.__legadoDomIds.length; i++) {
        var sub = __dom_select(this.__legadoDomIds[i], String(css == null ? '' : css));
        for (var j = 0; j < sub.length; j++) merged.push(sub[j]);
      }
      return new __JsoupElements(merged);
    };
    __JsoupElements.prototype.attr = function(name) {
      return this.__legadoDomIds.length > 0 ? __dom_attr(this.__legadoDomIds[0], String(name == null ? '' : name)) : '';
    };
    __JsoupElements.prototype.text = function() {
      var parts = [];
      for (var i = 0; i < this.__legadoDomIds.length; i++) {
        var t = __dom_text(this.__legadoDomIds[i]);
        if (t) parts.push(t);
      }
      return parts.join('\n');
    };
    __JsoupElements.prototype.html = function() {
      var parts = [];
      for (var i = 0; i < this.__legadoDomIds.length; i++) parts.push(__dom_html(this.__legadoDomIds[i]));
      return parts.join('\n');
    };
    __JsoupElements.prototype.outerHtml = function() {
      var parts = [];
      for (var i = 0; i < this.__legadoDomIds.length; i++) parts.push(__dom_outerHtml(this.__legadoDomIds[i]));
      return parts.join('\n');
    };
    __JsoupElements.prototype.eachText = function() {
      var list = new __JavaArrayList();
      for (var i = 0; i < this.__legadoDomIds.length; i++) list.add(__dom_text(this.__legadoDomIds[i]));
      return list;
    };
    __JsoupElements.prototype.toString = function() { return this.outerHtml(); };

    java.getElements = function(rule) {
      var res = __dom_getElements(String(rule == null ? '' : rule));
      if (res && Array.isArray(res.domIds)) {
        return new __JsoupElements(res.domIds);
      }
      return Array.isArray(res) ? res : [];
    };

    var Packages = {
      java: {
        util: {
          ArrayList: __JavaArrayList,
          HashMap: __JavaHashMap,
          LinkedHashMap: __JavaHashMap
        },
        lang: { String: String },
        net: {
          URLEncoder: { encode: function(s) { return encodeURIComponent(String(s == null ? '' : s)); } },
          URLDecoder: { decode: function(s) { return decodeURIComponent(String(s == null ? '' : s)); } }
        }
      },
      org: {
        jsoup: {
          Jsoup: {
            parse: function(h) { return new __JsoupElement(__dom_parse(String(h == null ? '' : h))); }
          }
        }
      }
    };
    var org = Packages.org;
    java.util = Packages.java.util;
  ''';

  static dynamic _unwrapJsReturn(
    dynamic raw,
    List<dom.Element> domRegistry,
    List<Uint8List> bytesRegistry,
  ) {
    if (raw is Map) {
      if (raw['__legadoBytesId'] != null) {
        final rawId = raw['__legadoBytesId'];
        final id = rawId is num ? rawId.toInt() : int.tryParse('$rawId');
        if (id != null && id >= 0 && id < bytesRegistry.length) {
          return bytesRegistry[id];
        }
      }
      if (raw['__legadoArrayList'] == true && raw['_items'] is List) {
        final items = raw['_items'] as List;
        return items
            .map((e) => _unwrapJsReturn(e, domRegistry, bytesRegistry))
            .toList(growable: false);
      }
      final domIds = raw['__legadoDomIds'];
      if (domIds is List) {
        final resolved = <dom.Element>[];
        for (final item in domIds) {
          final id = item is num ? item.toInt() : int.tryParse('$item');
          if (id != null && id >= 0 && id < domRegistry.length) {
            resolved.add(domRegistry[id]);
          }
        }
        return resolved;
      }
      final singleId = raw['__legadoDomId'];
      if (singleId is num) {
        final id = singleId.toInt();
        if (id >= 0 && id < domRegistry.length) {
          return domRegistry[id];
        }
      }
      return raw;
    }
    if (raw is List) {
      return raw
          .map((e) => _unwrapJsReturn(e, domRegistry, bytesRegistry))
          .toList(growable: false);
    }
    return raw;
  }

  static String _formatTimestamp(Object? ms) {
    int? val;
    if (ms is num) {
      val = ms.toInt();
    } else if (ms != null) {
      val = int.tryParse(ms.toString().trim());
    }
    final dt = DateTime.fromMillisecondsSinceEpoch(val ?? 0);
    String two(int n) => n.toString().padLeft(2, '0');
    return '${dt.year}-${two(dt.month)}-${two(dt.day)} '
        '${two(dt.hour)}:${two(dt.minute)}:${two(dt.second)}';
  }

  static const int _maskTrivia = 0; // whitespace or comment
  static const int _maskCode = 1;
  static const int _maskLiteral = 2; // string, template text, regex literal

  static String _normalizeTemplateEscapes(String code) {
    if (!code.contains(r'\${')) {
      return code;
    }
    final edits = <({int start, int end, String replacement})>[];
    _computeCodeMask(code, templateEscapeEdits: edits);
    return _applyEdits(code, edits);
  }

  static Uint8List _computeCodeMask(
    String code, {
    List<({int start, int end, String replacement})>? templateEscapeEdits,
  }) {
    final len = code.length;
    final mask = Uint8List(len);

    const regexPrefixWords = <String>{
      'return',
      'throw',
      'case',
      'delete',
      'typeof',
      'void',
      'in',
      'instanceof',
      'new',
      'else',
      'do',
      'await',
      'of',
    };

    var canPrecedeRegex = true;
    late final int Function(int start, {bool stopAtUnmatchedBrace}) scanRangeFn;

    int scanTemplate(int backtickIdx) {
      mask[backtickIdx] = _maskLiteral;
      var i = backtickIdx + 1;
      while (i < len) {
        final ch = code.codeUnitAt(i);
        if (ch == 0x5C) {
          mask[i] = _maskLiteral;
          if (i + 2 < len &&
              code.codeUnitAt(i + 1) == 0x24 &&
              code.codeUnitAt(i + 2) == 0x7B) {
            templateEscapeEdits?.add((
              start: i,
              end: i + 3,
              replacement: r'${"$"}{',
            ));
          }
          if (i + 1 < len) {
            mask[i + 1] = _maskLiteral;
            i += 2;
          } else {
            i++;
          }
          continue;
        }
        if (ch == 0x60) {
          mask[i] = _maskLiteral;
          canPrecedeRegex = false;
          return i + 1;
        }
        if (ch == 0x24 && i + 1 < len && code.codeUnitAt(i + 1) == 0x7B) {
          mask[i] = _maskLiteral;
          mask[i + 1] = _maskLiteral;
          canPrecedeRegex = true;
          i = scanRangeFn(i + 2, stopAtUnmatchedBrace: true);
          if (i < len && code.codeUnitAt(i) == 0x7D) {
            mask[i] = _maskLiteral;
            i++;
          }
          continue;
        }
        mask[i] = _maskLiteral;
        i++;
      }
      return len;
    }

    int scanQuoted(int start, int quoteUnit) {
      mask[start] = _maskLiteral;
      var i = start + 1;
      while (i < len) {
        final c = code.codeUnitAt(i);
        mask[i] = _maskLiteral;
        if (c == 0x5C && i + 1 < len) {
          i++;
          mask[i] = _maskLiteral;
          i++;
          continue;
        }
        if (c == quoteUnit) {
          canPrecedeRegex = false;
          return i + 1;
        }
        i++;
      }
      canPrecedeRegex = false;
      return len;
    }

    int scanRegex(int start) {
      mask[start] = _maskLiteral;
      var i = start + 1;
      var inClass = false;
      while (i < len) {
        final c = code.codeUnitAt(i);
        if (c == 0x0A || c == 0x0D) {
          break;
        }
        mask[i] = _maskLiteral;
        if (c == 0x5C && i + 1 < len) {
          i++;
          mask[i] = _maskLiteral;
          i++;
          continue;
        }
        if (c == 0x5B) {
          inClass = true;
        } else if (c == 0x5D && inClass) {
          inClass = false;
        } else if (c == 0x2F && !inClass) {
          i++;
          while (i < len && _isIdentChar(code.codeUnitAt(i))) {
            mask[i] = _maskLiteral;
            i++;
          }
          canPrecedeRegex = false;
          return i;
        }
        i++;
      }
      canPrecedeRegex = false;
      return i;
    }

    int scanRange(int start, {bool stopAtUnmatchedBrace = false}) {
      var i = start;
      var braceDepth = 0;
      while (i < len) {
        final ch = code.codeUnitAt(i);
        if (ch == 0x20 || ch == 0x09 || ch == 0x0A || ch == 0x0D) {
          mask[i] = _maskTrivia;
          i++;
          continue;
        }
        if (ch == 0x2F && i + 1 < len) {
          final next = code.codeUnitAt(i + 1);
          if (next == 0x2F) {
            while (i < len && code.codeUnitAt(i) != 0x0A) {
              mask[i] = _maskTrivia;
              i++;
            }
            continue;
          }
          if (next == 0x2A) {
            mask[i] = _maskTrivia;
            mask[i + 1] = _maskTrivia;
            i += 2;
            while (i < len) {
              mask[i] = _maskTrivia;
              if (code.codeUnitAt(i) == 0x2A &&
                  i + 1 < len &&
                  code.codeUnitAt(i + 1) == 0x2F) {
                mask[i + 1] = _maskTrivia;
                i += 2;
                break;
              }
              i++;
            }
            continue;
          }
          if (canPrecedeRegex) {
            i = scanRegex(i);
            continue;
          }
          mask[i] = _maskCode;
          canPrecedeRegex = true;
          i++;
          continue;
        }
        if (ch == 0x27 || ch == 0x22) {
          i = scanQuoted(i, ch);
          continue;
        }
        if (ch == 0x60) {
          i = scanTemplate(i);
          continue;
        }
        if (stopAtUnmatchedBrace) {
          if (ch == 0x7B) {
            braceDepth++;
          } else if (ch == 0x7D) {
            if (braceDepth == 0) {
              return i;
            }
            braceDepth--;
          }
        }
        if (_isIdentChar(ch)) {
          final wordStart = i;
          while (i < len && _isIdentChar(code.codeUnitAt(i))) {
            mask[i] = _maskCode;
            i++;
          }
          final word = code.substring(wordStart, i);
          canPrecedeRegex = regexPrefixWords.contains(word);
          continue;
        }
        mask[i] = _maskCode;
        // ')', ']', '}' generally end an expression; other punctuation allows regex.
        if (ch == 0x29 || ch == 0x5D || ch == 0x7D) {
          canPrecedeRegex = false;
        } else {
          canPrecedeRegex = true;
        }
        i++;
      }
      return len;
    }

    scanRangeFn = scanRange;
    scanRangeFn(0);
    return mask;
  }

  static bool _hasTopLevelReturn(String code) {
    final mask = _computeCodeMask(code);
    var braceDepth = 0;
    var i = 0;
    while (i < code.length) {
      if (mask[i] != _maskCode) {
        i++;
        continue;
      }
      final ch = code.codeUnitAt(i);
      if (ch == 0x7B) {
        braceDepth++;
        i++;
        continue;
      }
      if (ch == 0x7D) {
        if (braceDepth > 0) {
          braceDepth--;
        }
        i++;
        continue;
      }
      if (braceDepth == 0 && _matchesCodeWordAt(code, mask, i, 'return')) {
        return true;
      }
      i++;
    }
    return false;
  }

  static bool _matchesCodeWordAt(
    String text,
    Uint8List mask,
    int index,
    String word,
  ) {
    if (index + word.length > text.length) {
      return false;
    }
    if (mask[index] != _maskCode || !text.startsWith(word, index)) {
      return false;
    }
    if (index > 0 &&
        mask[index - 1] == _maskCode &&
        _isIdentChar(text.codeUnitAt(index - 1))) {
      return false;
    }
    final after = index + word.length;
    if (after < text.length &&
        mask[after] == _maskCode &&
        _isIdentChar(text.codeUnitAt(after))) {
      return false;
    }
    return true;
  }

  static bool _isIdentStart(int c) {
    return (c >= 0x41 && c <= 0x5A) ||
        (c >= 0x61 && c <= 0x7A) ||
        c == 0x5F ||
        c == 0x24;
  }

  static bool _isIdentChar(int c) {
    return (c >= 0x30 && c <= 0x39) || _isIdentStart(c);
  }

  static int _skipCodeTrivia(String code, Uint8List mask, int i) {
    while (i < code.length && mask[i] == _maskTrivia) {
      i++;
    }
    return i;
  }

  static int _prevNonTriviaIndex(Uint8List mask, int i) {
    var k = i - 1;
    while (k >= 0 && mask[k] == _maskTrivia) {
      k--;
    }
    return k;
  }

  static String? _prevCodeWord(String code, Uint8List mask, int beforeIndex) {
    final end = _prevNonTriviaIndex(mask, beforeIndex);
    if (end < 0 ||
        mask[end] != _maskCode ||
        !_isIdentChar(code.codeUnitAt(end))) {
      return null;
    }
    var start = end;
    while (start > 0 &&
        mask[start - 1] == _maskCode &&
        _isIdentChar(code.codeUnitAt(start - 1))) {
      start--;
    }
    return code.substring(start, end + 1);
  }

  static int _findMatchingDelim(
    String code,
    Uint8List mask,
    int openIndex,
    int openChar,
    int closeChar,
  ) {
    var depth = 0;
    var i = openIndex;
    while (i < code.length) {
      if (mask[i] == _maskCode) {
        final ch = code.codeUnitAt(i);
        if (ch == openChar) {
          depth++;
        } else if (ch == closeChar) {
          depth--;
          if (depth == 0) {
            return i;
          }
        }
      }
      i++;
    }
    return -1;
  }

  static bool _containsAwaitToken(
    String code,
    Uint8List mask,
    int start,
    int end,
  ) {
    for (var i = start; i <= end && i < code.length; i++) {
      if (mask[i] == _maskCode && _matchesCodeWordAt(code, mask, i, 'await')) {
        return true;
      }
    }
    return false;
  }

  static bool _needsAsyncExecution(String code, Set<String> jsLibAsyncFns) {
    final mask = _computeCodeMask(code);
    for (var i = 0; i < code.length; i++) {
      if (mask[i] != _maskCode || !_isIdentStart(code.codeUnitAt(i))) {
        continue;
      }
      var end = i;
      while (end < code.length &&
          mask[end] == _maskCode &&
          _isIdentChar(code.codeUnitAt(end))) {
        end++;
      }
      final word = code.substring(i, end);
      if (word == 'await') {
        return true;
      }
      if (word == 'java') {
        final dot = _skipCodeTrivia(code, mask, end);
        if (dot < code.length &&
            mask[dot] == _maskCode &&
            code.codeUnitAt(dot) == 0x2E) {
          final mStart = _skipCodeTrivia(code, mask, dot + 1);
          var mEnd = mStart;
          while (mEnd < code.length &&
              mask[mEnd] == _maskCode &&
              _isIdentChar(code.codeUnitAt(mEnd))) {
            mEnd++;
          }
          final method = code.substring(mStart, mEnd);
          final paren = _skipCodeTrivia(code, mask, mEnd);
          if (_asyncJavaMethodNames.contains(method) &&
              paren < code.length &&
              mask[paren] == _maskCode &&
              code.codeUnitAt(paren) == 0x28) {
            return true;
          }
        }
      }
      if (jsLibAsyncFns.contains(word)) {
        final paren = _skipCodeTrivia(code, mask, end);
        if (paren < code.length &&
            mask[paren] == _maskCode &&
            code.codeUnitAt(paren) == 0x28) {
          return true;
        }
      }
      i = end - 1;
    }
    return false;
  }

  static String _applyEdits(
    String source,
    List<({int start, int end, String replacement})> edits,
  ) {
    if (edits.isEmpty) {
      return source;
    }
    final sorted = List<({int start, int end, String replacement})>.from(edits)
      ..sort((a, b) => b.start.compareTo(a.start));
    var out = source;
    var lastStart = source.length + 1;
    for (final edit in sorted) {
      if (edit.end > lastStart) {
        continue;
      }
      out = out.replaceRange(edit.start, edit.end, edit.replacement);
      lastStart = edit.start;
    }
    return out;
  }

  static List<
      ({
        String name,
        bool alreadyAsync,
        int asyncInsertPos,
        int bodyStart,
        int bodyEnd,
      })> _collectNamedFunctions(String code, Uint8List mask) {
    final result = <({
      String name,
      bool alreadyAsync,
      int asyncInsertPos,
      int bodyStart,
      int bodyEnd,
    })>[];
    var i = 0;
    while (i < code.length) {
      if (mask[i] != _maskCode || !_isIdentStart(code.codeUnitAt(i))) {
        i++;
        continue;
      }
      var end = i;
      while (end < code.length &&
          mask[end] == _maskCode &&
          _isIdentChar(code.codeUnitAt(end))) {
        end++;
      }
      final word = code.substring(i, end);

      if (word == 'function') {
        final alreadyAsync = _prevCodeWord(code, mask, i) == 'async';
        final afterFn = _skipCodeTrivia(code, mask, end);
        if (afterFn < code.length &&
            mask[afterFn] == _maskCode &&
            _isIdentStart(code.codeUnitAt(afterFn))) {
          var nameEnd = afterFn;
          while (nameEnd < code.length &&
              mask[nameEnd] == _maskCode &&
              _isIdentChar(code.codeUnitAt(nameEnd))) {
            nameEnd++;
          }
          final fnName = code.substring(afterFn, nameEnd);
          final parenOpen = _skipCodeTrivia(code, mask, nameEnd);
          if (parenOpen < code.length &&
              mask[parenOpen] == _maskCode &&
              code.codeUnitAt(parenOpen) == 0x28) {
            final parenClose =
                _findMatchingDelim(code, mask, parenOpen, 0x28, 0x29);
            if (parenClose > 0) {
              final bodyOpen = _skipCodeTrivia(code, mask, parenClose + 1);
              if (bodyOpen < code.length &&
                  mask[bodyOpen] == _maskCode &&
                  code.codeUnitAt(bodyOpen) == 0x7B) {
                final bodyClose =
                    _findMatchingDelim(code, mask, bodyOpen, 0x7B, 0x7D);
                if (bodyClose > 0) {
                  result.add((
                    name: fnName,
                    alreadyAsync: alreadyAsync,
                    asyncInsertPos: i,
                    bodyStart: bodyOpen,
                    bodyEnd: bodyClose,
                  ));
                }
              }
            }
          }
        }
      } else if (word == 'const' || word == 'let' || word == 'var') {
        final nameStart = _skipCodeTrivia(code, mask, end);
        if (nameStart < code.length &&
            mask[nameStart] == _maskCode &&
            _isIdentStart(code.codeUnitAt(nameStart))) {
          var nameEnd = nameStart;
          while (nameEnd < code.length &&
              mask[nameEnd] == _maskCode &&
              _isIdentChar(code.codeUnitAt(nameEnd))) {
            nameEnd++;
          }
          final varName = code.substring(nameStart, nameEnd);
          final eq = _skipCodeTrivia(code, mask, nameEnd);
          if (eq < code.length &&
              mask[eq] == _maskCode &&
              code.codeUnitAt(eq) == 0x3D) {
            var rhs = _skipCodeTrivia(code, mask, eq + 1);
            var alreadyAsync = false;
            if (rhs < code.length && _matchesCodeWordAt(code, mask, rhs, 'async')) {
              alreadyAsync = true;
              rhs = _skipCodeTrivia(code, mask, rhs + 5);
            }
            if (rhs < code.length && _matchesCodeWordAt(code, mask, rhs, 'function')) {
              final pOpen = _skipCodeTrivia(code, mask, rhs + 8);
              if (pOpen < code.length &&
                  mask[pOpen] == _maskCode &&
                  code.codeUnitAt(pOpen) == 0x28) {
                final pClose =
                    _findMatchingDelim(code, mask, pOpen, 0x28, 0x29);
                if (pClose > 0) {
                  final bOpen = _skipCodeTrivia(code, mask, pClose + 1);
                  if (bOpen < code.length &&
                      mask[bOpen] == _maskCode &&
                      code.codeUnitAt(bOpen) == 0x7B) {
                    final bClose =
                        _findMatchingDelim(code, mask, bOpen, 0x7B, 0x7D);
                    if (bClose > 0) {
                      result.add((
                        name: varName,
                        alreadyAsync: alreadyAsync,
                        asyncInsertPos: rhs,
                        bodyStart: bOpen,
                        bodyEnd: bClose,
                      ));
                    }
                  }
                }
              }
            } else if (rhs < code.length &&
                mask[rhs] == _maskCode &&
                code.codeUnitAt(rhs) == 0x28) {
              final pClose = _findMatchingDelim(code, mask, rhs, 0x28, 0x29);
              if (pClose > 0) {
                final arrow = _skipCodeTrivia(code, mask, pClose + 1);
                if (arrow + 1 < code.length &&
                    mask[arrow] == _maskCode &&
                    mask[arrow + 1] == _maskCode &&
                    code.startsWith('=>', arrow)) {
                  final bOpen = _skipCodeTrivia(code, mask, arrow + 2);
                  if (bOpen < code.length &&
                      mask[bOpen] == _maskCode &&
                      code.codeUnitAt(bOpen) == 0x7B) {
                    final bClose =
                        _findMatchingDelim(code, mask, bOpen, 0x7B, 0x7D);
                    if (bClose > 0) {
                      result.add((
                        name: varName,
                        alreadyAsync: alreadyAsync,
                        asyncInsertPos: rhs,
                        bodyStart: bOpen,
                        bodyEnd: bClose,
                      ));
                    }
                  }
                }
              }
            }
          }
        }
      }
      i = end;
    }
    return result;
  }

  static ({String code, Set<String> asyncFns}) _rewriteAsyncJs(
    String code, {
    Set<String> initialAsyncFns = const <String>{},
  }) {
    var rewritten = code;

    // Pass 0: wrap unawaited java.<asyncMethod>(...) calls from innermost out.
    for (var pass = 0; pass < 4; pass++) {
      final mask = _computeCodeMask(rewritten);
      final rawMatches = <({int start, int end})>[];
      var i = 0;
      while (i < rewritten.length) {
        if (mask[i] == _maskCode && _matchesCodeWordAt(rewritten, mask, i, 'java')) {
          final prevWord = _prevCodeWord(rewritten, mask, i);
          if (prevWord != 'await') {
            final dot = _skipCodeTrivia(rewritten, mask, i + 4);
            if (dot < rewritten.length &&
                mask[dot] == _maskCode &&
                rewritten.codeUnitAt(dot) == 0x2E) {
              final mStart = _skipCodeTrivia(rewritten, mask, dot + 1);
              var mEnd = mStart;
              while (mEnd < rewritten.length &&
                  mask[mEnd] == _maskCode &&
                  _isIdentChar(rewritten.codeUnitAt(mEnd))) {
                mEnd++;
              }
              final method = rewritten.substring(mStart, mEnd);
              final parenOpen = _skipCodeTrivia(rewritten, mask, mEnd);
              if (_asyncJavaMethodNames.contains(method) &&
                  parenOpen < rewritten.length &&
                  mask[parenOpen] == _maskCode &&
                  rewritten.codeUnitAt(parenOpen) == 0x28) {
                final parenClose = _findMatchingDelim(
                  rewritten,
                  mask,
                  parenOpen,
                  0x28,
                  0x29,
                );
                if (parenClose > 0) {
                  rawMatches.add((start: i, end: parenClose + 1));
                }
              }
            }
          }
        }
        i++;
      }
      if (rawMatches.isEmpty) {
        break;
      }
      final innermost = <({int start, int end, String replacement})>[];
      for (var a = 0; a < rawMatches.length; a++) {
        final cur = rawMatches[a];
        var containsInner = false;
        for (var b = 0; b < rawMatches.length; b++) {
          if (a != b &&
              rawMatches[b].start > cur.start &&
              rawMatches[b].end <= cur.end) {
            containsInner = true;
            break;
          }
        }
        if (!containsInner) {
          innermost.add((
            start: cur.start,
            end: cur.end,
            replacement: '(await ${rewritten.substring(cur.start, cur.end)})',
          ));
        }
      }
      if (innermost.isEmpty) {
        break;
      }
      rewritten = _applyEdits(rewritten, innermost);
    }

    // Iterative passes: promote functions calling await/async functions and wrap their call sites.
    final knownAsyncFns = Set<String>.from(initialAsyncFns);
    for (var pass = 0; pass < 6; pass++) {
      final mask = _computeCodeMask(rewritten);
      final functions = _collectNamedFunctions(rewritten, mask);
      final declEdits = <({int start, int end, String replacement})>[];
      var addedNewAsyncFn = false;

      for (final fn in functions) {
        if (!fn.alreadyAsync &&
            _containsAwaitToken(rewritten, mask, fn.bodyStart, fn.bodyEnd)) {
          if (knownAsyncFns.add(fn.name)) {
            addedNewAsyncFn = true;
          }
          declEdits.add((
            start: fn.asyncInsertPos,
            end: fn.asyncInsertPos,
            replacement: 'async ',
          ));
        } else if (fn.alreadyAsync) {
          if (knownAsyncFns.add(fn.name)) {
            addedNewAsyncFn = true;
          }
        }
      }

      final callMatches = <({int start, int end})>[];
      if (knownAsyncFns.isNotEmpty) {
        var i = 0;
        while (i < rewritten.length) {
          if (mask[i] != _maskCode || !_isIdentStart(rewritten.codeUnitAt(i))) {
            i++;
            continue;
          }
          var end = i;
          while (end < rewritten.length &&
              mask[end] == _maskCode &&
              _isIdentChar(rewritten.codeUnitAt(end))) {
            end++;
          }
          final word = rewritten.substring(i, end);
          final callStart = i;
          String? targetFn;
          if (word == 'this') {
            final dot = _skipCodeTrivia(rewritten, mask, end);
            if (dot < rewritten.length &&
                mask[dot] == _maskCode &&
                rewritten.codeUnitAt(dot) == 0x2E) {
              final mStart = _skipCodeTrivia(rewritten, mask, dot + 1);
              if (mStart < rewritten.length &&
                  mask[mStart] == _maskCode &&
                  _isIdentStart(rewritten.codeUnitAt(mStart))) {
                var mEnd = mStart;
                while (mEnd < rewritten.length &&
                    mask[mEnd] == _maskCode &&
                    _isIdentChar(rewritten.codeUnitAt(mEnd))) {
                  mEnd++;
                }
                final mWord = rewritten.substring(mStart, mEnd);
                if (knownAsyncFns.contains(mWord)) {
                  targetFn = mWord;
                  end = mEnd;
                }
              }
            }
          } else if (knownAsyncFns.contains(word)) {
            final prevDot = _prevNonTriviaIndex(mask, i);
            if (prevDot < 0 || rewritten.codeUnitAt(prevDot) != 0x2E) {
              targetFn = word;
            }
          }

          if (targetFn != null) {
            final prevWord = _prevCodeWord(rewritten, mask, callStart);
            if (prevWord != 'await' && prevWord != 'function') {
              final parenOpen = _skipCodeTrivia(rewritten, mask, end);
              if (parenOpen < rewritten.length &&
                  mask[parenOpen] == _maskCode &&
                  rewritten.codeUnitAt(parenOpen) == 0x28) {
                final parenClose = _findMatchingDelim(
                  rewritten,
                  mask,
                  parenOpen,
                  0x28,
                  0x29,
                );
                if (parenClose > 0) {
                  callMatches.add((start: callStart, end: parenClose + 1));
                }
              }
            }
          }
          i = end;
        }
      }

      final callEdits = <({int start, int end, String replacement})>[];
      for (var a = 0; a < callMatches.length; a++) {
        final cur = callMatches[a];
        var containsInner = false;
        for (var b = 0; b < callMatches.length; b++) {
          if (a != b &&
              callMatches[b].start > cur.start &&
              callMatches[b].end <= cur.end) {
            containsInner = true;
            break;
          }
        }
        if (!containsInner) {
          var overlapsDecl = false;
          for (final d in declEdits) {
            if (d.start >= cur.start && d.start < cur.end) {
              overlapsDecl = true;
              break;
            }
          }
          if (!overlapsDecl) {
            callEdits.add((
              start: cur.start,
              end: cur.end,
              replacement: '(await ${rewritten.substring(cur.start, cur.end)})',
            ));
          }
        }
      }

      if (declEdits.isEmpty && callEdits.isEmpty && !addedNewAsyncFn) {
        break;
      }
      final combined = <({int start, int end, String replacement})>[
        ...declEdits,
        ...callEdits,
      ];
      if (combined.isEmpty) {
        if (!addedNewAsyncFn) {
          break;
        }
        continue;
      }
      rewritten = _applyEdits(rewritten, combined);
    }

    return (code: rewritten, asyncFns: knownAsyncFns);
  }

  static List<({int start, int end})> _splitTopLevelStatements(
    String code,
    Uint8List mask,
  ) {
    final statements = <({int start, int end})>[];
    var i = _skipCodeTrivia(code, mask, 0);
    var stmtStart = i;
    var braceDepth = 0;
    var parenDepth = 0;
    var bracketDepth = 0;

    while (i < code.length) {
      if (mask[i] != _maskCode) {
        i++;
        continue;
      }
      final ch = code.codeUnitAt(i);
      if (ch == 0x28) {
        parenDepth++;
      } else if (ch == 0x29 && parenDepth > 0) {
        parenDepth--;
      } else if (ch == 0x5B) {
        bracketDepth++;
      } else if (ch == 0x5D && bracketDepth > 0) {
        bracketDepth--;
      } else if (ch == 0x7B) {
        braceDepth++;
      } else if (ch == 0x7D) {
        if (braceDepth > 0) {
          braceDepth--;
        }
        if (braceDepth == 0 && parenDepth == 0 && bracketDepth == 0) {
          // Check if followed by 'else' at top level; if not, brace closes statement (or keep going for 'else').
          final next = _skipCodeTrivia(code, mask, i + 1);
          if (next < code.length &&
              (_matchesCodeWordAt(code, mask, next, 'else') ||
                  _matchesCodeWordAt(code, mask, next, 'catch') ||
                  _matchesCodeWordAt(code, mask, next, 'finally'))) {
            i++;
            continue;
          }
          if (stmtStart <= i) {
            statements.add((start: stmtStart, end: i + 1));
          }
          i = _skipCodeTrivia(code, mask, i + 1);
          while (i < code.length &&
              mask[i] == _maskCode &&
              code.codeUnitAt(i) == 0x3B) {
            i = _skipCodeTrivia(code, mask, i + 1);
          }
          stmtStart = i;
          continue;
        }
      } else if (ch == 0x3B &&
          braceDepth == 0 &&
          parenDepth == 0 &&
          bracketDepth == 0) {
        if (stmtStart < i) {
          statements.add((start: stmtStart, end: i + 1));
        }
        i = _skipCodeTrivia(code, mask, i + 1);
        stmtStart = i;
        continue;
      }
      i++;
    }
    if (stmtStart < code.length) {
      final tail = code.substring(stmtStart).trim();
      if (tail.isNotEmpty) {
        statements.add((start: stmtStart, end: code.length));
      }
    }
    return statements;
  }

  static final RegExp _nonExprStartPattern = RegExp(
    r'^(?:var|let|const|if|else|for|while|do|switch|try|catch|finally|function|async|class|throw|break|continue|return)\b',
  );

  static String? _rewriteBlockTailToCv(String blockCode) {
    final mask = _computeCodeMask(blockCode);
    final stmts = _splitTopLevelStatements(blockCode, mask);
    if (stmts.isEmpty) {
      return null;
    }
    final last = stmts.last;
    final raw = blockCode.substring(last.start, last.end).trim();
    if (raw.isEmpty ||
        raw.startsWith('{') ||
        _nonExprStartPattern.hasMatch(raw)) {
      return null;
    }
    final cleanExpr =
        raw.endsWith(';') ? raw.substring(0, raw.length - 1).trim() : raw;
    if (cleanExpr.isEmpty) {
      return null;
    }
    return blockCode.replaceRange(
      last.start,
      last.end,
      '__legado_cv = ($cleanExpr);',
    );
  }

  static bool _isBalancedCode(String code) {
    final mask = _computeCodeMask(code);
    var paren = 0;
    var bracket = 0;
    var brace = 0;
    for (var i = 0; i < code.length; i++) {
      if (mask[i] != _maskCode) {
        continue;
      }
      final ch = code.codeUnitAt(i);
      if (ch == 0x28) {
        paren++;
      } else if (ch == 0x29) {
        paren--;
        if (paren < 0) return false;
      } else if (ch == 0x5B) {
        bracket++;
      } else if (ch == 0x5D) {
        bracket--;
        if (bracket < 0) return false;
      } else if (ch == 0x7B) {
        brace++;
      } else if (ch == 0x7D) {
        brace--;
        if (brace < 0) return false;
      }
    }
    return paren == 0 && bracket == 0 && brace == 0;
  }

  static ({int exprStart})? _splitTrailingAsiExpression(String text) {
    final mask = _computeCodeMask(text);
    final newlinesAtZero = <int>[];
    var paren = 0;
    var bracket = 0;
    var brace = 0;
    for (var i = 0; i < text.length; i++) {
      if (mask[i] == _maskCode) {
        final ch = text.codeUnitAt(i);
        if (ch == 0x28) {
          paren++;
        } else if (ch == 0x29 && paren > 0) {
          paren--;
        } else if (ch == 0x5B) {
          bracket++;
        } else if (ch == 0x5D && bracket > 0) {
          bracket--;
        } else if (ch == 0x7B) {
          brace++;
        } else if (ch == 0x7D && brace > 0) {
          brace--;
        }
      } else if (text.codeUnitAt(i) == 0x0A &&
          paren == 0 &&
          bracket == 0 &&
          brace == 0) {
        newlinesAtZero.add(i);
      }
    }
    for (var idx = newlinesAtZero.length - 1; idx >= 0; idx--) {
      final nl = newlinesAtZero[idx];
      final exprStart = _skipCodeTrivia(text, mask, nl + 1);
      if (exprStart >= text.length) {
        continue;
      }
      final prevNonTrivia = _prevNonTriviaIndex(mask, nl);
      if (prevNonTrivia >= 0 && mask[prevNonTrivia] == _maskCode) {
        final pc = text.codeUnitAt(prevNonTrivia);
        if (pc == 0x3D ||
            pc == 0x2C ||
            pc == 0x2E ||
            pc == 0x2B ||
            pc == 0x2D ||
            pc == 0x2A ||
            pc == 0x2F ||
            pc == 0x3F ||
            pc == 0x3A ||
            pc == 0x26 ||
            pc == 0x7C ||
            pc == 0x3E ||
            pc == 0x3C) {
          continue;
        }
      }
      final tail = text.substring(exprStart).trim();
      if (tail.isEmpty ||
          tail.startsWith('{') ||
          _nonExprStartPattern.hasMatch(tail) ||
          RegExp(r'^[\)\]\},.\+\-\*/\?:]').hasMatch(tail)) {
        continue;
      }
      if (_isBalancedCode(tail)) {
        return (exprStart: exprStart);
      }
    }
    return null;
  }

  String _wrapAsyncBody(String code, {required bool hasTopLevelReturn}) {
    if (hasTopLevelReturn) {
      return '(async function() {\n$code\n})();';
    }
    final mask = _computeCodeMask(code);
    final stmts = _splitTopLevelStatements(code, mask);
    if (stmts.isEmpty) {
      return '(async function() { return result; })();';
    }
    final last = stmts.last;
    final lastText = code.substring(last.start, last.end).trim();
    if (!lastText.startsWith('{') && !_nonExprStartPattern.hasMatch(lastText)) {
      final cleanExpr = lastText.endsWith(';')
          ? lastText.substring(0, lastText.length - 1).trim()
          : lastText;
      final replaced = code.replaceRange(
        last.start,
        last.end,
        'return ($cleanExpr);',
      );
      return '(async function() {\n$replaced\n})();';
    }

    if (lastText.startsWith('{') == false &&
        _nonExprStartPattern.hasMatch(lastText)) {
      // Handle JS Automatic Semicolon Insertion (ASI) when statements omit ';':
      // scan backwards for a balanced trailing expression after a newline break.
      final nlSplit = _splitTrailingAsiExpression(lastText);
      if (nlSplit != null) {
        final fullSplitPos = last.start + nlSplit.exprStart;
        final expr = code.substring(fullSplitPos, last.end).trim();
        final cleanExpr =
            expr.endsWith(';') ? expr.substring(0, expr.length - 1).trim() : expr;
        final replaced = code.replaceRange(
          fullSplitPos,
          last.end,
          'return ($cleanExpr);',
        );
        return '(async function() {\n$replaced\n})();';
      }
    }

    if (lastText.startsWith('if')) {
      final edits = <({int start, int end, String replacement})>[];
      var idx = stmts.length - 1;
      while (idx >= 0) {
        final st = stmts[idx];
        final stText = code.substring(st.start, st.end);
        final stTrimmed = stText.trimLeft();
        if (!stTrimmed.startsWith('if')) {
          break;
        }
        final innerMask = _computeCodeMask(stText);
        final branchEdits = <({int start, int end, String replacement})>[];
        var j = 0;
        while (j < stText.length) {
          if (innerMask[j] == _maskCode && stText.codeUnitAt(j) == 0x28) {
            final pClose = _findMatchingDelim(stText, innerMask, j, 0x28, 0x29);
            if (pClose > j) {
              j = pClose + 1;
              continue;
            }
          }
          if (innerMask[j] == _maskCode && stText.codeUnitAt(j) == 0x7B) {
            final bClose = _findMatchingDelim(stText, innerMask, j, 0x7B, 0x7D);
            if (bClose > j + 1) {
              final innerBody = stText.substring(j + 1, bClose);
              final rewrittenInner = _rewriteBlockTailToCv(innerBody);
              if (rewrittenInner != null) {
                branchEdits.add((
                  start: j + 1,
                  end: bClose,
                  replacement: rewrittenInner,
                ));
              }
            }
            if (bClose > 0) {
              j = bClose + 1;
              continue;
            }
          }
          j++;
        }
        if (branchEdits.isNotEmpty) {
          edits.add((
            start: st.start,
            end: st.end,
            replacement: _applyEdits(stText, branchEdits),
          ));
        }
        // If this `if` statement has an `else` clause, it covers all branches.
        final hasElse = stText.contains(RegExp(r'\}\s*else\b'));
        if (hasElse) {
          break;
        }
        idx--;
      }
      if (edits.isNotEmpty) {
        final patched = _applyEdits(code, edits);
        return '(async function() {\nvar __legado_cv;\n$patched\nreturn typeof __legado_cv !== "undefined" ? __legado_cv : (typeof result !== "undefined" ? result : undefined);\n})();';
      }
    }

    return '(async function() {\n$code\nreturn typeof result !== "undefined" ? result : undefined;\n})();';
  }

  Future<String> resolveJsPlaceholders({
    required String template,
    required BookSource source,
    String? keyword,
    int page = 1,
  }) async {
    var result = template.trim();
    if (result.isEmpty) {
      return '';
    }

    if (containsJs(result)) {
      final evaluated = await evaluateRuleChain(
        rule: result,
        initialInput: keyword ?? '',
        source: source,
        baseUrl: source.url,
        keyword: keyword,
        page: page,
      );
      result = _stringifyDynamic(evaluated);
    }

    if (!result.contains('{{')) {
      return result;
    }

    final matches = _placeholderPattern.allMatches(result).toList();
    final buffer = StringBuffer();
    var cursor = 0;
    for (final match in matches) {
      buffer.write(result.substring(cursor, match.start));
      final expr = (match.group(1) ?? '').trim();
      if (expr == 'key' || expr == 'page') {
        buffer.write(match.group(0));
      } else {
        final evaluated = await evaluateScript(
          script: expr,
          result: keyword ?? '',
          source: source,
          baseUrl: source.url,
          keyword: keyword,
          page: page,
        );
        buffer.write(_stringifyDynamic(evaluated));
      }
      cursor = match.end;
    }
    buffer.write(result.substring(cursor));
    return buffer.toString();
  }

  Future<dynamic> evaluateRuleChain({
    required String rule,
    required dynamic initialInput,
    BookSource? source,
    Book? book,
    BookChapter? chapter,
    String baseUrl = '',
    String? keyword,
    int page = 1,
    bool expectElements = false,
    Future<String> Function(dynamic node, String segment)?
        templateStringSelector,
  }) async {
    final trimmed = rule.trim();
    if (trimmed.isEmpty) {
      return initialInput;
    }

    Future<dynamic> evalNonJsSegment(dynamic node, String segment) async {
      if (expectElements) {
        return LegadoRuleAnalyzer.selectElements(node, segment);
      }
      if (templateStringSelector != null &&
          LegadoRuleAnalyzer.hasTemplateOrPutGet(segment)) {
        return templateStringSelector(node, segment);
      }
      return LegadoRuleAnalyzer.selectString(
        node,
        segment,
        baseUrl: baseUrl,
      );
    }

    var current = initialInput;
    final rest = trimmed;

    final firstJsTag = _jsBlockTagPattern.firstMatch(rest);
    if (firstJsTag != null) {
      final before = rest.substring(0, firstJsTag.start).trim();
      if (before.isNotEmpty) {
        current = await evalNonJsSegment(current, before);
      }

      var cursor = firstJsTag.start;
      for (final m in _jsBlockTagPattern.allMatches(rest)) {
        final gap = rest.substring(cursor, m.start).trim();
        if (gap.isNotEmpty) {
          final normalizedGap =
              gap.startsWith('@') ? gap.substring(1).trim() : gap;
          if (normalizedGap.isNotEmpty) {
            current = await evalNonJsSegment(current, normalizedGap);
          }
        }
        current = await evaluateScript(
          script: m.group(1) ?? '',
          result: current,
          source: source,
          book: book,
          chapter: chapter,
          baseUrl: baseUrl,
          keyword: keyword,
          page: page,
        );
        cursor = m.end;
      }

      final tail = rest.substring(cursor).trim();
      if (tail.isNotEmpty) {
        if (_atJsPattern.hasMatch(tail)) {
          return evaluateRuleChain(
            rule: tail,
            initialInput: current,
            source: source,
            book: book,
            chapter: chapter,
            baseUrl: baseUrl,
            keyword: keyword,
            page: page,
            expectElements: expectElements,
            templateStringSelector: templateStringSelector,
          );
        }
        final normalizedTail =
            tail.startsWith('@') ? tail.substring(1).trim() : tail;
        if (normalizedTail.isNotEmpty) {
          return evalNonJsSegment(current, normalizedTail);
        }
        return current;
      }
      return current;
    }

    final atJsMatch = _atJsPattern.firstMatch(rest);
    if (atJsMatch != null) {
      final selectorPart = rest.substring(0, atJsMatch.start).trim();
      final jsCode = rest.substring(atJsMatch.end).trim();
      if (selectorPart.isNotEmpty) {
        current = await evalNonJsSegment(current, selectorPart);
      }
      return evaluateScript(
        script: jsCode,
        result: current,
        source: source,
        book: book,
        chapter: chapter,
        baseUrl: baseUrl,
        keyword: keyword,
        page: page,
      );
    }

    return evalNonJsSegment(current, trimmed);
  }

  static dynamic _sanitizeForJs(dynamic value) {
    if (value is dom.Element) {
      return value.outerHtml;
    }
    if (value is dom.Document) {
      return value.outerHtml;
    }
    if (value is List) {
      return value.map(_sanitizeForJs).toList(growable: false);
    }
    return value;
  }

  static String _stringifyDynamic(dynamic value) {
    if (value == null) {
      return '';
    }
    if (value is String) {
      return value;
    }
    if (value is dom.Element) {
      return value.text.trim();
    }
    if (value is List || value is Map) {
      try {
        return jsonEncode(value);
      } catch (_) {
        return value.toString();
      }
    }
    return value.toString();
  }

  static Map<String, String> _toStringMap(dynamic raw) {
    if (raw is! Map) {
      return const <String, String>{};
    }
    final map = <String, String>{};
    for (final entry in raw.entries) {
      if (entry.key != null && entry.value != null) {
        map[entry.key.toString()] = entry.value.toString();
      }
    }
    return map;
  }

  static String _hexDecode(String hex) {
    final clean = hex.replaceAll(RegExp(r'\s+'), '');
    if (clean.isEmpty || clean.length.isOdd) {
      return '';
    }
    try {
      final bytes = <int>[];
      for (var i = 0; i < clean.length; i += 2) {
        bytes.add(int.parse(clean.substring(i, i + 2), radix: 16));
      }
      return utf8.decode(bytes, allowMalformed: true);
    } catch (_) {
      return '';
    }
  }
}
