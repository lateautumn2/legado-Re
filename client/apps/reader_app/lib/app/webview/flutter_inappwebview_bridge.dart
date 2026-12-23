import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:core_network/core_network.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reader_app/app/webview/interactive_webview_screen.dart';
import 'package:reader_app/app/webview/webview_cookie_sync.dart';
import 'package:rule_engine/rule_engine.dart' show QysgBridgeHelpers;

class FlutterInAppWebViewBridge implements WebViewBridgePort {
  FlutterInAppWebViewBridge({
    required this.navigatorKey,
    this.cookieStore,
    this.userAgentStore,
  });

  final GlobalKey<NavigatorState> navigatorKey;
  final CookieStorePort? cookieStore;
  final HostUserAgentStore? userAgentStore;

  String? _cachedUserAgent;
  Future<void> _interactiveLock = Future<void>.value();
  Future<void> _headlessLock = Future<void>.value();
  final VerifiedPageHandoff _verifiedHandoff = VerifiedPageHandoff();
  final Map<String, ({DateTime until, WebViewFetchResult result})>
      _challengeCooldowns =
      <String, ({DateTime until, WebViewFetchResult result})>{};

  static const Duration _challengeCooldownDuration = Duration(seconds: 30);

  void _clearCooldownForUrls(Iterable<String> urls) {
    for (final raw in urls) {
      final parsed = Uri.tryParse(DioHttpClient.normalizeUrlScheme(raw));
      if (parsed == null || parsed.host.isEmpty) continue;
      final host = WebViewCookieSync.normalizeDomain(parsed.host);
      _challengeCooldowns.remove(host);
      final reg = HostUserAgentStore.registrableDomain(host);
      if (reg != null) {
        _challengeCooldowns.remove(reg);
      }
    }
  }

  void _recordCooldown(Iterable<String> urls, WebViewFetchResult result) {
    final until = DateTime.now().add(_challengeCooldownDuration);
    for (final raw in urls) {
      final parsed = Uri.tryParse(DioHttpClient.normalizeUrlScheme(raw));
      if (parsed == null || parsed.host.isEmpty) continue;
      final host = WebViewCookieSync.normalizeDomain(parsed.host);
      _challengeCooldowns[host] = (until: until, result: result);
    }
  }

  WebViewFetchResult? _checkCooldown(String url) {
    final parsed = Uri.tryParse(DioHttpClient.normalizeUrlScheme(url));
    if (parsed == null || parsed.host.isEmpty) return null;
    final host = WebViewCookieSync.normalizeDomain(parsed.host);
    final entry = _challengeCooldowns[host];
    if (entry == null) return null;
    if (DateTime.now().isAfter(entry.until)) {
      _challengeCooldowns.remove(host);
      return null;
    }
    return entry.result;
  }

  @override
  Future<String> getDefaultUserAgent() async {
    final existing = _cachedUserAgent;
    if (existing != null && existing.isNotEmpty) {
      return existing;
    }
    try {
      final raw = await InAppWebViewController.getDefaultUserAgent();
      final clean = raw.replaceAll('; wv', '').trim();
      if (clean.isNotEmpty) {
        _cachedUserAgent = clean;
        return clean;
      }
    } catch (_) {
      // Fallback safely in headless unit tests or unsupported targets.
    }
    _cachedUserAgent =
        WebViewCookieSync.isApplePlatform ? '' : DioHttpClient.defaultUserAgent;
    return _cachedUserAgent!;
  }

  Future<void> _seedCookiesForUrl(String url) =>
      WebViewCookieSync.seedCookiesForUrl(
        cookieStore: cookieStore,
        manager: CookieManager.instance(),
        url: url,
      );

  Future<Map<String, String>> _extractAndSaveCookies(
    List<String> urls,
    String ua,
  ) async {
    final snapshot = await WebViewCookieSync.collectCookiesFromManager(
      manager: CookieManager.instance(),
      urls: urls,
    );
    final expanded = WebViewCookieSync.expandUrlsForCookies(urls);
    for (final normalized in expanded) {
      final parsed = Uri.tryParse(normalized);
      if (parsed != null && parsed.hasScheme && parsed.host.isNotEmpty) {
        final safeUa = WebViewCookieSync.resolveWebViewUserAgent(ua);
        if (safeUa != null) {
          userAgentStore?.setForUri(parsed, safeUa);
        }
      }
    }
    for (final entry in snapshot.byHost.entries) {
      if (entry.value.isNotEmpty) {
        await cookieStore?.saveCookies(
          Uri(
            scheme: snapshot.schemeByHost[entry.key] ?? 'https',
            host: entry.key,
          ),
          entry.value,
        );
      }
    }
    return snapshot.merged;
  }

