import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:core_domain/core_domain.dart';
import 'package:core_network/core_network.dart';
import 'package:design_system/design_system.dart';
import 'package:feature_reader/feature_reader.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rule_engine/rule_engine.dart';

class _QysgRuntimeSession {
  _QysgRuntimeSession({
    required this.cacheKey,
    required this.headless,
    required this.readyCompleter,
  });

  final String cacheKey;
  final HeadlessInAppWebView headless;
  final Completer<void> readyCompleter;
  bool disposed = false;
  int lastUsedMs = DateTime.now().millisecondsSinceEpoch;
}

class QysgWebViewExecutor implements QysgSourceExecutorPort {
  QysgWebViewExecutor({
    required HttpClientPort httpClient,
    required CookieStorePort cookieStore,
    required WebViewBridgePort webViewBridge,
    required this.navigatorKey,
    this.onLog,
    this.onAddBookUrl,
    this.onSaveSourceVariable,
    this.appVersion = '1.0.0',
    this.buildNumber = 1,
    this.maxCachedSessions = 3,
  })  : _httpClient = httpClient,
        _cookieStore = cookieStore,
        _webViewBridge = webViewBridge;

  final HttpClientPort _httpClient;
  final CookieStorePort _cookieStore;
  final WebViewBridgePort _webViewBridge;
  final GlobalKey<NavigatorState> navigatorKey;
  final void Function(String message)? onLog;
  final Future<void> Function(String bookUrl)? onAddBookUrl;
  final Future<void> Function(String sourceUrl, String variable)?
      onSaveSourceVariable;
  final String appVersion;
  final int buildNumber;
  final int maxCachedSessions;

  final Map<String, _QysgRuntimeSession> _sessions =
      <String, _QysgRuntimeSession>{};
  final Map<String, Map<String, String>> _sourceCaches =
      <String, Map<String, String>>{};
  final List<String> _lastDebugLogs = <String>[];

  String _sessionKey(BookSource source) =>
      '${source.url}|${(source.qysgHtml ?? '').hashCode}';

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
    final html = source.qysgHtml ?? '';
    if (html.trim().isEmpty) {
      throw StateError('轻悦时光书源「${source.name}」缺少 HTML 脚本内容');
    }

    final key = _sessionKey(source);
    final existing = _sessions[key];
    if (existing != null && !existing.disposed) {
      existing.lastUsedMs = DateTime.now().millisecondsSinceEpoch;
      await existing.readyCompleter.future.timeout(
        const Duration(seconds: 20),
        onTimeout: () {},
      );
      return existing;
    }

    if (_sessions.length >= maxCachedSessions) {
      _QysgRuntimeSession? oldest;
      for (final item in _sessions.values) {
        if (oldest == null || item.lastUsedMs < oldest.lastUsedMs) {
          oldest = item;
        }
      }
      if (oldest != null) {
        _sessions.remove(oldest.cacheKey);
        oldest.disposed = true;
        unawaited(oldest.headless.dispose());
      }
    }

    final readyCompleter = Completer<void>();
    final cacheMap = _sourceCaches.putIfAbsent(
      source.url,
      () => <String, String>{},
    );
    if (source.variable.isNotEmpty && !cacheMap.containsKey('LoginInfo')) {
      cacheMap['LoginInfo'] = source.variable;
    }

