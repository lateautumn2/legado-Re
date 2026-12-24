import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:core_domain/core_domain.dart';
import 'package:core_network/core_network.dart';
import 'package:crypto/crypto.dart';
import 'package:design_system/design_system.dart';
import 'package:feature_reader/feature_reader.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reader_app/app/webview/qysg_invocation_scope.dart';
import 'package:rule_engine/rule_engine.dart';

class _QysgSessionState {
  final invocation = QysgInvocationScope();
  QysgFindTransportState? findTransport;
  AntiBotChallengeException? lastChallenge;
  bool openedInteractiveBrowser = false;
  bool refreshExplore = false;
  String? capturedVideoUrl;
  final List<String> toasts = <String>[];
  int interactiveDepth = 0;
}

class _QysgRuntimeSession {
  _QysgRuntimeSession({
    required this.cacheKey,
    required this.headless,
    required this.readyCompleter,
    required this.cacheMap,
    required this.state,
  });

  final String cacheKey;
  final HeadlessInAppWebView headless;
  final Completer<void> readyCompleter;
  final Map<String, String> cacheMap;
  final _QysgSessionState state;
  bool disposed = false;
  int inFlightCount = 0;
  int lastUsedMs = DateTime.now().millisecondsSinceEpoch;
  Future<void> _serial = Future<void>.value();

  Future<T> runExclusive<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    inFlightCount++;
    _serial = _serial.catchError((Object _) {}).then((_) async {
      try {
        completer.complete(await action());
      } catch (error, stackTrace) {
        completer.completeError(error, stackTrace);
      } finally {
        inFlightCount = inFlightCount > 0 ? inFlightCount - 1 : 0;
        lastUsedMs = DateTime.now().millisecondsSinceEpoch;
      }
    });
    return completer.future;
  }
}

class _QysgCallResult {
  const _QysgCallResult({
    required this.value,
    this.challenge,
    this.openedInteractiveBrowser = false,
    this.refreshExplore = false,
    this.capturedVideoUrl,
    this.toasts = const <String>[],
  });

  final dynamic value;
  final AntiBotChallengeException? challenge;
  final bool openedInteractiveBrowser;
  final bool refreshExplore;
  final String? capturedVideoUrl;
  final List<String> toasts;
}

class QysgWebViewExecutor implements QysgSourceExecutorPort {
  QysgWebViewExecutor({
    required HttpClientPort httpClient,
    required CookieStorePort cookieStore,
    required WebViewBridgePort webViewBridge,
    required this.navigatorKey,
    HostUserAgentStore? userAgentStore,
    this.onLog,
    this.onAddBookUrl,
    this.onSaveSourceVariable,
    this.onLoadSourceCache,
    this.onSaveSourceCache,
    this.appVersion = '1.0.0',
    this.buildNumber = 1,
    this.maxCachedSessions = 3,
  }) : _httpClient = httpClient,
       _cookieStore = cookieStore,
       _webViewBridge = webViewBridge,
       _userAgentStore = userAgentStore;

  final HttpClientPort _httpClient;
  final CookieStorePort _cookieStore;
  final WebViewBridgePort _webViewBridge;
  final HostUserAgentStore? _userAgentStore;
  final GlobalKey<NavigatorState> navigatorKey;
  final void Function(String message)? onLog;
  final Future<void> Function(String bookUrl)? onAddBookUrl;
  final Future<void> Function(String sourceUrl, String variable)?
  onSaveSourceVariable;
  final String? Function(String sourceUrl)? onLoadSourceCache;
  final Future<void> Function(String sourceUrl, String serialized)?
  onSaveSourceCache;
  final String appVersion;
  final int buildNumber;
  final int maxCachedSessions;

  final Map<String, _QysgRuntimeSession> _sessions =
      <String, _QysgRuntimeSession>{};
  final Map<String, Map<String, String>> _sourceCaches =
      <String, Map<String, String>>{};
  final Map<String, String> _globalCache = <String, String>{};
  final Map<String, List<String>> _svgStore = <String, List<String>>{};
  final Map<String, ({String html, int fetchedAtMs})> _remoteHtmlCache =
      <String, ({String html, int fetchedAtMs})>{};
  final Map<String, Future<String>> _inFlightRemoteHtml =
      <String, Future<String>>{};
  final Map<String, Timer> _cachePersistTimers = <String, Timer>{};
  final Map<String, String> _pendingCachePayloads = <String, String>{};
  static const int _remoteHtmlTtlMs = 30 * 60 * 1000;
  static const Duration _cachePersistDebounce = Duration(milliseconds: 250);
  final List<String> _lastDebugLogs = <String>[];

  Future<void> _persistSourceCache(
    String sourceUrl,
    Map<String, String> cacheMap,
  ) async {
    if (onSaveSourceCache == null) {
      return;
    }
    _pendingCachePayloads[sourceUrl] = jsonEncode(cacheMap);
    _cachePersistTimers.remove(sourceUrl)?.cancel();
    _cachePersistTimers[sourceUrl] = Timer(_cachePersistDebounce, () {
      unawaited(_flushSourceCache(sourceUrl));
    });
  }

  Future<void> _flushSourceCache(String sourceUrl) async {
    _cachePersistTimers.remove(sourceUrl)?.cancel();
    final payload = _pendingCachePayloads.remove(sourceUrl);
    final saver = onSaveSourceCache;
    if (saver == null || payload == null) {
      return;
    }
    try {
      await saver(sourceUrl, payload);
    } catch (_) {}
  }

  /// Selects the least-recently-used idle session key for cache eviction.
  /// Active sessions (`active == true`) are never evicted.
  static K? selectEvictionKey<K>(
    Iterable<({K key, int lastUsedMs, bool active})> entries,
  ) {
    K? oldestKey;
    int? oldestMs;
    for (final entry in entries) {
      if (entry.active) {
        continue;
      }
      if (oldestMs == null || entry.lastUsedMs < oldestMs) {
        oldestMs = entry.lastUsedMs;
        oldestKey = entry.key;
      }
    }
    return oldestKey;
  }

  String _sessionKey(BookSource source, String effectiveHtml) {
    final digest = sha256
        .convert(utf8.encode(effectiveHtml))
        .toString()
        .substring(0, 16);
    return '${source.url}|$digest';
  }