  /// Compiles a Legado/Java-flavoured regex safely without crashing on inline
  /// flags (e.g. `(?i)`, `(?s)`, `(?m)`) or malformed patterns.
  static RegExp? compileSafeRuleRegExp(String? raw) {
    final trimmed = raw?.trim() ?? '';
    if (trimmed.isEmpty) {
      return null;
    }
    var pattern = trimmed;
    var caseSensitive = true;
    var multiLine = false;
    var dotAll = false;
    final inlineFlagMatch =
        RegExp(r'^\(\?([imsudU]+)\)').firstMatch(pattern);
    if (inlineFlagMatch != null) {
      final flags = inlineFlagMatch.group(1) ?? '';
      if (flags.contains('i')) caseSensitive = false;
      if (flags.contains('m')) multiLine = true;
      if (flags.contains('s')) dotAll = true;
      pattern = pattern.substring(inlineFlagMatch.end);
    }
    if (pattern.isEmpty) {
      return null;
    }
    try {
      return RegExp(
        pattern,
        caseSensitive: caseSensitive,
        multiLine: multiLine,
        dotAll: dotAll,
      );
    } on FormatException {
      return null;
    }
  }

  /// Builds the initial `URLRequest` for a headless WebView fetch, preserving
  /// sanitized headers for both GET and POST requests.
  static URLRequest? buildHeadlessInitialRequest({
    required String normalizedUrl,
    required String? html,
    required String? body,
    required Map<String, String> sanitizedHeaders,
  }) {
    if (html != null && html.trim().isNotEmpty) {
      return null;
    }
    final isPost = body != null && body.trim().isNotEmpty;
    if (isPost) {
      return URLRequest(
        url: WebUri(normalizedUrl),
        method: 'POST',
        body: Uint8List.fromList(utf8.encode(body)),
        headers: sanitizedHeaders.isEmpty ? null : sanitizedHeaders,
        cachePolicy: URLRequestCachePolicy.RELOAD_IGNORING_LOCAL_CACHE_DATA,
      );
    }
    return URLRequest(
      url: WebUri(normalizedUrl),
      headers: sanitizedHeaders.isEmpty ? null : sanitizedHeaders,
      cachePolicy: URLRequestCachePolicy.RELOAD_IGNORING_LOCAL_CACHE_DATA,
    );
  }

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
  }) {
    final completer = Completer<WebViewFetchResult>();
    _headlessLock = _headlessLock.then((_) async {
      try {
        final result = await _fetchWithHeadlessWebViewImpl(
          url: url,
          html: html,
          js: js,
          body: body,
          headers: headers,
          overrideUrlRegex: overrideUrlRegex,
          sourceRegex: sourceRegex,
          ajaxRegex: ajaxRegex,
          timeout: timeout,
        );
        completer.complete(result);
      } catch (error, stackTrace) {
        completer.completeError(error, stackTrace);
      }
    });
    return completer.future;
  }

  Future<WebViewFetchResult> _fetchWithHeadlessWebViewImpl({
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
    SourceTransportMetrics.recordWebView();
    final normalizedUrl = DioHttpClient.normalizeUrlScheme(url);
    final isPlainHtmlFetch = (html == null || html.trim().isEmpty) &&
        (body == null || body.trim().isEmpty) &&
        (js == null || js.trim().isEmpty) &&
        (overrideUrlRegex == null || overrideUrlRegex.trim().isEmpty) &&
        (sourceRegex == null || sourceRegex.trim().isEmpty) &&
        (ajaxRegex == null || ajaxRegex.trim().isEmpty);
    if (isPlainHtmlFetch) {
      final handedOff = _verifiedHandoff.consume(normalizedUrl);
      if (handedOff != null) {
        CloudflareDiagnostics.instance.record('headless_handoff', <String, Object?>{
          'origin': CloudflareDiagnostics.sanitizeOrigin(normalizedUrl),
          'final': CloudflareDiagnostics.sanitizeOrigin(handedOff.finalUrl),
          'htmlLen': handedOff.html.length,
          'title': QysgBridgeHelpers.classifyTitleForDiagnostics(handedOff.html),
          'hasCf': handedOff.cookies['cf_clearance']?.isNotEmpty ?? false,
        });
        return handedOff;
      }
      final cooling = _checkCooldown(normalizedUrl);
      if (cooling != null) {
        CloudflareDiagnostics.instance.record('headless_cooldown', <String, Object?>{
          'origin': CloudflareDiagnostics.sanitizeOrigin(normalizedUrl),
          'final': CloudflareDiagnostics.sanitizeOrigin(cooling.finalUrl),
        });
        return cooling;
      }
    }
    final parsedUri = Uri.tryParse(normalizedUrl);
    final defaultUa = await getDefaultUserAgent();
    String? headerUa;
    for (final entry in headers.entries) {
      if (entry.key.trim().toLowerCase() == 'user-agent') {
        headerUa = entry.value;
        break;
      }
    }
    final sanitizedHeaders =
        InteractiveWebViewScreen.sanitizeWebViewRequestHeaders(headers);
    final storedUa =
        parsedUri != null ? userAgentStore?.getForUri(parsedUri) : null;
    final requestUa = WebViewCookieSync.resolveWebViewUserAgent(
      (storedUa != null && storedUa.isNotEmpty)
          ? storedUa
          : ((headerUa != null && headerUa.trim().isNotEmpty)
              ? headerUa.trim()
              : defaultUa),
    );
    await _seedCookiesForUrl(normalizedUrl);

    final loadCompleter = Completer<void>();
    String? matchedResource;
    final overridePattern = compileSafeRuleRegExp(overrideUrlRegex);
    final sourcePattern = compileSafeRuleRegExp(sourceRegex);
    final ajaxPattern = compileSafeRuleRegExp(ajaxRegex);
    final hasOverrideRegex = overridePattern != null;
    final hasSourceRegex = sourcePattern != null;
    final hasAjaxRegex = ajaxPattern != null;

    final hasInlineHtml = html != null && html.trim().isNotEmpty;
    final isPost = !hasInlineHtml && body != null && body.trim().isNotEmpty;
    final initialRequest = buildHeadlessInitialRequest(
      normalizedUrl: normalizedUrl,
      html: html,
      body: body,
      sanitizedHeaders: sanitizedHeaders,
    );

    final headless = HeadlessInAppWebView(
      initialUrlRequest: initialRequest,
      initialData: hasInlineHtml
          ? InAppWebViewInitialData(
              data: html,
              baseUrl: normalizedUrl.isEmpty ? null : WebUri(normalizedUrl),
            )
          : null,
      initialSettings: InAppWebViewSettings(
        javaScriptEnabled: true,
        domStorageEnabled: true,
        databaseEnabled: true,
        thirdPartyCookiesEnabled: true,
        // Keep top-level document reload-ignoring-cache on URLRequest only, so
        // static Cloudflare challenge assets can cache normally in WebKit.
        sharedCookiesEnabled: !WebViewCookieSync.isApplePlatform,
        mixedContentMode: MixedContentMode.MIXED_CONTENT_COMPATIBILITY_MODE,
        useShouldOverrideUrlLoading: hasOverrideRegex,
        useOnLoadResource: hasSourceRegex,
        useShouldInterceptAjaxRequest: hasAjaxRegex,
        userAgent: requestUa,
      ),
      onLoadStop: (controller, loadedUrl) {
        final loadedStr = loadedUrl?.toString().trim().toLowerCase() ?? '';
        if (isPost && loadedStr == 'about:blank') {
          return;
        }
        if (!loadCompleter.isCompleted) {
          loadCompleter.complete();
        }
      },
      onReceivedError: (controller, request, error) {
        if ((request.isForMainFrame ?? false) && !loadCompleter.isCompleted) {
          loadCompleter.complete();
        }
      },
      onLoadResource: sourcePattern == null
          ? null
          : (controller, resource) {
              final resUrl = resource.url?.toString() ?? '';
              if (resUrl.isNotEmpty && sourcePattern.hasMatch(resUrl)) {
                matchedResource ??= resUrl;
              }
            },
      shouldOverrideUrlLoading: overridePattern == null
          ? null
          : (controller, navigationAction) async {
              final navUrl = navigationAction.request.url?.toString() ?? '';
              if (navUrl.isNotEmpty && overridePattern.hasMatch(navUrl)) {
                matchedResource ??= navUrl;
                if (!loadCompleter.isCompleted) {
                  loadCompleter.complete();
                }
                return NavigationActionPolicy.CANCEL;
              }
              return NavigationActionPolicy.ALLOW;
            },
      onAjaxReadyStateChange: ajaxPattern == null
          ? null
          : (controller, ajaxRequest) async {
              final reqUrl = ajaxRequest.url?.toString() ?? '';
              if (ajaxRequest.readyState == AjaxRequestReadyState.DONE &&
                  reqUrl.isNotEmpty &&
                  ajaxPattern.hasMatch(reqUrl)) {
                final text = ajaxRequest.responseText;
                if (text != null && text.isNotEmpty) {
                  matchedResource ??= text;
                  if (!loadCompleter.isCompleted) {
                    loadCompleter.complete();
                  }
                }
              }
              return AjaxRequestAction.PROCEED;
            },
    );

    final deadline = DateTime.now().add(timeout);
    Duration remaining(Duration cap) {
      final left = deadline.difference(DateTime.now());
      if (left <= Duration.zero) return const Duration(milliseconds: 200);
      return left < cap ? left : cap;
    }

    try {
      await headless.run().timeout(remaining(const Duration(seconds: 8)));
      await loadCompleter.future.timeout(
        remaining(timeout),
        onTimeout: () {},
      );

      final controller = headless.webViewController;
      var resultHtml = '';
      var finalUrl = normalizedUrl;
      var pollAttempt = 0;
      if (controller != null) {
        try {
          final u = await controller.getUrl().timeout(
            remaining(const Duration(seconds: 3)),
          );
          if (u != null && u.toString().isNotEmpty) {
            finalUrl = u.toString();
          }
        } catch (_) {}

        final cleanJs = js?.trim() ?? '';
        if (matchedResource != null) {
          resultHtml = matchedResource!;
        } else if (cleanJs.isNotEmpty) {
          try {
            final evaluated = await controller
                .evaluateJavascript(source: cleanJs)
                .timeout(remaining(const Duration(seconds: 6)));
            resultHtml = evaluated?.toString() ?? '';
          } catch (_) {
            try {
              resultHtml =
                  (await controller.getHtml().timeout(
                    remaining(const Duration(seconds: 4)),
                  )) ??
                  '';
            } catch (_) {}
          }
        } else {
          try {
            resultHtml =
                (await controller.getHtml().timeout(
                  remaining(const Duration(seconds: 5)),
                )) ??
                '';
          } catch (_) {}

          // Cloudflare JS challenge pages often trigger `onLoadStop` first and
          // redirect shortly after. Cap headless polling to ~2s so an occluded
          // WKWebView never burns CPU / heats the device on a stuck challenge.
          while (pollAttempt < 4 &&
              deadline.difference(DateTime.now()) >
                  const Duration(milliseconds: 900) &&
              (resultHtml.trim().isEmpty ||
                  QysgBridgeHelpers.antiBotChallengeReason(
                        statusCode: 200,
                        body: resultHtml,
                      ) !=
                      null)) {
            pollAttempt++;
            await Future<void>.delayed(const Duration(milliseconds: 500));
            try {
              final nextHtml = await controller.getHtml().timeout(
                remaining(const Duration(seconds: 3)),
              );
              if (nextHtml != null && nextHtml.isNotEmpty) {
                resultHtml = nextHtml;
              }
              final nextUrl = await controller.getUrl().timeout(
                remaining(const Duration(seconds: 2)),
              );
              if (nextUrl != null && nextUrl.toString().isNotEmpty) {
                finalUrl = nextUrl.toString();
              }
            } catch (_) {}
          }
        }
      }

      var resolvedUa = requestUa ?? '';
      if (controller != null) {
        try {
          final rawUa = await controller
              .evaluateJavascript(source: 'navigator.userAgent')
              .timeout(remaining(const Duration(seconds: 2)));
          if (rawUa is String && rawUa.trim().isNotEmpty) {
            resolvedUa = rawUa.trim();
          }
        } catch (_) {}
      }

      final cookies = await _extractAndSaveCookies(
        <String>[normalizedUrl, finalUrl],
        resolvedUa,
      );
      final cfReason = QysgBridgeHelpers.antiBotChallengeReason(
        statusCode: 200,
        body: resultHtml,
      );
      CloudflareDiagnostics.instance.record('headless_fetch', <String, Object?>{
        'origin': CloudflareDiagnostics.sanitizeOrigin(normalizedUrl),
        'final': CloudflareDiagnostics.sanitizeOrigin(finalUrl),
        'htmlLen': resultHtml.length,
        'title': QysgBridgeHelpers.classifyTitleForDiagnostics(resultHtml),
        'polls': pollAttempt,
        'cfPage': cfReason != null,
        'reason': cfReason ?? 'none',
        'hasCf': cookies['cf_clearance']?.isNotEmpty ?? false,
        'ua': CloudflareDiagnostics.summarizeUserAgent(resolvedUa),
      });
      final fetchResult = WebViewFetchResult(
        html: resultHtml,
        finalUrl: finalUrl,
        matchedResource: matchedResource,
        cookies: cookies,
        userAgent: resolvedUa.isEmpty ? null : resolvedUa,
      );
      if (isPlainHtmlFetch && cfReason != null) {
        _recordCooldown(<String>[normalizedUrl, finalUrl], fetchResult);
      } else if (isPlainHtmlFetch) {
        _clearCooldownForUrls(<String>[normalizedUrl, finalUrl]);
      }
      return fetchResult;
    } finally {
      // Explicitly stop loading and navigate to about:blank before dispose so
      // WebKit terminates any active Cloudflare JS/WASM challenge loops instead
      // of leaving the WebContent process spinning and heating the device.
      final ctrl = headless.webViewController;
      if (ctrl != null) {
        try {
          await ctrl.stopLoading().timeout(const Duration(milliseconds: 500));
        } catch (_) {}
        try {
          await ctrl
              .loadUrl(urlRequest: URLRequest(url: WebUri('about:blank')))
              .timeout(const Duration(milliseconds: 500));
        } catch (_) {}
      }
      try {
        await headless.dispose().timeout(const Duration(seconds: 4));
      } catch (_) {}
    }
  }

  @override
  Future<InteractiveBrowserResult> openInteractiveBrowser({
    required String url,
    String title = '浏览器验证',
    Map<String, String> headers = const <String, String>{},
    String? initialHtml,
    Map<String, FutureOr<dynamic> Function(List<dynamic>)>? customJsHandlers,
    Future<bool> Function(String url)? shouldOverrideUrlLoading,
    bool showVerifyAction = true,
  }) {
    final completer = Completer<InteractiveBrowserResult>();
    _interactiveLock = _interactiveLock.then((_) async {
      final nav = navigatorKey.currentState;
      if (nav == null) {
        completer.complete(const InteractiveBrowserResult());
        return;
      }
      try {
        final normalized = DioHttpClient.normalizeUrlScheme(url);
        final parsed = Uri.tryParse(normalized);
        final storedUa = (parsed != null && parsed.host.isNotEmpty)
            ? userAgentStore?.getForUri(parsed)
            : null;
        final ua = (storedUa != null && storedUa.isNotEmpty)
            ? storedUa
            : await getDefaultUserAgent();
        final res = await nav.push<InteractiveBrowserResult>(
          MaterialPageRoute<InteractiveBrowserResult>(
            builder: (_) => InteractiveWebViewScreen(
              url: url,
              title: title,
              headers: headers,
              cookieStore: cookieStore,
              userAgentStore: userAgentStore,
              defaultUserAgent: ua,
              initialHtml: initialHtml,
              customJsHandlers: customJsHandlers,
              shouldOverrideUrlLoading: shouldOverrideUrlLoading,
              showVerifyAction: showVerifyAction,
            ),
          ),
        );
        final resolvedResult = res ?? const InteractiveBrowserResult();
        if (resolvedResult.completed) {
          _clearCooldownForUrls(<String>[normalized, resolvedResult.finalUrl]);
        }
        if (resolvedResult.completed &&
            resolvedResult.html.trim().isNotEmpty &&
            QysgBridgeHelpers.antiBotChallengeReason(
                  statusCode: 200,
                  body: resolvedResult.html,
                ) ==
                null) {
          _verifiedHandoff.record(
            requestedUrl: normalized,
            finalUrl: resolvedResult.finalUrl.isNotEmpty
                ? resolvedResult.finalUrl
                : normalized,
            html: resolvedResult.html,
            cookies: resolvedResult.cookies,
            userAgent: resolvedResult.userAgent,
          );
        }
        completer.complete(resolvedResult);
      } catch (_) {
        if (!completer.isCompleted) {
          completer.complete(const InteractiveBrowserResult());
        }
      }
    });
    return completer.future;
  }
}