    final defaultUa = await _webViewBridge.getDefaultUserAgent();
    final safeBaseUrl = QysgBridgeHelpers.normalizeQysgUrl(source.url);
    var initHookCalled = false;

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
            await controller.callAsyncJavaScript(
              functionBody:
                  'if (typeof init === "function") { await init(); }',
            );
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
    );

    final session = _QysgRuntimeSession(
      cacheKey: key,
      headless: headless,
      readyCompleter: readyCompleter,
    );
    _sessions[key] = session;

    await headless.run();
    await readyCompleter.future.timeout(
      const Duration(seconds: 20),
      onTimeout: () {},
    );
    return session;
  }

  void _registerQysgHandlers({
    required InAppWebViewController controller,
    required BookSource source,
    required Map<String, String> cacheMap,
    required String defaultUa,
  }) {
    controller.addJavaScriptHandler(
      handlerName: 'CookieJar',
      callback: (List<dynamic> args) => true,
    );

    controller.addJavaScriptHandler(
      handlerName: 'buildNumber',
      callback: (_) => buildNumber,
    );
    controller.addJavaScriptHandler(
      handlerName: 'version',
      callback: (_) => appVersion,
    );
    controller.addJavaScriptHandler(
      handlerName: 'id',
      callback: (_) => 'legado-flutter-${source.url.hashCode.abs()}',
    );
    controller.addJavaScriptHandler(
      handlerName: 'device',
      callback: (_) => _devicePlatformName(),
    );
    controller.addJavaScriptHandler(
      handlerName: 'getLoginUser',
      callback: (_) => '',
    );
    controller.addJavaScriptHandler(
      handlerName: 'getWebViewUA',
      callback: (_) => defaultUa,
    );
    controller.addJavaScriptHandler(
      handlerName: 'log',
      callback: (List<dynamic> args) {
        final msg = args.isNotEmpty ? (args[0]?.toString() ?? '') : '';
        onLog?.call('[qysg] $msg');
        return true;
      },
    );
    controller.addJavaScriptHandler(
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
    controller.addJavaScriptHandler(
      handlerName: 'showToast',
      callback: (List<dynamic> args) {
        final msg = args.isNotEmpty ? (args[0]?.toString() ?? '') : '';
        _showSnackBar(msg, duration: const Duration(seconds: 3));
        return true;
      },
    );
    controller.addJavaScriptHandler(
      handlerName: 'showLongToast',
      callback: (List<dynamic> args) {
        final msg = args.isNotEmpty ? (args[0]?.toString() ?? '') : '';
        _showSnackBar(msg, duration: const Duration(seconds: 8));
        return true;
      },
    );
    controller.addJavaScriptHandler(
      handlerName: 'htmlToText',
      callback: (List<dynamic> args) {
        final raw = args.isNotEmpty ? (args[0]?.toString() ?? '') : '';
        return QysgBridgeHelpers.htmlToText(raw);
      },
    );
    controller.addJavaScriptHandler(
      handlerName: 'toTraditional',
      callback: (List<dynamic> args) {
        final raw = args.isNotEmpty ? (args[0]?.toString() ?? '') : '';
        return ChineseConverter.toTraditional(raw);
      },
    );
    controller.addJavaScriptHandler(
      handlerName: 'toSimplified',
      callback: (List<dynamic> args) {
        final raw = args.isNotEmpty ? (args[0]?.toString() ?? '') : '';
        return ChineseConverter.toSimplified(raw);
      },
    );
    controller.addJavaScriptHandler(
      handlerName: 'utf8ToGbkUrlEncoded',
      callback: (List<dynamic> args) {
        final raw = args.isNotEmpty ? (args[0]?.toString() ?? '') : '';
        return QysgBridgeHelpers.utf8ToGbkUrlEncoded(raw);
      },
    );
    controller.addJavaScriptHandler(
      handlerName: 'base64encode',
      callback: (List<dynamic> args) {
        final raw = args.isNotEmpty ? (args[0]?.toString() ?? '') : '';
        return base64Encode(utf8.encode(raw));
      },
    );
    controller.addJavaScriptHandler(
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

    controller.addJavaScriptHandler(
      handlerName: 'cache.get',
      callback: (List<dynamic> args) {
        final key = args.isNotEmpty ? (args[0]?.toString() ?? '') : '';
        return cacheMap[key];
      },
    );
    controller.addJavaScriptHandler(
      handlerName: 'cache.set',
      callback: (List<dynamic> args) async {
        final key = args.isNotEmpty ? (args[0]?.toString() ?? '') : '';
        final val = args.length > 1 ? (args[1]?.toString() ?? '') : '';
        cacheMap[key] = val;
        if (key == 'LoginInfo' && onSaveSourceVariable != null) {
          await onSaveSourceVariable!(source.url, val);
        }
        return true;
      },
    );
    controller.addJavaScriptHandler(
      handlerName: 'cache.remove',
      callback: (List<dynamic> args) {
        final key = args.isNotEmpty ? (args[0]?.toString() ?? '') : '';
        cacheMap.remove(key);
        return true;
      },
    );

    controller.addJavaScriptHandler(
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
    controller.addJavaScriptHandler(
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
    controller.addJavaScriptHandler(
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
              parsed[part.substring(0, eq).trim()] =
                  part.substring(eq + 1).trim();
            }
          }
          if (parsed.isNotEmpty) {
            await _cookieStore.saveCookies(uri, parsed);
          }
        }
        return true;
      },
    );
    controller.addJavaScriptHandler(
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
    controller.addJavaScriptHandler(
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

    controller.addJavaScriptHandler(
      handlerName: 'http',
      callback: (List<dynamic> args) async {
        final method = (args.isNotEmpty ? args[0]?.toString() : 'get') ?? 'get';
        final rawUrl = (args.length > 1 ? args[1]?.toString() : '') ?? '';
        final body = args.length > 2 ? (args[2]?.toString() ?? '') : '';
        final headers =
            QysgBridgeHelpers.unwrapHeadersJson(args.length > 3 ? args[3] : null);
        final follow = (args.length <= 4 || args[4] == null)
            ? true
            : (args[4] == true ||
                args[4]?.toString().toLowerCase() == 'true');
        final contentType = args.length > 5 ? (args[5]?.toString() ?? '') : '';
        final mergedHeaders = <String, String>{
          ...headers,
          if (contentType.trim().isNotEmpty &&
              !headers.keys.any((k) => k.toLowerCase() == 'content-type'))
            'Content-Type': contentType.trim(),
        };
        try {
          final response = await _httpClient.send(
            NetworkRequest(
              url: QysgBridgeHelpers.normalizeQysgUrl(rawUrl),
              method: method.toUpperCase(),
              headers: mergedHeaders,
              body: body.isEmpty ? null : body,
              followRedirects: follow,
              timeout: const Duration(seconds: 20),
            ),
          );
          final encodedBytes = response.rawBytes.isNotEmpty
              ? base64Encode(response.rawBytes)
              : base64Encode(utf8.encode(response.body));
          final rawHeaderLists = response.rawHeaders.isNotEmpty
              ? response.rawHeaders
              : <String, List<String>>{
                  for (final entry in response.headers.entries)
                    entry.key: <String>[entry.value],
                };
          return <String, Object?>{
            'method': method.toLowerCase(),
            'body': encodedBytes,
            'headers': rawHeaderLists,
            'statusCode': response.statusCode,
            'statusMessage': response.statusCode >= 200 && response.statusCode < 400
                ? 'OK'
                : 'HTTP ${response.statusCode}',
            'data': response.body,
          };
        } catch (error) {
          onLog?.call('[qysg:http] $error');
          return null;
        }
      },
    );

    controller.addJavaScriptHandler(
      handlerName: 'webview',
      callback: (List<dynamic> args) async {
        final rawUrl = args.isNotEmpty ? (args[0]?.toString() ?? '') : '';
        final js = args.length > 1 ? args[1]?.toString() : null;
        final html = args.length > 2 ? args[2]?.toString() : null;
        final body = args.length > 3 ? args[3]?.toString() : null;
        final headers =
            QysgBridgeHelpers.unwrapHeadersJson(args.length > 4 ? args[4] : null);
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
        );
        return fetched.matchedResource ?? fetched.html;
      },
    );

    controller.addJavaScriptHandler(
      handlerName: 'webviewajax',
      callback: (List<dynamic> args) async {
        final rawUrl = args.isNotEmpty ? (args[0]?.toString() ?? '') : '';
        final html = args.length > 1 ? args[1]?.toString() : null;
        final body = args.length > 2 ? args[2]?.toString() : null;
        final headers =
            QysgBridgeHelpers.unwrapHeadersJson(args.length > 3 ? args[3] : null);
        final ajaxRegex = args.length > 4 ? args[4]?.toString() : null;
        final fetched = await _webViewBridge.fetchWithHeadlessWebView(
          url: rawUrl,
          html: html,
          body: body,
          headers: headers,
          ajaxRegex: ajaxRegex,
        );
        return fetched.matchedResource ?? fetched.html;
      },
    );

    controller.addJavaScriptHandler(
      handlerName: 'startBrowser',
      callback: (List<dynamic> args) async {
        final rawUrl = args.isNotEmpty ? (args[0]?.toString() ?? '') : '';
        final title = args.length > 1 && (args[1]?.toString().isNotEmpty ?? false)
            ? args[1]!.toString()
            : '网页验证';
        final headers =
            QysgBridgeHelpers.unwrapHeadersJson(args.length > 2 ? args[2] : null);
        final res = await _webViewBridge.openInteractiveBrowser(
          url: rawUrl,
          title: title,
          headers: headers,
        );
        return res.html;
      },
    );

    controller.addJavaScriptHandler(
      handlerName: 'startBrowserWithShouldOverrideUrlLoading',
      callback: (List<dynamic> args) async {
        final rawUrl = args.isNotEmpty ? (args[0]?.toString() ?? '') : '';
        final title = args.length > 1 && (args[1]?.toString().isNotEmpty ?? false)
            ? args[1]!.toString()
            : source.name;
        final headers =
            QysgBridgeHelpers.unwrapHeadersJson(args.length > 2 ? args[2] : null);
        final res = await _webViewBridge.openInteractiveBrowser(
          url: rawUrl,
          title: title,
          headers: headers,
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
        return res.html;
      },
    );

    controller.addJavaScriptHandler(
      handlerName: 'startBrowserDp',
      callback: (List<dynamic> args) async {
        final rawUrl = args.isNotEmpty ? (args[0]?.toString() ?? '') : '';
        final title = args.length > 1 ? (args[1]?.toString() ?? '段评') : '段评';
        await _webViewBridge.openInteractiveBrowser(url: rawUrl, title: title);
        return '';
      },
    );

    controller.addJavaScriptHandler(
      handlerName: 'getVerificationCode',
      callback: (List<dynamic> args) async {
        final imgUrl = args.isNotEmpty ? (args[0]?.toString() ?? '') : '';
        final headers =
            QysgBridgeHelpers.unwrapHeadersJson(args.length > 1 ? args[1] : null);
        return _promptVerificationCode(imgUrl, headers);
      },
    );

    controller.addJavaScriptHandler(
      handlerName: 'addbook',
      callback: (List<dynamic> args) async {
        final bookUrl = args.isNotEmpty ? (args[0]?.toString() ?? '') : '';
        if (bookUrl.isNotEmpty && onAddBookUrl != null) {
          await onAddBookUrl!(bookUrl);
        }
        return '';
      },
    );

    controller.addJavaScriptHandler(
      handlerName: 'getdurChapterIndex',
      callback: (_) => 0,
    );
    controller.addJavaScriptHandler(
      handlerName: 'voice',
      callback: (_) => '',
    );
    controller.addJavaScriptHandler(
      handlerName: 'back',
      callback: (_) {
        navigatorKey.currentState?.maybePop();
        return true;
      },
    );
    controller.addJavaScriptHandler(
      handlerName: 'openurl',
      callback: (List<dynamic> args) async {
        final url = args.isNotEmpty ? (args[0]?.toString() ?? '') : '';
        if (url.startsWith('http://') || url.startsWith('https://')) {
          await _webViewBridge.openInteractiveBrowser(url: url, title: source.name);
        }
        return true;
      },
    );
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
      builder: (_) => _CaptchaInputBody(
        imageUrl: imageUrl,
        headers: headers,
      ),
    );
    return code ?? '';
  }

  Future<dynamic> _callQysgFunction(
    BookSource source,
    String functionBody, {
    Map<String, dynamic> arguments = const <String, dynamic>{},
  }) async {
    final session = await _acquireSession(source);
    final controller = session.headless.webViewController;
    if (controller == null) {
      throw StateError('WebView 控制器尚未就绪');
    }
    final res = await controller.callAsyncJavaScript(
      functionBody: functionBody,
      arguments: arguments,
    );
    if (res?.error != null) {
      throw StateError('轻悦时光脚本执行出错: ${res!.error}');
    }
    return res?.value;
  }

  @override
  Future<List<ExploreKind>> getFinds(BookSource source) async {
    final raw = await _callQysgFunction(
      source,
      'if (typeof getfinds === "function") { return await getfinds(); } return "[]";',
    );
    return QysgResultMapper.parseExploreKinds(raw);
  }

  @override
  Future<List<SearchResultItem>> find(
    BookSource source,
    String url, {
    int page = 1,
  }) async {
    final raw = await _callQysgFunction(
      source,
      'if (typeof find === "function") { return await find(url, page); } return "[]";',
      arguments: <String, dynamic>{'url': url, 'page': page},
    );
    return QysgResultMapper.parseBookList(raw, source);
  }

  @override
  Future<List<SearchResultItem>> search(
    BookSource source,
    String keyword, {
    int page = 1,
  }) async {
    final raw = await _callQysgFunction(
      source,
      'if (typeof search === "function") { return await search(key, page); } return "[]";',
      arguments: <String, dynamic>{'key': keyword, 'page': page},
    );
    return QysgResultMapper.parseBookList(raw, source);
  }

  @override
  Future<Book> getBookInfo(BookSource source, String bookUrl) async {
    final raw = await _callQysgFunction(
      source,
      'if (typeof info === "function") { return await info(bookurl); } return "{}";',
      arguments: <String, dynamic>{'bookurl': bookUrl},
    );
    return QysgResultMapper.parseBookInfo(raw, source, bookUrl);
  }

  @override
  Future<List<BookChapter>> getChapterList(
    BookSource source,
    Book book,
  ) async {
    final tocUrl = book.tocUrl.isNotEmpty
        ? book.tocUrl
        : (book.bookUrl.isNotEmpty ? book.bookUrl : book.id);
    final raw = await _callQysgFunction(
      source,
      'if (typeof chapter === "function") { return await chapter(tocUrl); } return "[]";',
      arguments: <String, dynamic>{'tocUrl': tocUrl},
    );
    return QysgResultMapper.parseChapters(raw, book.id, baseUrl: tocUrl);
  }

  @override
  Future<String> getContent(
    BookSource source,
    Book book,
    BookChapter chapter,
  ) async {
    final raw = await _callQysgFunction(
      source,
      'if (typeof content === "function") { return await content(url); } return "";',
      arguments: <String, dynamic>{'url': chapter.url},
    );
    return QysgResultMapper.parseContent(raw, source, baseUrl: chapter.url);
  }

  @override
  Future<String?> getLoginUrl(BookSource source) async {
    final raw = await _callQysgFunction(
      source,
      'if (typeof getloginurl === "function") { return await getloginurl(); } return "";',
    );
    final str = raw?.toString().trim() ?? '';
    return str.isEmpty ? null : str;
  }

  @override
  Future<void> dispose() async {
    final current = _sessions.values.toList(growable: false);
    _sessions.clear();
    for (final session in current) {
      session.disposed = true;
      try {
        await session.headless.dispose();
      } catch (_) {}
    }
  }
}

class _CaptchaInputBody extends StatefulWidget {
  const _CaptchaInputBody({
    required this.imageUrl,
    required this.headers,
  });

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
