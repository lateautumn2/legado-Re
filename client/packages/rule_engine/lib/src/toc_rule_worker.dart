import 'dart:async';
import 'dart:collection';
import 'dart:isolate';

import 'package:core_domain/core_domain.dart';
import 'package:core_network/core_network.dart';
import 'package:rule_engine/src/cached_source_js.dart';
import 'package:rule_engine/src/legado_js_runtime.dart';
import 'package:rule_engine/src/local_rule_executor.dart';
import 'package:rule_engine/src/source_executor.dart';

/// CPU work lives here; platform plugins, cookies, and actual request
/// scheduling remain owned by the host isolate.
class TocRuleWorker {
  static final _pool = _WorkerGate(2);

  static Future<List<BookChapter>> run({
    required BookSource source,
    required Book book,
    required LegadoJsRuntime runtime,
    HttpClientPort? http,
    CookieStorePort? cookies,
    WebViewBridgePort? webView,
    HostUserAgentStore? userAgent,
  }) async {
    const defaultBudget = Duration(seconds: 90);
    final budget = SourceRequestDeadline.limitTransportTimeout(defaultBudget)!;
    final elapsed = Stopwatch()..start();

    Duration remaining() {
      final time = budget - elapsed.elapsed;
      if (time <= Duration.zero) {
        throw TimeoutException('TOC rule worker timed out', budget);
      }
      return SourceRequestDeadline.limitTransportTimeout(time)!;
    }

    await _pool.acquire(remaining());
    final events = ReceivePort();
    final done = Completer<_Done>();
    Isolate? process;
    Timer? watchdog;
    final initialState = runtime.snapshotTocBindings(source.url, book.id);
    final pending = <Future<void>>{};
    var acceptingRequests = true;
    try {
      remaining();
      events.listen((Object? event) {
        if (!acceptingRequests || done.isCompleted) return;
        if (event is _Done) {
          done.complete(event);
        } else if (event is _Call) {
          final task = _serviceCall(
            event,
            http: http,
            cookies: cookies,
            webView: webView,
            remaining: remaining,
          );
          pending.add(task);
          unawaited(task.whenComplete(() => pending.remove(task)));
        } else if (event == null && !done.isCompleted) {
          done.completeError(
            StateError('TOC rule worker exited unexpectedly'),
          );
        } else if (event is List && event.length == 2 && !done.isCompleted) {
          done.completeError(
            StateError('TOC rule worker stopped unexpectedly'),
          );
        }
      });
      process = await Isolate.spawn(
        _execute,
        _Task(
          events.sendPort,
          source,
          book,
          initialState,
          http != null,
          cookies != null,
          webView != null,
          userAgent?.toJson(),
        ),
        onError: events.sendPort,
        onExit: events.sendPort,
        debugName: 'legado-toc-rule',
      );
      // An interpreter executing a tight loop cannot run a Dart timer; this
      // watchdog deliberately runs on the host and can terminate the worker.
      watchdog = Timer.periodic(const Duration(milliseconds: 200), (_) {
        if (done.isCompleted) return;
        try {
          remaining();
        } catch (error, stack) {
          done.completeError(error, stack);
        }
      });
      final result = await done.future;
      remaining();
      if (result.error case final error?) throw error;
      runtime.mergeTocBindings(initialState, result.state!);
      return result.chapters!;
    } finally {
      acceptingRequests = false;
      watchdog?.cancel();
      process?.kill(priority: Isolate.immediate);
      events.close();
      // An in-flight platform call may still unwind after cancellation. Keep
      // the permit until it settles, just like the outer source scheduler.
      if (pending.isNotEmpty) {
        // Interactive browser prompts can outlive their originating rule.
        // They remain under host control and cannot make this slot permanent.
        await Future.wait(
          pending.toList(),
        ).timeout(const Duration(milliseconds: 250), onTimeout: () => <void>[]);
      }
      _pool.release();
    }
  }