  Future<String> _resolveEffectiveHtml(BookSource source) async {
    final raw = (source.qysgHtml ?? '').trim();
    if (raw.isEmpty) {
      throw StateError('轻悦时光书源「${source.name}」缺少 HTML 脚本内容');
    }
    if (!BookSource.looksLikeQysgRemoteHtmlUrl(raw)) {
      return raw;
    }

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final cached = _remoteHtmlCache[raw];
    if (cached != null && nowMs - cached.fetchedAtMs < _remoteHtmlTtlMs) {
      return cached.html;
    }

    final existing = _inFlightRemoteHtml[raw];
    if (existing != null) {
      return existing;
    }

    final future = () async {
      String? fetchedHtml;
      Object? lastError;
      try {
        final response = await _httpClient.send(
          NetworkRequest(
            url: raw,
            method: 'GET',
            headers: const <String, String>{
              'Accept': 'text/html,application/xhtml+xml,*/*;q=0.8',
            },
            timeout: const Duration(seconds: 20),
          ),
        );
        if (response.statusCode < 400 &&
            BookSource.looksLikeQysgHtml(response.body)) {
          fetchedHtml = response.body;
        } else if (QysgBridgeHelpers.isAntiBotChallenge(
          statusCode: response.statusCode,
          headers: response.headers,
          body: response.body,
        )) {
          final viaWeb = await _webViewBridge.fetchWithHeadlessWebView(
            url: raw,
            timeout: const Duration(seconds: 20),
          );
          if (BookSource.looksLikeQysgHtml(viaWeb.html)) {
            fetchedHtml = viaWeb.html;
          }
        } else {
          lastError = StateError('HTTP ${response.statusCode}');
        }
      } catch (error) {
        lastError = error;
      }

      if (fetchedHtml == null && cached != null) {
        onLog?.call('远程 QYSG 脚本刷新失败，沿用缓存: $raw ($lastError)');
        return cached.html;
      }
      if (fetchedHtml == null) {
        throw StateError(
          '无法拉取远程轻悦时光书源脚本 ($raw)${lastError == null ? '' : ': $lastError'}',
        );
      }
      _remoteHtmlCache[raw] = (
        html: fetchedHtml,
        fetchedAtMs: DateTime.now().millisecondsSinceEpoch,
      );
      return fetchedHtml;
    }();
    _inFlightRemoteHtml[raw] = future;
    try {
      return await future;
    } finally {
      if (identical(_inFlightRemoteHtml[raw], future)) {
        unawaited(_inFlightRemoteHtml.remove(raw));
      }
    }
  }

  String _devicePlatformName() {
    if (Platform.isAndroid) {
      return 'android';
    }
    if (Platform.isIOS) {
      return 'ios';
    }
    if (Platform.isWindows) {
      return 'windows';
    }
    if (Platform.isMacOS) {
      return 'macos';
    }
    if (Platform.isLinux) {
      return 'linux';
    }
    return 'unknown';
  }

  Future<_QysgRuntimeSession> _acquireSession(BookSource source) async {
    final html = await _resolveEffectiveHtml(source);

    final key = _sessionKey(source, html);
    final existing = _sessions[key];
    if (existing != null && !existing.disposed) {
      existing.lastUsedMs = DateTime.now().millisecondsSinceEpoch;
      if (source.variable.isNotEmpty) {
        existing.cacheMap['LoginInfo'] = source.variable;
      }
      await existing.readyCompleter.future.timeout(
        const Duration(seconds: 20),
        onTimeout: () {},
      );
      if (!existing.disposed) {
        return existing;
      }
    }

    if (_sessions.length >= maxCachedSessions) {
      final evictKey = selectEvictionKey<String>(
        _sessions.values.map(
          (item) => (
            key: item.cacheKey,
            lastUsedMs: item.lastUsedMs,
            active: item.disposed || item.inFlightCount > 0,
          ),
        ),
      );
      final oldest = evictKey == null ? null : _sessions[evictKey];
      if (oldest != null) {
        _retireSession(oldest);
      }
    }

    final readyCompleter = Completer<void>();
    final cacheMap = _sourceCaches.putIfAbsent(source.url, () {
      final loaded = <String, String>{};
      final raw = onLoadSourceCache?.call(source.url);
      if (raw != null && raw.trim().startsWith('{')) {
        try {
          final decoded = jsonDecode(raw);
          if (decoded is Map) {
            for (final entry in decoded.entries) {
              if (entry.key != null && entry.value != null) {
                loaded[entry.key.toString()] = entry.value.toString();
              }
            }
          }
        } catch (_) {}
      }
      return loaded;
    });
    if (source.variable.isNotEmpty && !cacheMap.containsKey('LoginInfo')) {
      cacheMap['LoginInfo'] = source.variable;
    }

    final defaultUa = await _webViewBridge.getDefaultUserAgent();
    final safeBaseUrl = QysgBridgeHelpers.normalizeQysgUrl(source.url);
    var initHookCalled = false;
    final sessionState = _QysgSessionState();

    late final HeadlessInAppWebView headless;
    headless = HeadlessInAppWebView(
      initialData: InAppWebViewInitialData(
        data: html,
        baseUrl: safeBaseUrl.startsWith('http') ? WebUri(safeBaseUrl) : null,
      ),
      initialSettings: InAppWebViewSettings(
        javaScriptEnabled: true,
        domStorageEnabled: true,
        databaseEnabled: true,
        thirdPartyCookiesEnabled: true,
        sharedCookiesEnabled: true,
        mixedContentMode: MixedContentMode.MIXED_CONTENT_COMPATIBILITY_MODE,
        userAgent: defaultUa,
      ),
      onWebViewCreated: (controller) {
        _registerQysgHandlers(
          controller: controller,
          source: source,
          cacheMap: cacheMap,
          defaultUa: defaultUa,
          sessionState: sessionState,
        );
      },
      onLoadStop: (controller, loadedUrl) async {
        try {
          await controller.evaluateJavascript(
            source: '''
              if (typeof cache !== 'undefined') {
                if (!cache.getMemory && cache.get) { cache.getMemory = (k) => cache.get(k); }
                if (!cache.putMemory && cache.set) { cache.putMemory = (k, v) => cache.set(k, v); }
              }
            ''',
          );
          if (!initHookCalled) {
            initHookCalled = true;
            await controller
                .callAsyncJavaScript(
                  functionBody:
                      'if (typeof init === "function") { await init(); }',
                )
                .timeout(const Duration(seconds: 15), onTimeout: () => null);
          }
        } catch (_) {
          // Non-fatal; complete readiness below so source calls can proceed.
        } finally {
          if (!readyCompleter.isCompleted) {
            readyCompleter.complete();
          }
        }
      },
      onConsoleMessage: (controller, message) {
        onLog?.call('[qysg:console] ${message.message}');
      },
      onJsAlert: (controller, request) async {
        final msg = request.message?.trim() ?? '';
        if (msg.isNotEmpty) {
          sessionState.toasts.add(msg);
          _showSnackBar(msg, duration: const Duration(seconds: 4));
          onLog?.call('[qysg:alert] $msg');
        }
        return JsAlertResponse(handledByClient: true);
      },
      onJsConfirm: (controller, request) async {
        final msg = request.message?.trim() ?? '';
        if (msg.isNotEmpty) {
          sessionState.toasts.add(msg);
          onLog?.call('[qysg:confirm] $msg');
        }
        return JsConfirmResponse(
          handledByClient: true,
          action: JsConfirmResponseAction.CONFIRM,
        );
      },
      onJsPrompt: (controller, request) async {
        final msg = request.message?.trim() ?? '';
        if (msg.isNotEmpty) {
          onLog?.call('[qysg:prompt] $msg');
        }
        return JsPromptResponse(
          handledByClient: true,
          action: JsPromptResponseAction.CANCEL,
        );
      },
    );

    final session = _QysgRuntimeSession(
      cacheKey: key,
      headless: headless,
      readyCompleter: readyCompleter,
      cacheMap: cacheMap,
      state: sessionState,
    );
    _sessions[key] = session;

    try {
      await session.runExclusive(
        () => sessionState.invocation.run(() async {
          await headless.run();
          await readyCompleter.future.timeout(
            const Duration(seconds: 20),
            onTimeout: () {},
          );
        }),
      );
    } catch (_) {
      _retireSession(session);
      rethrow;
    }
    return session;
  }

