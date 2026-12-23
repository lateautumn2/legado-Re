import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:core_network/core_network.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reader_app/app/app_log_store.dart';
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
  final MirrorRedirectCache _mirrorCache = MirrorRedirectCache();
  final HeadlessChallengeCooldown _challengeCooldown =
      HeadlessChallengeCooldown();
  _OverlayWebViewSession? _overlaySession;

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

  Future<({int seeded, int skipped})> _seedCookiesForUrl(String url) =>
      WebViewCookieSync.seedCookiesForUrl(
        cookieStore: cookieStore,
        manager: CookieManager.instance(),
        url: url,
      );

  Future<void> _disposeOverlaySession() async {
    final session = _overlaySession;
    _overlaySession = null;
    if (session != null) {
      await session.dispose();
    }
  }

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

  static final RegExp _inlineFlagPattern = RegExp(r'^\(\?([imsudU]+)\)');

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
    final inlineFlagMatch = _inlineFlagPattern.firstMatch(pattern);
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
        _mirrorCache.record(normalizedUrl, handedOff.finalUrl);
        _challengeCooldown.clearForUrls(<String>[
          normalizedUrl,
          handedOff.finalUrl,
          ..._mirrorCache.aliasesFor(<String>[handedOff.finalUrl]),
        ]);
        CloudflareDiagnostics.instance.record('headless_handoff', <String, Object?>{
          'origin': CloudflareDiagnostics.sanitizeOrigin(normalizedUrl),
          'final': CloudflareDiagnostics.sanitizeOrigin(handedOff.finalUrl),
          'htmlLen': handedOff.html.length,
          'title': QysgBridgeHelpers.classifyTitleForDiagnostics(handedOff.html),
          'hasCf': handedOff.cookies['cf_clearance']?.isNotEmpty ?? false,
        });
        return handedOff;
      }
      final rewrittenPreview = _mirrorCache.rewrite(normalizedUrl);
      final cooling = _challengeCooldown.check(rewrittenPreview ?? normalizedUrl) ??
          _challengeCooldown.check(normalizedUrl);
      if (cooling != null) {
        CloudflareDiagnostics.instance.record('headless_cooldown', <String, Object?>{
          'origin': CloudflareDiagnostics.sanitizeOrigin(normalizedUrl),
          'final': CloudflareDiagnostics.sanitizeOrigin(cooling.finalUrl),
          'rewritten': rewrittenPreview != null,
        });
        return cooling;
      }
    }

    final rewrittenUrl =
        isPlainHtmlFetch ? _mirrorCache.rewrite(normalizedUrl) : null;
    final effectiveUrl = rewrittenUrl ?? normalizedUrl;
    var result = await _executeBackgroundFetch(
      originalUrl: normalizedUrl,
      targetUrl: effectiveUrl,
      rewritten: rewrittenUrl != null,
      isPlainHtmlFetch: isPlainHtmlFetch,
      html: html,
      js: js,
      body: body,
      headers: headers,
      overrideUrlRegex: overrideUrlRegex,
      sourceRegex: sourceRegex,
      ajaxRegex: ajaxRegex,
      timeout: timeout,
    );

    // If a rewritten mirror URL failed to return any body (e.g. host rotated
    // or returned dead HTML), clear the learned mapping and retry the original
    // source URL once.
    if (rewrittenUrl != null && result.html.trim().isEmpty) {
      _mirrorCache.clearForOrigin(normalizedUrl);
      result = await _executeBackgroundFetch(
        originalUrl: normalizedUrl,
        targetUrl: normalizedUrl,
        rewritten: false,
        isPlainHtmlFetch: isPlainHtmlFetch,
        html: html,
        js: js,
        body: body,
        headers: headers,
        overrideUrlRegex: overrideUrlRegex,
        sourceRegex: sourceRegex,
        ajaxRegex: ajaxRegex,
        timeout: timeout,
      );
    }
    return result;
  }

  Future<WebViewFetchResult> _executeBackgroundFetch({
    required String originalUrl,
    required String targetUrl,
    required bool rewritten,
    required bool isPlainHtmlFetch,
    String? html,
    String? js,
    String? body,
    Map<String, String> headers = const <String, String>{},
    String? overrideUrlRegex,
    String? sourceRegex,
    String? ajaxRegex,
    Duration timeout = const Duration(seconds: 20),
  }) async {
    final parsedUri = Uri.tryParse(targetUrl);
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
    final seedStats = await _seedCookiesForUrl(targetUrl);

    final deadline = DateTime.now().add(timeout);
    Duration remaining(Duration cap) {
      final left = deadline.difference(DateTime.now());
      if (left <= Duration.zero) return const Duration(milliseconds: 200);
      return left < cap ? left : cap;
    }

    // On Apple platforms, reuse a real Flutter `InAppWebView` mounted in the
    // app `Overlay` for plain HTML fetches so WebKit gets the exact same
    // widget/view hierarchy and post-creation `loadUrl` lifecycle as
    // `InteractiveWebViewScreen` (avoiding `HeadlessInAppWebView.swift`'s
    // deprecated `keyWindow` + `sendSubviewToBack` heuristics).
    if (isPlainHtmlFetch &&
        WebViewCookieSync.isApplePlatform &&
        navigatorKey.currentState?.overlay != null) {
      final overlayResult = await _fetchWithOverlayWebView(
        originalUrl: originalUrl,
        targetUrl: targetUrl,
        rewritten: rewritten,
        seedSkipped: seedStats.skipped,
        requestUa: requestUa,
        sanitizedHeaders: sanitizedHeaders,
        deadline: deadline,
        remaining: remaining,
      );
      if (overlayResult != null) {
        return overlayResult;
      }
    }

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
      normalizedUrl: targetUrl,
      html: html,
      body: body,
      sanitizedHeaders: sanitizedHeaders,
    );

    final headless = HeadlessInAppWebView(
      initialUrlRequest: initialRequest,
      initialData: hasInlineHtml
          ? InAppWebViewInitialData(
              data: html,
              baseUrl: targetUrl.isEmpty ? null : WebUri(targetUrl),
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

    try {
      await headless.run().timeout(remaining(const Duration(seconds: 8)));
      await loadCompleter.future.timeout(
        remaining(timeout),
        onTimeout: () {},
      );

      final controller = headless.webViewController;
      final finalized = await _finalizeFetchFromController(
        controller: controller,
        mode: 'headless',
        originalUrl: originalUrl,
        targetUrl: targetUrl,
        rewritten: rewritten,
        seedSkipped: seedStats.skipped,
        isPlainHtmlFetch: isPlainHtmlFetch,
        matchedResource: matchedResource,
        js: js,
        requestUa: requestUa,
        deadline: deadline,
        remaining: remaining,
      );
      return finalized.result;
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

  Future<WebViewFetchResult?> _fetchWithOverlayWebView({
    required String originalUrl,
    required String targetUrl,
    required bool rewritten,
    required int seedSkipped,
    required String? requestUa,
    required Map<String, String> sanitizedHeaders,
    required DateTime deadline,
    required Duration Function(Duration cap) remaining,
  }) async {
    final overlay = navigatorKey.currentState?.overlay;
    if (overlay == null) {
      return null;
    }

    var session = _overlaySession;
    if (session == null || !session.isAlive || session.userAgent != requestUa) {
      await _disposeOverlaySession();
      session = _OverlayWebViewSession(userAgent: requestUa);
      _overlaySession = session;
      final mountedOk = await session.mount(
        overlay,
        timeout: remaining(const Duration(seconds: 5)),
      );
      if (!mountedOk) {
        await _disposeOverlaySession();
        return null;
      }
    }

    final controller = session.controller;
    if (controller == null) {
      await _disposeOverlaySession();
      return null;
    }

    await session.stopForNextLoad();
    final loadDone = session.beginNextLoad();
    try {
      await controller
          .loadUrl(
            urlRequest: URLRequest(
              url: WebUri(targetUrl),
              headers: sanitizedHeaders.isEmpty ? null : sanitizedHeaders,
              cachePolicy: URLRequestCachePolicy.RELOAD_IGNORING_LOCAL_CACHE_DATA,
            ),
          )
          .timeout(remaining(const Duration(seconds: 8)));
      await loadDone.timeout(
        remaining(const Duration(seconds: 12)),
        onTimeout: () {},
      );
    } catch (_) {
      await _disposeOverlaySession();
      return null;
    }

    final finalized = await _finalizeFetchFromController(
      controller: controller,
      mode: 'overlay',
      originalUrl: originalUrl,
      targetUrl: targetUrl,
      rewritten: rewritten,
      seedSkipped: seedSkipped,
      isPlainHtmlFetch: true,
      matchedResource: null,
      js: null,
      requestUa: requestUa,
      cachedSessionUa: session.resolvedUserAgent,
      onResolvedUa: (ua) => session!.resolvedUserAgent = ua,
      deadline: deadline,
      remaining: remaining,
    );

    if (finalized.cfReason != null) {
      // Kill any active Turnstile/WASM challenge loop immediately so the
      // warm WebView never burns CPU / heats the device.
      await session.parkAtBlank();
    } else {
      session.scheduleIdleDispose(() {
        if (identical(_overlaySession, session)) {
          _overlaySession = null;
        }
      });
    }
    return finalized.result;
  }

  Future<({WebViewFetchResult result, String? cfReason})>
      _finalizeFetchFromController({
    required InAppWebViewController? controller,
    required String mode,
    required String originalUrl,
    required String targetUrl,
    required bool rewritten,
    required int seedSkipped,
    required bool isPlainHtmlFetch,
    required String? matchedResource,
    required String? js,
    required String? requestUa,
    String? cachedSessionUa,
    ValueChanged<String>? onResolvedUa,
    required DateTime deadline,
    required Duration Function(Duration cap) remaining,
  }) async {
    var resultHtml = '';
    var finalUrl = targetUrl;
    String? cfReason;
    var pollAttempt = 0;
    if (controller != null) {
      final cleanJs = js?.trim() ?? '';
      if (matchedResource != null) {
        try {
          final u = await controller.getUrl().timeout(
            remaining(const Duration(seconds: 3)),
          );
          if (u != null && u.toString().isNotEmpty) {
            finalUrl = u.toString();
          }
        } catch (_) {}
        resultHtml = matchedResource;
      } else if (cleanJs.isNotEmpty) {
        try {
          final u = await controller.getUrl().timeout(
            remaining(const Duration(seconds: 3)),
          );
          if (u != null && u.toString().isNotEmpty) {
            finalUrl = u.toString();
          }
        } catch (_) {}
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
        // Fetch current URL and HTML in parallel to trim one IPC round-trip.
        final initial = await Future.wait<Object?>(<Future<Object?>>[
          controller
              .getUrl()
              .timeout(remaining(const Duration(seconds: 3)))
              .then<Object?>((u) => u, onError: (_) => null),
          controller
              .getHtml()
              .timeout(remaining(const Duration(seconds: 5)))
              .then<Object?>((h) => h, onError: (_) => null),
        ]);
        final initialUrl = initial[0];
        if (initialUrl != null && initialUrl.toString().isNotEmpty) {
          finalUrl = initialUrl.toString();
        }
        final initialHtml = initial[1];
        if (initialHtml is String) {
          resultHtml = initialHtml;
        }
        cfReason = resultHtml.trim().isEmpty
            ? null
            : QysgBridgeHelpers.antiBotChallengeReason(
                statusCode: 200,
                body: resultHtml,
              );

        // Cloudflare JS challenge pages often trigger `onLoadStop` first and
        // redirect shortly after. Cap background polling to ~2s so WebKit never
        // burns CPU / heats the device on a stuck challenge.
        while (pollAttempt < 4 &&
            deadline.difference(DateTime.now()) >
                const Duration(milliseconds: 900) &&
            (resultHtml.trim().isEmpty || cfReason != null)) {
          pollAttempt++;
          await Future<void>.delayed(const Duration(milliseconds: 500));
          final polled = await Future.wait<Object?>(<Future<Object?>>[
            controller
                .getHtml()
                .timeout(remaining(const Duration(seconds: 3)))
                .then<Object?>((h) => h, onError: (_) => null),
            controller
                .getUrl()
                .timeout(remaining(const Duration(seconds: 2)))
                .then<Object?>((u) => u, onError: (_) => null),
          ]);
          final nextHtml = polled[0];
          if (nextHtml is String && nextHtml.isNotEmpty) {
            resultHtml = nextHtml;
            cfReason = QysgBridgeHelpers.antiBotChallengeReason(
              statusCode: 200,
              body: resultHtml,
            );
          }
          final nextUrl = polled[1];
          if (nextUrl != null && nextUrl.toString().isNotEmpty) {
            finalUrl = nextUrl.toString();
          }
        }
      }
    }

    var resolvedUa = (cachedSessionUa != null && cachedSessionUa.isNotEmpty)
        ? cachedSessionUa
        : (requestUa ?? '');
    if (controller != null &&
        (cachedSessionUa == null || cachedSessionUa.isEmpty)) {
      try {
        final rawUa = await controller
            .evaluateJavascript(source: 'navigator.userAgent')
            .timeout(remaining(const Duration(seconds: 2)));
        if (rawUa is String && rawUa.trim().isNotEmpty) {
          resolvedUa = rawUa.trim();
          onResolvedUa?.call(resolvedUa);
        }
      } catch (_) {}
    }

    _mirrorCache.record(originalUrl, finalUrl);
    final cookies = await _extractAndSaveCookies(
      <String>[originalUrl, targetUrl, finalUrl],
      resolvedUa,
    );
    cfReason ??= QysgBridgeHelpers.antiBotChallengeReason(
      statusCode: 200,
      body: resultHtml,
    );
    CloudflareDiagnostics.instance.record('headless_fetch', <String, Object?>{
      'mode': mode,
      'rewritten': rewritten,
      'seedSkip': seedSkipped,
      'origin': CloudflareDiagnostics.sanitizeOrigin(originalUrl),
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
      _challengeCooldown.record(
        <String>[originalUrl, targetUrl, finalUrl],
        fetchResult,
      );
    } else if (isPlainHtmlFetch) {
      _challengeCooldown.clearForUrls(<String>[
        originalUrl,
        targetUrl,
        finalUrl,
        ..._mirrorCache.aliasesFor(<String>[finalUrl]),
      ]);
    }
    return (result: fetchResult, cfReason: cfReason);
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
        // Release any warm background Overlay WebView before presenting the
        // interactive screen so only one WKWebView owns the session.
        await _disposeOverlaySession();
        final normalized = DioHttpClient.normalizeUrlScheme(url);
        final origin = CloudflareDiagnostics.sanitizeOrigin(normalized);
        AppLogStore.instance.event('打开网页：$title${origin.isEmpty ? '' : ' ($origin)'}');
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
          AppLogStore.instance.event('完成网页验证：$title');
          _mirrorCache.record(normalized, resolvedResult.finalUrl);
          _challengeCooldown.clearForUrls(<String>[
            normalized,
            resolvedResult.finalUrl,
            ..._mirrorCache.aliasesFor(<String>[
              normalized,
              resolvedResult.finalUrl,
            ]),
          ]);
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

/// Manages a single reusable Flutter `InAppWebView` mounted in the app's
/// `Overlay` so background fetches on Apple platforms match the exact
/// `WKWebView` view hierarchy and lifecycle of `InteractiveWebViewScreen`.
class _OverlayWebViewSession {
  _OverlayWebViewSession({required this.userAgent});

  final String? userAgent;
  String? resolvedUserAgent;
  OverlayEntry? _entry;
  InAppWebViewController? _controller;
  Completer<void>? _loadCompleter;
  Timer? _idleTimer;
  int _activeLoadId = 0;
  bool _disposed = false;

  bool get isAlive => !_disposed && _entry != null && _controller != null;
  InAppWebViewController? get controller => _controller;

  Future<bool> mount(
    OverlayState overlay, {
    required Duration timeout,
  }) async {
    if (_disposed) return false;
    final created = Completer<bool>();
    final entry = OverlayEntry(
      builder: (_) => Positioned.fill(
        child: IgnorePointer(
          ignoring: true,
          child: Opacity(
            opacity: 0.01,
            child: InAppWebView(
              initialSettings: InAppWebViewSettings(
                javaScriptEnabled: true,
                domStorageEnabled: true,
                databaseEnabled: true,
                thirdPartyCookiesEnabled: true,
                sharedCookiesEnabled: !WebViewCookieSync.isApplePlatform,
                useHybridComposition: true,
                mixedContentMode:
                    MixedContentMode.MIXED_CONTENT_COMPATIBILITY_MODE,
                userAgent: userAgent,
              ),
              onWebViewCreated: (ctrl) {
                if (_disposed) {
                  if (!created.isCompleted) created.complete(false);
                  return;
                }
                _controller = ctrl;
                if (!created.isCompleted) created.complete(true);
              },
              onLoadStop: (ctrl, loadedUrl) {
                final str = loadedUrl?.toString().trim().toLowerCase() ?? '';
                if (str.isEmpty || str == 'about:blank') {
                  return;
                }
                final pending = _loadCompleter;
                if (pending != null && !pending.isCompleted) {
                  pending.complete();
                }
              },
              onReceivedError: (ctrl, request, error) {
                if (request.isForMainFrame ?? false) {
                  final pending = _loadCompleter;
                  if (pending != null && !pending.isCompleted) {
                    pending.complete();
                  }
                }
              },
            ),
          ),
        ),
      ),
    );
    _entry = entry;
    try {
      overlay.insert(entry);
      return await created.future.timeout(timeout, onTimeout: () => false);
    } catch (_) {
      return false;
    }
  }

  /// Stops any prior navigation before arming the next load completer so
  /// neither `stopLoading()` nor a stale `onLoadStop` can race with the new URL.
  Future<void> stopForNextLoad() async {
    _idleTimer?.cancel();
    _idleTimer = null;
    _activeLoadId++;
    final previous = _loadCompleter;
    _loadCompleter = null;
    if (previous != null && !previous.isCompleted) {
      previous.complete();
    }
    final ctrl = _controller;
    if (ctrl != null) {
      try {
        await ctrl.stopLoading().timeout(const Duration(milliseconds: 400));
      } catch (_) {}
    }
  }

  /// Arms the completer for the upcoming `loadUrl` call.
  Future<void> beginNextLoad() {
    final loadId = _activeLoadId;
    final completer = Completer<void>();
    _loadCompleter = completer;
    return completer.future.whenComplete(() {
      if (_activeLoadId == loadId && identical(_loadCompleter, completer)) {
        _loadCompleter = null;
      }
    });
  }

  Future<void> parkAtBlank() async {
    _idleTimer?.cancel();
    _idleTimer = null;
    _activeLoadId++;
    final pending = _loadCompleter;
    _loadCompleter = null;
    if (pending != null && !pending.isCompleted) {
      pending.complete();
    }
    final ctrl = _controller;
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
  }

  void scheduleIdleDispose(VoidCallback onDetached) {
    _idleTimer?.cancel();
    _idleTimer = Timer(const Duration(seconds: 25), () {
      onDetached();
      unawaited(dispose());
    });
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    await parkAtBlank();
    final entry = _entry;
    _entry = null;
    _controller = null;
    try {
      entry?.remove();
    } catch (_) {}
  }
}