  static Future<void> _serviceCall(
    _Call call, {
    HttpClientPort? http,
    CookieStorePort? cookies,
    WebViewBridgePort? webView,
    required Duration Function() remaining,
  }) async {
    try {
      final budget = remaining();
      final value = switch (call.kind) {
        _Rpc.http => await _sendHttp(
          http!,
          call.data as NetworkRequest,
          budget,
        ),
        _Rpc.cookies => await cookies!.loadCookies(call.data as Uri),
        _Rpc.saveCookies => await _saveCookies(cookies!, call.data),
        _Rpc.removeCookieKeys => await _removeCookieKeys(cookies!, call.data),
        _Rpc.removeCookies => await _removeCookies(cookies!, call.data as Uri),
        _Rpc.clearCookies => await _clearCookies(cookies!),
        _Rpc.userAgent => await webView!.getDefaultUserAgent(),
        _Rpc.headless => await _headless(
          webView!,
          call.data as _WebRequest,
          budget,
        ),
        _Rpc.interactive => await _interactive(
          webView!,
          call.data as _WebRequest,
        ),
      };
      remaining();
      call.reply.send(_Answer(value: value));
    } catch (error) {
      call.reply.send(_Answer(error: _transferError(error)));
    }
  }

  static Future<NetworkResponse> _sendHttp(
    HttpClientPort http,
    NetworkRequest request,
    Duration budget,
  ) {
    if (budget <= Duration.zero) {
      throw TimeoutException('TOC rule worker timed out', budget);
    }
    final effectiveTimeout = request.timeout < budget ? request.timeout : budget;
    return http.send(
      NetworkRequest(
        url: request.url,
        method: request.method,
        headers: request.headers,
        body: request.body,
        charset: request.charset,
        timeout: effectiveTimeout,
        followRedirects: request.followRedirects,
        useWebView: request.useWebView,
        coalescingScope: request.coalescingScope,
      ),
    );
  }

  static Future<Object?> _saveCookies(
    CookieStorePort store,
    Object? data,
  ) async {
    final (uri, cookies) = data as (Uri, Map<String, String>);
    await store.saveCookies(uri, cookies);
    return null;
  }

  static Future<Object?> _removeCookieKeys(
    CookieStorePort store,
    Object? data,
  ) async {
    final (uri, names) = data as (Uri, Set<String>);
    await store.removeCookieKeys(uri, names);
    return null;
  }

  static Future<Object?> _removeCookies(CookieStorePort store, Uri uri) async {
    await store.removeCookies(uri);
    return null;
  }

  static Future<Object?> _clearCookies(CookieStorePort store) async {
    await store.clear();
    return null;
  }

  static Future<WebViewFetchResult> _headless(
    WebViewBridgePort bridge,
    _WebRequest request,
    Duration budget,
  ) => bridge.fetchWithHeadlessWebView(
    url: request.url,
    html: request.html,
    js: request.js,
    body: request.body,
    headers: request.headers,
    overrideUrlRegex: request.overrideUrlRegex,
    sourceRegex: request.sourceRegex,
    ajaxRegex: request.ajaxRegex,
    timeout: request.timeout < budget ? request.timeout : budget,
  );

  static Future<InteractiveBrowserResult> _interactive(
    WebViewBridgePort bridge,
    _WebRequest request,
  ) => bridge.openInteractiveBrowser(
    url: request.url,
    title: request.title,
    headers: request.headers,
    initialHtml: request.html,
  );