  void _retireSession(_QysgRuntimeSession session) {
    if (identical(_sessions[session.cacheKey], session)) {
      _sessions.remove(session.cacheKey);
    }
    if (session.disposed) return;
    session.disposed = true;
    unawaited(_disposeSession(session));
  }

  Future<void> _disposeSession(_QysgRuntimeSession session) async {
    try {
      await session.headless.dispose();
    } catch (_) {
      // An already disconnected native WebView must not disturb a new one.
    }
  }

  void _registerQysgHandlers({
    required InAppWebViewController controller,
    required BookSource source,
    required Map<String, String> cacheMap,
    required String defaultUa,
    required _QysgSessionState sessionState,
  }) {
    void register({
      required String handlerName,
      required FutureOr<dynamic> Function(List<dynamic>) callback,
    }) {
      controller.addJavaScriptHandler(
        handlerName: handlerName,
        callback: (List<dynamic> args) => sessionState.invocation.dispatch(() {
          if (handlerName == 'http' ||
              handlerName == 'webview' ||
              handlerName == 'webviewajax') {
            return _runTransportCallback(sessionState, () => callback(args));
          }
          return callback(args);
        }),
      );
    }

    register(handlerName: 'CookieJar', callback: (List<dynamic> args) => true);

    register(handlerName: 'buildNumber', callback: (_) => buildNumber);
    register(handlerName: 'version', callback: (_) => appVersion);
    register(
      handlerName: 'id',
      callback: (_) => 'legado-flutter-${source.url.hashCode.abs()}',
    );
    register(handlerName: 'device', callback: (_) => _devicePlatformName());
    register(handlerName: 'getLoginUser', callback: (_) => '');
    register(handlerName: 'getWebViewUA', callback: (_) => defaultUa);
    register(handlerName: 'getsourceurl', callback: (_) => source.url);
    register(handlerName: 'getsearch', callback: (_) => -1);
    register(
      handlerName: 'getWidth',
      callback: (_) {
        final ctx = navigatorKey.currentContext;
        return ctx != null ? MediaQuery.sizeOf(ctx).width.round() : 390;
      },
    );
    register(
      handlerName: 'getHeight',
      callback: (_) {
        final ctx = navigatorKey.currentContext;
        return ctx != null ? MediaQuery.sizeOf(ctx).height.round() : 844;
      },
    );
    register(handlerName: 'getReadBook', callback: (_) => null);
    register(
      handlerName: 'refreshExplore',
      callback: (_) {
        sessionState.refreshExplore = true;
        return true;
      },
    );
    register(handlerName: 'refreshContent', callback: (_) => true);
    register(
      handlerName: 'searchbook',
      callback: (List<dynamic> args) {
        final key = args.isNotEmpty ? (args[0]?.toString() ?? '') : '';
        onLog?.call('[qysg:searchbook] $key');
        return true;
      },
    );
    register(
      handlerName: 'setHtml',
      callback: (List<dynamic> args) {
        final htmlLen = args.isNotEmpty ? (args[0]?.toString().length ?? 0) : 0;
        onLog?.call('[qysg:setHtml] len=$htmlLen');
        return true;
      },
    );
    register(
      handlerName: 'addsvg',
      callback: (List<dynamic> args) {
        final svg = args.isNotEmpty ? (args[0]?.toString() ?? '') : '';
        if (svg.isNotEmpty) {
          _svgStore.putIfAbsent(source.url, () => <String>[]).add(svg);
        }
        return true;
      },
    );
    register(
      handlerName: 'getsvg',
      callback: (_) => _svgStore[source.url] ?? const <String>[],
    );
    register(
      handlerName: 'showsvg',
      callback: (_) {
        sessionState.toasts.add('段评气泡样式暂不支持编辑，已保留默认样式');
        _showSnackBar(
          '段评气泡样式暂不支持编辑，已保留默认样式',
          duration: const Duration(seconds: 3),
        );
        return true;
      },
    );
    register(
      handlerName: 'log',
      callback: (List<dynamic> args) {
        final msg = args.isNotEmpty ? (args[0]?.toString() ?? '') : '';
        onLog?.call('[qysg] $msg');
        return true;
      },
    );
    register(
      handlerName: 'text',
      callback: (List<dynamic> args) {
        final text = args.length > 1 ? (args[1]?.toString() ?? '') : '';
        if (text.isNotEmpty) {
          _lastDebugLogs.add(text);
          if (_lastDebugLogs.length > 10) {
            _lastDebugLogs.removeAt(0);
          }
        }
        return true;
      },
    );
    register(
      handlerName: 'showToast',
      callback: (List<dynamic> args) {
        final msg = args.isNotEmpty ? (args[0]?.toString() ?? '') : '';
        if (msg.trim().isNotEmpty) {
          sessionState.toasts.add(msg);
        }
        _showSnackBar(msg, duration: const Duration(seconds: 3));
        return true;
      },
    );
    register(
      handlerName: 'showLongToast',
      callback: (List<dynamic> args) {
        final msg = args.isNotEmpty ? (args[0]?.toString() ?? '') : '';
        if (msg.trim().isNotEmpty) {
          sessionState.toasts.add(msg);
        }
        _showSnackBar(msg, duration: const Duration(seconds: 8));
        return true;
      },
    );
    register(
      handlerName: 'htmlToText',
      callback: (List<dynamic> args) {
        final raw = args.isNotEmpty ? (args[0]?.toString() ?? '') : '';
        return QysgBridgeHelpers.htmlToText(raw);
      },
    );
    register(
      handlerName: 'toTraditional',
      callback: (List<dynamic> args) {
        final raw = args.isNotEmpty ? (args[0]?.toString() ?? '') : '';
        return ChineseConverter.toTraditional(raw);
      },
    );
    register(
      handlerName: 'toSimplified',
      callback: (List<dynamic> args) {
        final raw = args.isNotEmpty ? (args[0]?.toString() ?? '') : '';
        return ChineseConverter.toSimplified(raw);
      },
    );
    register(
      handlerName: 'utf8ToGbkUrlEncoded',
      callback: (List<dynamic> args) {
        final raw = args.isNotEmpty ? (args[0]?.toString() ?? '') : '';
        return QysgBridgeHelpers.utf8ToGbkUrlEncoded(raw);
      },
    );
    register(
      handlerName: 'base64encode',
      callback: (List<dynamic> args) {
        final raw = args.isNotEmpty ? (args[0]?.toString() ?? '') : '';
        return base64Encode(utf8.encode(raw));
      },
    );
    register(
      handlerName: 'base64decode',
      callback: (List<dynamic> args) {
        final raw = args.isNotEmpty ? (args[0]?.toString() ?? '') : '';
        try {
          return utf8.decode(base64Decode(raw.trim()), allowMalformed: true);
        } catch (_) {
          return '';
        }
      },
    );

    register(
      handlerName: 'cache.get',
      callback: (List<dynamic> args) {
        final key = args.isNotEmpty ? (args[0]?.toString() ?? '') : '';
        return cacheMap[key] ?? '';
      },
    );
    register(
      handlerName: 'cache.set',
      callback: (List<dynamic> args) async {
        final key = args.isNotEmpty ? (args[0]?.toString() ?? '') : '';
        final val = args.length > 1 ? (args[1]?.toString() ?? '') : '';
        cacheMap[key] = val;
        if (key == 'LoginInfo' && onSaveSourceVariable != null) {
          await onSaveSourceVariable!(source.url, val).timeout(
            const Duration(seconds: 10),
            onTimeout: () {},
          );
        }
        await _persistSourceCache(source.url, cacheMap);
        return true;
      },
    );
    register(
      handlerName: 'cache.remove',
      callback: (List<dynamic> args) async {
        final key = args.isNotEmpty ? (args[0]?.toString() ?? '') : '';
        cacheMap.remove(key);
        await _persistSourceCache(source.url, cacheMap);
        return true;
      },
    );
    register(
      handlerName: 'cache.allget',
      callback: (List<dynamic> args) {
        final key = args.isNotEmpty ? (args[0]?.toString() ?? '') : '';
        return _globalCache[key] ?? '';
      },
    );
    register(
      handlerName: 'cache.allset',
      callback: (List<dynamic> args) {
        final key = args.isNotEmpty ? (args[0]?.toString() ?? '') : '';
        final val = args.length > 1 ? (args[1]?.toString() ?? '') : '';
        _globalCache[key] = val;
        return true;
      },
    );
    register(
      handlerName: 'cache.allremove',
      callback: (List<dynamic> args) {
        final key = args.isNotEmpty ? (args[0]?.toString() ?? '') : '';
        _globalCache.remove(key);
        return true;
      },
    );
    register(
      handlerName: 'cache.getMemory',
      callback: (List<dynamic> args) {
        final key = args.isNotEmpty ? (args[0]?.toString() ?? '') : '';
        return cacheMap[key] ?? '';
      },
    );
    register(
      handlerName: 'cache.putMemory',
      callback: (List<dynamic> args) {
        final key = args.isNotEmpty ? (args[0]?.toString() ?? '') : '';
        final val = args.length > 1 ? (args[1]?.toString() ?? '') : '';
        cacheMap[key] = val;
        return true;
      },
    );

    register(
      handlerName: 'cookie.get',
      callback: (List<dynamic> args) async {
        final rawUrl = args.isNotEmpty ? (args[0]?.toString() ?? '') : '';
        final uri = Uri.tryParse(QysgBridgeHelpers.normalizeQysgUrl(rawUrl));
        if (uri == null || uri.host.isEmpty) {
          return '';
        }
        final cookies = await _cookieStore.loadCookies(uri);
        return cookies.entries
            .map((entry) => '${entry.key}=${entry.value}')
            .join('; ');
      },
    );
    register(
      handlerName: 'cookie.remove',
      callback: (List<dynamic> args) async {
        final rawUrl = args.isNotEmpty ? (args[0]?.toString() ?? '') : '';
        final uri = Uri.tryParse(QysgBridgeHelpers.normalizeQysgUrl(rawUrl));
        if (uri != null && uri.host.isNotEmpty) {
          await _cookieStore.removeCookies(uri);
        }
        return true;
      },
    );
    register(
      handlerName: 'cookie.set',
      callback: (List<dynamic> args) async {
        final rawUrl = args.isNotEmpty ? (args[0]?.toString() ?? '') : '';
        final cookieStr = args.length > 1 ? (args[1]?.toString() ?? '') : '';
        final uri = Uri.tryParse(QysgBridgeHelpers.normalizeQysgUrl(rawUrl));
        if (uri != null && uri.host.isNotEmpty) {
          final parsed = <String, String>{};
          for (final part in cookieStr.split(';')) {
            final eq = part.indexOf('=');
            if (eq > 0) {
              parsed[part.substring(0, eq).trim()] = part
                  .substring(eq + 1)
                  .trim();
            }
          }
          if (parsed.isNotEmpty) {
            await _cookieStore.saveCookies(uri, parsed);
          }
        }
        return true;
      },
    );
    register(
      handlerName: 'cookie.setcookie',
      callback: (List<dynamic> args) async {
        final rawUrl = args.isNotEmpty ? (args[0]?.toString() ?? '') : '';
        final name = args.length > 1 ? (args[1]?.toString() ?? '') : '';
        final value = args.length > 2 ? (args[2]?.toString() ?? '') : '';
        final uri = Uri.tryParse(QysgBridgeHelpers.normalizeQysgUrl(rawUrl));
        if (uri != null && uri.host.isNotEmpty && name.isNotEmpty) {
          await _cookieStore.saveCookies(uri, <String, String>{name: value});
        }
        return true;
      },
    );
    register(
      handlerName: 'cookie.getCookie',
      callback: (List<dynamic> args) async {
        final rawUrl = args.isNotEmpty ? (args[0]?.toString() ?? '') : '';
        final name = args.length > 1 ? (args[1]?.toString() ?? '') : '';
        final uri = Uri.tryParse(QysgBridgeHelpers.normalizeQysgUrl(rawUrl));
        if (uri == null || uri.host.isEmpty || name.isEmpty) {
          return '';
        }
        final cookies = await _cookieStore.loadCookies(uri);
        return cookies[name] ?? '';
      },
    );

    register(
      handlerName: 'http',
      callback: (List<dynamic> args) async {
        final token = sessionState.invocation.token;
        final transport = sessionState.findTransport;
        final method = (args.isNotEmpty ? args[0]?.toString() : 'get') ?? 'get';
        final rawUrl = (args.length > 1 ? args[1]?.toString() : '') ?? '';
        final rawBodyArg = args.length > 2 ? args[2] : null;
        final body = rawBodyArg == null
            ? ''
            : (rawBodyArg is Map || rawBodyArg is List)
            ? jsonEncode(rawBodyArg)
            : rawBodyArg.toString();
        final headers = QysgBridgeHelpers.unwrapHeadersJson(
          args.length > 3 ? args[3] : null,
        );
        final follow = (args.length <= 4 || args[4] == null)
            ? true
            : (args[4] == true || args[4]?.toString().toLowerCase() == 'true');
        final contentType = args.length > 5 ? (args[5]?.toString() ?? '') : '';
        final mergedHeaders = <String, String>{
          ...headers,
          if (contentType.trim().isNotEmpty &&
              !headers.keys.any((k) => k.toLowerCase() == 'content-type'))
            'Content-Type': contentType.trim()
          else if ((rawBodyArg is Map || rawBodyArg is List) &&
              !headers.keys.any((k) => k.toLowerCase() == 'content-type'))
            'Content-Type': 'application/json',
        };
        var targetUrl = QysgBridgeHelpers.normalizeQysgUrl(rawUrl);
        if (!targetUrl.startsWith('http://') &&
            !targetUrl.startsWith('https://')) {
          final baseUri = Uri.tryParse(
            QysgBridgeHelpers.normalizeQysgUrl(source.url),
          );
          if (baseUri != null && baseUri.hasScheme && targetUrl.isNotEmpty) {
            targetUrl = baseUri.resolve(targetUrl).toString();
          }
        }
        targetUrl = targetUrl.replaceFirstMapped(
          RegExp(r'^(https?://[^/]+)//+'),
          (m) => '${m.group(1)}/',
        );
        try {
          var response = await _httpClient.send(
            NetworkRequest(
              url: targetUrl,
              method: method.toUpperCase(),
              headers: mergedHeaders,
              body: body.isEmpty ? null : body,
              followRedirects: follow,
              timeout: const Duration(seconds: 20),
            ),
          );
          if (!sessionState.invocation.owns(token)) return null;
          final resolvedUrl = response.finalUrl.isNotEmpty
              ? response.finalUrl
              : targetUrl;
          final targetUri = Uri.tryParse(resolvedUrl);
          var challenged = QysgBridgeHelpers.isAntiBotChallenge(
            statusCode: response.statusCode,
            headers: response.headers,
            body: response.body,
          );
          final reqUri = Uri.tryParse(targetUrl);
          if (challenged &&
              method.toUpperCase() == 'GET' &&
              ((targetUri != null &&
                      (_userAgentStore?.isRecentlyVerified(targetUri) ??
                          false)) ||
                  (reqUri != null &&
                      (_userAgentStore?.isRecentlyVerified(reqUri) ?? false)))) {
            final fallback = await _webViewBridge.fetchWithHeadlessWebView(
              url: targetUrl,
              headers: mergedHeaders,
              timeout: _transportTimeout(),
            );
            final fallbackChallenged = QysgBridgeHelpers.isAntiBotChallenge(
              statusCode: 200,
              headers: const <String, String>{},
              body: fallback.html,
            );
            if (!fallbackChallenged && fallback.html.trim().isNotEmpty) {
              response = NetworkResponse(
                statusCode: 200,
                body: fallback.html,
                rawBytes: utf8.encode(fallback.html),
                headers: response.headers,
                finalUrl: fallback.finalUrl.isNotEmpty
                    ? fallback.finalUrl
                    : targetUrl,
              );
              challenged = false;
            }
          }
          if (!sessionState.invocation.owns(token)) return null;
          transport?.recordResponse(response.statusCode);
          if (challenged) {
            final finalUrl = response.finalUrl.isNotEmpty
                ? response.finalUrl
                : targetUrl;
            sessionState.lastChallenge = AntiBotChallengeException(
              '站点「${source.name}」触发人机验证，请在内置浏览器完成验证',
              challengeUrl: finalUrl,
              statusCode: response.statusCode,
              headers: mergedHeaders,
            );
          }
          final encodedBytes = response.rawBytes.isNotEmpty
              ? base64Encode(response.rawBytes)
              : base64Encode(utf8.encode(response.body));
          final rawHeaderLists = response.rawHeaders.isNotEmpty
              ? response.rawHeaders
              : <String, List<String>>{
                  for (final entry in response.headers.entries)
                    entry.key: <String>[entry.value],
                };
          final finalUrl = response.finalUrl.isNotEmpty
              ? response.finalUrl
              : targetUrl;
          return <String, Object?>{
            'method': method.toLowerCase(),
            'url': finalUrl,
            'realUri': finalUrl,
            'body': encodedBytes,
            'headers': rawHeaderLists,
            'statusCode': response.statusCode,
            'statusMessage':
                response.statusCode >= 200 && response.statusCode < 400
                ? 'OK'
                : 'HTTP ${response.statusCode}',
            'data': response.body,
          };
        } catch (error) {
          if (sessionState.invocation.owns(token)) {
            transport?.recordFailure(error);
          }
          onLog?.call('[qysg:http] ' + error.runtimeType.toString());
          return null;
        }
      },
    );

    register(
      handlerName: 'webview',
      callback: (List<dynamic> args) async {
        final token = sessionState.invocation.token;
        final transport = sessionState.findTransport;
        final rawUrl = args.isNotEmpty ? (args[0]?.toString() ?? '') : '';
        final js = args.length > 1 ? args[1]?.toString() : null;
        final html = args.length > 2 ? args[2]?.toString() : null;
        final body = args.length > 3 ? args[3]?.toString() : null;
        final headers = QysgBridgeHelpers.unwrapHeadersJson(
          args.length > 4 ? args[4] : null,
        );
        final overrideRegex = args.length > 5 ? args[5]?.toString() : null;
        final sourceRegex = args.length > 6 ? args[6]?.toString() : null;
        final fetched = await _webViewBridge.fetchWithHeadlessWebView(
          url: rawUrl,
          js: js,
          html: html,
          body: body,
          headers: headers,
          overrideUrlRegex: overrideRegex,
          sourceRegex: sourceRegex,
          timeout: _transportTimeout(),
        );
        if (!sessionState.invocation.owns(token)) return null;
        if (fetched.matchedResource == null &&
            QysgBridgeHelpers.isAntiBotChallenge(
              statusCode: 200,
              headers: const <String, String>{},
              body: fetched.html,
            )) {
          final resolved = fetched.finalUrl.isNotEmpty
              ? fetched.finalUrl
              : rawUrl;
          sessionState.lastChallenge = AntiBotChallengeException(
            '站点「${source.name}」触发人机验证，请在内置浏览器完成验证',
            challengeUrl: resolved,
            statusCode: 403,
            headers: headers,
          );
        }
        if (fetched.matchedResource?.isNotEmpty == true ||
            fetched.html.trim().isNotEmpty) {
          transport?.recordResponse(200);
        }
        return fetched.matchedResource ?? fetched.html;
      },
    );

    register(
      handlerName: 'webviewajax',
      callback: (List<dynamic> args) async {
        final token = sessionState.invocation.token;
        final transport = sessionState.findTransport;
        final rawUrl = args.isNotEmpty ? (args[0]?.toString() ?? '') : '';
        final html = args.length > 1 ? args[1]?.toString() : null;
        final body = args.length > 2 ? args[2]?.toString() : null;
        final headers = QysgBridgeHelpers.unwrapHeadersJson(
          args.length > 3 ? args[3] : null,
        );
        final ajaxRegex = args.length > 4 ? args[4]?.toString() : null;
        final fetched = await _webViewBridge.fetchWithHeadlessWebView(
          url: rawUrl,
          html: html,
          body: body,
          headers: headers,
          ajaxRegex: ajaxRegex,
          timeout: _transportTimeout(),
        );
        if (!sessionState.invocation.owns(token)) return null;
        if (fetched.matchedResource == null &&
            QysgBridgeHelpers.isAntiBotChallenge(
              statusCode: 200,
              headers: const <String, String>{},
              body: fetched.html,
            )) {
          final resolved = fetched.finalUrl.isNotEmpty
              ? fetched.finalUrl
              : rawUrl;
          sessionState.lastChallenge = AntiBotChallengeException(
            '站点「${source.name}」触发人机验证，请在内置浏览器完成验证',
            challengeUrl: resolved,
            statusCode: 403,
            headers: headers,
          );
        }
        if (fetched.matchedResource?.isNotEmpty == true ||
            fetched.html.trim().isNotEmpty) {
          transport?.recordResponse(200);
        }
        return fetched.matchedResource ?? fetched.html;
      },
    );

    Map<String, FutureOr<dynamic> Function(List<dynamic>)>
    buildInlineHandlers() =>
        <String, FutureOr<dynamic> Function(List<dynamic>)>{
          'cache.get': (List<dynamic> args) {
            final key = args.isNotEmpty ? (args[0]?.toString() ?? '') : '';
            return cacheMap[key] ?? '';
          },
          'cache.set': (List<dynamic> args) async {
            final key = args.isNotEmpty ? (args[0]?.toString() ?? '') : '';
            final val = args.length > 1 ? (args[1]?.toString() ?? '') : '';
            cacheMap[key] = val;
            if (key == 'LoginInfo' && onSaveSourceVariable != null) {
              await onSaveSourceVariable!(source.url, val);
            }
            await _persistSourceCache(source.url, cacheMap);
            return true;
          },
          'showToast': (List<dynamic> args) {
            final msg = args.isNotEmpty ? (args[0]?.toString() ?? '') : '';
            if (msg.trim().isNotEmpty) {
              sessionState.toasts.add(msg);
            }
            _showSnackBar(msg, duration: const Duration(seconds: 3));
            return true;
          },
        };

    register(
      handlerName: 'startBrowser',
      callback: (List<dynamic> args) async {
        final rawUrl = args.isNotEmpty ? (args[0]?.toString() ?? '') : '';
        final title =
            args.length > 1 && (args[1]?.toString().isNotEmpty ?? false)
            ? args[1]!.toString()
            : '网页验证';
        final headers = QysgBridgeHelpers.unwrapHeadersJson(
          args.length > 2 ? args[2] : null,
        );
        sessionState.openedInteractiveBrowser = true;
        sessionState.interactiveDepth++;
        try {
          final res = await _webViewBridge.openInteractiveBrowser(
            url: rawUrl,
            title: title,
            headers: headers,
            customJsHandlers: buildInlineHandlers(),
          );
          sessionState.lastChallenge = null;
          return res.html;
        } finally {
          sessionState.interactiveDepth =
              (sessionState.interactiveDepth - 1).clamp(0, 999);
        }
      },
    );

    register(
      handlerName: 'startBrowserWithShouldOverrideUrlLoading',
      callback: (List<dynamic> args) async {
        final rawUrl = args.isNotEmpty ? (args[0]?.toString() ?? '') : '';
        final title =
            args.length > 1 && (args[1]?.toString().isNotEmpty ?? false)
            ? args[1]!.toString()
            : source.name;
        final headers = QysgBridgeHelpers.unwrapHeadersJson(
          args.length > 2 ? args[2] : null,
        );
        sessionState.openedInteractiveBrowser = true;
        sessionState.interactiveDepth++;
        try {
          final res = await _webViewBridge.openInteractiveBrowser(
            url: rawUrl,
            title: title,
            headers: headers,
            customJsHandlers: buildInlineHandlers(),
            shouldOverrideUrlLoading: (navUrl) async {
              final check = await controller.callAsyncJavaScript(
                functionBody:
                    'if (typeof shouldOverrideUrlLoading === "function") { return await shouldOverrideUrlLoading(navUrl); } return true;',
                arguments: <String, dynamic>{'navUrl': navUrl},
              );
              final val = check?.value;
              if (val is bool) {
                return val;
              }
              return val?.toString().toLowerCase() != 'false';
            },
          );
          sessionState.lastChallenge = null;
          return res.html;
        } finally {
          sessionState.interactiveDepth =
              (sessionState.interactiveDepth - 1).clamp(0, 999);
        }
      },
    );

    register(
      handlerName: 'startBrowserDp',
      callback: (List<dynamic> args) async {
        final rawUrl = args.isNotEmpty ? (args[0]?.toString() ?? '') : '';
        final title = args.length > 1 ? (args[1]?.toString() ?? '段评') : '段评';
        sessionState.interactiveDepth++;
        try {
          await _webViewBridge.openInteractiveBrowser(
            url: rawUrl,
            title: title,
            customJsHandlers: buildInlineHandlers(),
          );
        } finally {
          sessionState.interactiveDepth =
              (sessionState.interactiveDepth - 1).clamp(0, 999);
        }
        return '';
      },
    );

    register(
      handlerName: 'startBrowserDpwithHtml',
      callback: (List<dynamic> args) async {
        final rawUrl = args.isNotEmpty ? (args[0]?.toString() ?? '') : '';
        final html = args.length > 1 ? (args[1]?.toString() ?? '') : '';
        final title = args.length > 2 ? (args[2]?.toString() ?? '段评') : '段评';
        sessionState.interactiveDepth++;
        try {
          await _webViewBridge.openInteractiveBrowser(
            url: rawUrl,
            title: title,
            initialHtml: html,
            customJsHandlers: buildInlineHandlers(),
          );
        } finally {
          sessionState.interactiveDepth =
              (sessionState.interactiveDepth - 1).clamp(0, 999);
        }
        return '';
      },
    );

    register(
      handlerName: 'getVerificationCode',
      callback: (List<dynamic> args) async {
        final imgUrl = args.isNotEmpty ? (args[0]?.toString() ?? '') : '';
        final headers = QysgBridgeHelpers.unwrapHeadersJson(
          args.length > 1 ? args[1] : null,
        );
        sessionState.interactiveDepth++;
        try {
          return await _promptVerificationCode(imgUrl, headers);
        } finally {
          sessionState.interactiveDepth =
              (sessionState.interactiveDepth - 1).clamp(0, 999);
        }
      },
    );

    register(
      handlerName: 'addbook',
      callback: (List<dynamic> args) async {
        final bookUrl = args.isNotEmpty ? (args[0]?.toString() ?? '') : '';
        if (bookUrl.isNotEmpty && onAddBookUrl != null) {
          await onAddBookUrl!(bookUrl);
        }
        return '';
      },
    );

    register(handlerName: 'getdurChapterIndex', callback: (_) => 0);
    register(handlerName: 'voice', callback: (_) => '');
    register(
      handlerName: 'showvideoplay',
      callback: (List<dynamic> args) {
        final url = args.isNotEmpty ? (args[0]?.toString().trim() ?? '') : '';
        if (url.isNotEmpty) {
          sessionState.capturedVideoUrl = url;
        }
        return true;
      },
    );
    register(
      handlerName: 'back',
      callback: (_) => false,
    );
    register(
      handlerName: 'openurl',
      callback: (List<dynamic> args) async {
        final rawUrl = args.isNotEmpty ? (args[0]?.toString() ?? '') : '';
        final parsed = Uri.tryParse(rawUrl.trim());
        if (parsed != null &&
            (parsed.scheme == 'http' || parsed.scheme == 'https') &&
            parsed.host.isNotEmpty) {
          sessionState.openedInteractiveBrowser = true;
          sessionState.interactiveDepth++;
          try {
            await _webViewBridge.openInteractiveBrowser(
              url: parsed.toString(),
              title: source.name,
            );
          } finally {
            sessionState.interactiveDepth =
                (sessionState.interactiveDepth - 1).clamp(0, 999);
          }
          sessionState.lastChallenge = null;
        }
        return true;
      },
    );
  }