  static Future<void> _execute(_Task task) async {
    final ua = task.userAgent == null
        ? null
        : (HostUserAgentStore()..loadFromJson(task.userAgent!));
    final bridge = _WorkerBridge(task.host, ua);
    final http = task.hasHttp ? bridge : null;
    final cookies = task.hasCookies ? bridge : null;
    final webView = task.hasWebView ? bridge : null;
    final runtime = LegadoJsRuntime(
      httpClient: http,
      cookieStore: cookies,
      webViewBridge: webView,
      compilationCache: SourceJsCompilationCache(),
    )..restoreTocBindings(task.state);
    try {
      await runtime.runWithIsolatedContext(() async {
        final chapters = await LocalRuleExecutor(
          httpClient: http,
          cookieStore: cookies,
          webViewBridge: webView,
          userAgentStore: ua,
          jsRuntime: runtime,
        ).getChapterList(task.source, task.book);
        task.host.send(
          _Done(
            chapters: chapters,
            state: runtime.snapshotTocBindings(task.source.url, task.book.id),
          ),
        );
      });
    } catch (error) {
      task.host.send(_Done(error: _transferError(error)));
    }
  }

  static Object _transferError(Object error) => switch (error) {
    TimeoutException _ ||
    UnsupportedRuleException _ ||
    AntiBotChallengeException _ ||
    TocHttpStatusException _ ||
    SourceRequestDiscardedException _ => error,
    FormatException _ => const FormatException(
      'Invalid source address or data',
    ),
    _ => StateError('TOC rule or transport failed'),
  };
}

class _WorkerGate {
  _WorkerGate(this.maximum);

  final int maximum;
  int _active = 0;
  final _waiters = Queue<Completer<void>>();

  Future<void> acquire(Duration timeout) async {
    if (_active < maximum) {
      _active++;
      return;
    }
    final waiter = Completer<void>();
    _waiters.add(waiter);
    try {
      await waiter.future.timeout(timeout);
    } catch (_) {
      if (!_waiters.remove(waiter)) release();
      rethrow;
    }
  }

  void release() {
    if (_waiters.isEmpty) {
      _active--;
    } else {
      _waiters.removeFirst().complete();
    }
  }
}