  static Duration _transportTimeout() =>
      SourceRequestDeadline.limitTransportTimeout(const Duration(seconds: 20))!;

  Future<dynamic> _runTransportCallback(
    _QysgSessionState state,
    FutureOr<dynamic> Function() callback,
  ) async {
    final transport = state.findTransport;
    try {
      SourceRequestDeadline.check();
      return await callback();
    } catch (error) {
      transport?.recordFailure(error);
      onLog?.call('[qysg:transport] ' + error.runtimeType.toString());
      return null;
    }
  }

  void _showSnackBar(String message, {required Duration duration}) {
    if (message.trim().isEmpty) {
      return;
    }
    final navContext = navigatorKey.currentContext;
    if (navContext == null) {
      return;
    }
    ScaffoldMessenger.maybeOf(navContext)?.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        duration: duration,
        content: Text(message),
      ),
    );
  }

  Future<String> _promptVerificationCode(
    String imageUrl,
    Map<String, String> headers,
  ) async {
    final navContext = navigatorKey.currentContext;
    if (navContext == null) {
      return '';
    }
    final code = await showFloatingSheet<String>(
      context: navContext,
      title: '输入验证码',
      builder: (_) => _CaptchaInputBody(imageUrl: imageUrl, headers: headers),
    );
    return code ?? '';
  }

  Future<_QysgCallResult> _callQysgFunction(
    BookSource source,
    String functionBody, {
    Map<String, dynamic> arguments = const <String, dynamic>{},
    Map<String, String> cacheUpdates = const <String, String>{},
    QysgFindTransportState? findTransport,
  }) async {
    final session = await _acquireSession(source);
    return session.runExclusive(
      () => session.state.invocation.run(() async {
        SourceRequestDeadline.check();
        final controller = session.headless.webViewController;
        if (session.disposed || controller == null) {
          throw StateError('WebView 控制器尚未就绪');
        }
        if (cacheUpdates.isNotEmpty) {
          session.cacheMap.addAll(cacheUpdates);
          await _persistSourceCache(source.url, session.cacheMap);
        }
        session.state.lastChallenge = null;
        session.state.openedInteractiveBrowser = false;
        session.state.refreshExplore = false;
        session.state.capturedVideoUrl = null;
        session.state.toasts.clear();
        session.state.findTransport = findTransport;
        try {
          final remaining = SourceRequestDeadline.limitTransportTimeout(null);
          final task = controller.callAsyncJavaScript(
            functionBody: functionBody,
            arguments: arguments,
          );
          final res = await (remaining == null
              ? awaitWithPausableTimeout(
                  task,
                  const Duration(seconds: 30),
                  isPaused: () => session.state.interactiveDepth > 0,
                )
              : task.timeout(
                  remaining,
                  onTimeout: () =>
                      throw TimeoutException('书源脚本执行超时', remaining),
                ));
          SourceRequestDeadline.check();
          if (res?.error != null) {
            throw StateError('轻悦时光脚本执行出错: ${res!.error}');
          }
          return _QysgCallResult(
            value: res?.value,
            challenge: session.state.lastChallenge,
            openedInteractiveBrowser: session.state.openedInteractiveBrowser,
            refreshExplore: session.state.refreshExplore,
            capturedVideoUrl: session.state.capturedVideoUrl,
            toasts: List<String>.unmodifiable(session.state.toasts),
          );
        } on TimeoutException {
          _retireSession(session);
          rethrow;
        } on SourceRequestDiscardedException {
          _retireSession(session);
          rethrow;
        } finally {
          session.state.findTransport = null;
        }
      }),
    );
  }

  @override
  Future<dynamic> evalJs(BookSource source, String js) async {
    final actionRes = await runAction(source, js);
    return actionRes.value;
  }

  @override
  Future<QysgActionResult> runAction(
    BookSource source,
    String js, {
    Map<String, String> cacheUpdates = const <String, String>{},
    Map<String, String>? loginInfo,
  }) async {
    final trimmed = js.trim();
    if (trimmed.isEmpty) {
      return const QysgActionResult();
    }
    final mergedCache = <String, String>{...cacheUpdates};
    if (loginInfo != null && loginInfo.isNotEmpty) {
      mergedCache['LoginInfo'] = jsonEncode(loginInfo);
    }
    final call = await _callQysgFunction(
      source,
      r'''
      const __src = code;
      let __fn;
      try {
        __fn = new Function('return (async function(){ return (\n' + __src + '\n); })')();
      } catch (_) {
        __fn = new Function('return (async function(){ \n' + __src + '\n; })')();
      }
      return await __fn();
      ''',
      arguments: <String, dynamic>{'code': trimmed},
      cacheUpdates: mergedCache,
    );
    if (call.challenge != null &&
        !call.openedInteractiveBrowser &&
        (call.value == null || call.value.toString().trim().isEmpty)) {
      throw call.challenge!;
    }
    return QysgActionResult(
      value: call.value,
      refreshExplore: call.refreshExplore,
      toasts: call.toasts,
    );
  }

  @override
  Future<List<ExploreKind>> getFinds(BookSource source) async {
    final call = await _callQysgFunction(source, '''
      if (typeof getfinds === "function") { return await getfinds(); }
      if (typeof getFinds === "function") { return await getFinds(); }
      return "[]";
      ''');
    final kinds = QysgResultMapper.parseExploreKinds(call.value);
    if (kinds.isEmpty &&
        call.challenge != null &&
        !call.openedInteractiveBrowser) {
      throw call.challenge!;
    }
    return kinds;
  }

  @override
  Future<List<SearchResultItem>> find(
    BookSource source,
    String url, {
    int page = 1,
  }) async {
    final transport = QysgFindTransportState();
    final call = await _callQysgFunction(
      source,
      'if (typeof find === "function") { return await find(url, page); } return "[]";',
      arguments: <String, dynamic>{'url': url, 'page': page},
      findTransport: transport,
    );
    final items = QysgResultMapper.parseBookList(call.value, source);
    if (items.isEmpty &&
        call.challenge != null &&
        !call.openedInteractiveBrowser) {
      throw call.challenge!;
    }
    if (items.isEmpty) transport.checkEmptyResult();
    return items;
  }

  @override
  Future<List<SearchResultItem>> search(
    BookSource source,
    String keyword, {
    int page = 1,
  }) async {
    final call = await _callQysgFunction(
      source,
      'if (typeof search === "function") { return await search(key, page); } return "[]";',
      arguments: <String, dynamic>{'key': keyword, 'page': page},
    );
    final items = QysgResultMapper.parseBookList(call.value, source);
    if (items.isEmpty &&
        call.challenge != null &&
        !call.openedInteractiveBrowser) {
      throw call.challenge!;
    }
    return items;
  }

  @override
  Future<Book> getBookInfo(BookSource source, String bookUrl) async {
    final call = await _callQysgFunction(
      source,
      'if (typeof info === "function") { return await info(bookurl); } return "{}";',
      arguments: <String, dynamic>{'bookurl': bookUrl},
    );
    final book = QysgResultMapper.parseBookInfo(call.value, source, bookUrl);
    if ((book.title.trim().isEmpty || book.title == '未命名书籍') &&
        book.tocUrl.trim().isEmpty &&
        call.challenge != null &&
        !call.openedInteractiveBrowser) {
      throw call.challenge!;
    }
    return book;
  }

  @override
  Future<List<BookChapter>> getChapterList(BookSource source, Book book) async {
    final tocUrl = book.tocUrl.isNotEmpty
        ? book.tocUrl
        : (book.bookUrl.isNotEmpty ? book.bookUrl : book.id);
    final call = await _callQysgFunction(
      source,
      'if (typeof chapter === "function") { return await chapter(tocUrl, bookUrl); } return "[]";',
      arguments: <String, dynamic>{'tocUrl': tocUrl, 'bookUrl': book.bookUrl},
    );
    final rawToc = call.value;
    final chapters =
        rawToc is String && rawToc.length > 32 * 1024 ||
            rawToc is List && rawToc.length > 256
        ? await _parseLargeToc(rawToc, book.id, tocUrl)
        : QysgResultMapper.parseChapters(rawToc, book.id, baseUrl: tocUrl);
    SourceRequestDeadline.check();
    if (chapters.isEmpty &&
        call.challenge != null &&
        !call.openedInteractiveBrowser) {
      throw call.challenge!;
    }
    return chapters;
  }

  @override
  Future<String> getContent(
    BookSource source,
    Book book,
    BookChapter chapter,
  ) async {
    final call = await _callQysgFunction(
      source,
      'if (typeof content === "function") { return await content(url, bookUrl); } return "";',
      arguments: <String, dynamic>{'url': chapter.url, 'bookUrl': book.bookUrl},
    );
    var text = QysgResultMapper.parseContent(
      call.value,
      source,
      baseUrl: chapter.url,
    );
    if (text.trim().isEmpty &&
        (call.capturedVideoUrl?.trim().isNotEmpty ?? false)) {
      text = call.capturedVideoUrl!.trim();
    }
    if (text.trim().isEmpty &&
        call.challenge != null &&
        !call.openedInteractiveBrowser) {
      throw call.challenge!;
    }
    return text;
  }

  @override
  Future<String?> getLoginUrl(BookSource source) async {
    final call = await _callQysgFunction(source, '''
      if (typeof getloginurl === "function") { return await getloginurl(); }
      if (typeof getLoginUrl === "function") { return await getLoginUrl(); }
      return "";
      ''');
    final str = call.value?.toString().trim() ?? '';
    if (str.isEmpty &&
        call.challenge != null &&
        !call.openedInteractiveBrowser) {
      throw call.challenge!;
    }
    return str.isEmpty ? null : str;
  }

  @override
  Future<void> dispose() async {
    final pendingSources = _cachePersistTimers.keys.toList(growable: false);
    for (final sourceUrl in pendingSources) {
      await _flushSourceCache(sourceUrl);
    }
    final current = _sessions.values.toList(growable: false);
    _sessions.clear();
    for (final session in current) {
      session.disposed = true;
      try {
        await session.headless.dispose();
      } catch (_) {}
    }
    _remoteHtmlCache.clear();
    _sourceCaches.clear();
    _svgStore.clear();
  }
}