class _WorkerBridge
    implements HttpClientPort, CookieStorePort, WebViewBridgePort {
  _WorkerBridge(this._host, this._userAgent);

  final SendPort _host;
  final HostUserAgentStore? _userAgent;
  final _cookieCache = <String, Future<Map<String, String>>>{};
  Future<String>? _defaultUserAgent;

  Future<T> _call<T>(_Rpc method, [Object? data]) async {
    final port = ReceivePort();
    try {
      _host.send(_Call(method, data, port.sendPort));
      final answer = await port.first as _Answer;
      if (answer.error case final error?) throw error;
      return answer.value as T;
    } finally {
      port.close();
    }
  }

  @override
  Future<NetworkResponse> send(NetworkRequest request) async {
    try {
      return await _call(_Rpc.http, request);
    } finally {
      _cookieCache.clear();
    }
  }

  @override
  Future<Map<String, String>> loadCookies(Uri uri) {
    final key = uri.host.toLowerCase();
    final existing = _cookieCache[key];
    if (existing != null) return existing;
    final future = _call<Map<String, String>>(_Rpc.cookies, uri);
    _cookieCache[key] = future;
    future.catchError((_) {
      if (identical(_cookieCache[key], future)) {
        _cookieCache.remove(key);
      }
      return const <String, String>{};
    });
    return future;
  }

  @override
  Future<void> saveCookies(Uri uri, Map<String, String> cookies) async {
    _cookieCache.clear();
    await _call<Object?>(_Rpc.saveCookies, (uri, cookies));
  }

  @override
  Future<void> removeCookieKeys(Uri uri, Set<String> names) async {
    _cookieCache.clear();
    await _call<Object?>(_Rpc.removeCookieKeys, (uri, names));
  }

  @override
  Future<void> removeCookies(Uri uri) async {
    _cookieCache.clear();
    await _call<Object?>(_Rpc.removeCookies, uri);
  }

  @override
  Future<void> clear() async {
    _cookieCache.clear();
    await _call<Object?>(_Rpc.clearCookies);
  }

  @override
  Future<String> getDefaultUserAgent() {
    final existing = _defaultUserAgent;
    if (existing != null) return existing;
    final future = _call<String>(_Rpc.userAgent);
    _defaultUserAgent = future;
    future.catchError((_) {
      if (identical(_defaultUserAgent, future)) {
        _defaultUserAgent = null;
      }
      return '';
    });
    return future;
  }

  @override
  Future<WebViewFetchResult> fetchWithHeadlessWebView({
    required String url,
    String? html,
    String? js,
    String? body,
    Map<String, String> headers = const {},
    String? overrideUrlRegex,
    String? sourceRegex,
    String? ajaxRegex,
    Duration timeout = const Duration(seconds: 20),
  }) async {
    try {
      return await _call(
        _Rpc.headless,
        _WebRequest(
          url: url,
          html: html,
          js: js,
          body: body,
          headers: headers,
          overrideUrlRegex: overrideUrlRegex,
          sourceRegex: sourceRegex,
          ajaxRegex: ajaxRegex,
          timeout: timeout,
        ),
      );
    } finally {
      _cookieCache.clear();
    }
  }

  @override
  Future<InteractiveBrowserResult> openInteractiveBrowser({
    required String url,
    String title = '浏览器验证',
    Map<String, String> headers = const {},
    String? initialHtml,
    Map<String, FutureOr<dynamic> Function(List<dynamic>)>? customJsHandlers,
    Future<bool> Function(String url)? shouldOverrideUrlLoading,
    bool showVerifyAction = true,
  }) async {
    if (customJsHandlers != null || shouldOverrideUrlLoading != null) {
      throw const UnsupportedRuleException(
        'Custom WebView callbacks cannot run in a rule worker',
      );
    }
    try {
      final result = await _call<InteractiveBrowserResult>(
        _Rpc.interactive,
        _WebRequest(
          url: url,
          title: title,
          headers: headers,
          html: initialHtml,
        ),
      );
      final uri = Uri.tryParse(result.finalUrl.isEmpty ? url : result.finalUrl);
      if (result.completed && uri != null && result.userAgent != null) {
        _userAgent?.markVerified(uri, result.userAgent!);
      }
      return result;
    } finally {
      _cookieCache.clear();
    }
  }
}

enum _Rpc {
  http,
  cookies,
  saveCookies,
  removeCookieKeys,
  removeCookies,
  clearCookies,
  userAgent,
  headless,
  interactive,
}

class _Call {
  const _Call(this.kind, this.data, this.reply);
  final _Rpc kind;
  final Object? data;
  final SendPort reply;
}

class _Answer {
  const _Answer({this.value, this.error});
  final Object? value;
  final Object? error;
}

class _Done {
  const _Done({this.chapters, this.state, this.error});
  final List<BookChapter>? chapters;
  final TocBindingSnapshot? state;
  final Object? error;
}

class _Task {
  const _Task(
    this.host,
    this.source,
    this.book,
    this.state,
    this.hasHttp,
    this.hasCookies,
    this.hasWebView,
    this.userAgent,
  );
  final SendPort host;
  final BookSource source;
  final Book book;
  final TocBindingSnapshot state;
  final bool hasHttp;
  final bool hasCookies;
  final bool hasWebView;
  final Map<String, Object?>? userAgent;
}

class _WebRequest {
  const _WebRequest({
    required this.url,
    this.html,
    this.js,
    this.body,
    this.headers = const {},
    this.overrideUrlRegex,
    this.sourceRegex,
    this.ajaxRegex,
    this.timeout = const Duration(seconds: 20),
    this.title = '浏览器验证',
  });
  final String url;
  final String? html;
  final String? js;
  final String? body;
  final Map<String, String> headers;
  final String? overrideUrlRegex;
  final String? sourceRegex;
  final String? ajaxRegex;
  final Duration timeout;
  final String title;
}