Future<List<BookChapter>> _parseLargeToc(
  Object? raw,
  String bookId,
  String tocUrl,
) => Isolate.run(
  () => QysgResultMapper.parseChapters(raw, bookId, baseUrl: tocUrl),
  debugName: 'qysg-toc-parse',
);

class _CaptchaInputBody extends StatefulWidget {
  const _CaptchaInputBody({required this.imageUrl, required this.headers});

  final String imageUrl;
  final Map<String, String> headers;

  @override
  State<_CaptchaInputBody> createState() => _CaptchaInputBodyState();
}

class _CaptchaInputBodyState extends State<_CaptchaInputBody> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final cleanUrl = widget.imageUrl.trim();

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (cleanUrl.startsWith('http://') ||
            cleanUrl.startsWith('https://')) ...<Widget>[
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.network(
              cleanUrl,
              height: 64,
              fit: BoxFit.contain,
              headers: widget.headers.isEmpty ? null : widget.headers,
            ),
          ),
          const SizedBox(height: 12),
        ],
        FloatingCard(
          elevated: false,
          backgroundColor: tokens.cardSurfaceSubtle,
          borderRadius: 12,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: TextField(
            controller: _controller,
            autofocus: true,
            decoration: InputDecoration(
              hintText: '请输入图中验证码',
              hintStyle: TextStyle(color: tokens.inkMuted, fontSize: 13),
              border: InputBorder.none,
              isDense: true,
            ),
            style: TextStyle(color: tokens.inkPrimary, fontSize: 14),
          ),
        ),
        const SizedBox(height: 14),
        Align(
          alignment: Alignment.centerRight,
          child: MinimalPill(
            label: '提交',
            selected: true,
            onTap: () => Navigator.of(context).pop(_controller.text.trim()),
          ),
        ),
      ],
    );
  }
}
