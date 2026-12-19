import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:core_network/core_network.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reader_app/app/webview/interactive_webview_screen.dart';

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
    _cachedUserAgent = DioHttpClient.defaultUserAgent;
    return DioHttpClient.defaultUserAgent;
  }

  Future<void> _seedCookiesForUrl(String url) async {
    final store = cookieStore;
    if (store == null || url.isEmpty) {
      return;
    }
    final parsed = Uri.tryParse(url);
    if (parsed == null || !parsed.hasScheme || parsed.host.isEmpty) {
      return;
    }
    final stored = await store.loadCookies(parsed);
    if (stored.isEmpty) {
      return;
    }
    final manager = CookieManager.instance();
    final webUri = WebUri(url);
    final existing = <String, String>{};
    try {
      for (final c in await manager.getCookies(url: webUri)) {
        final v = c.value?.toString() ?? '';
        if (c.name.isNotEmpty && v.isNotEmpty) {
          existing[c.name] = v;
        }
      }
    } catch (_) {}
    for (final entry in stored.entries) {
      if (existing[entry.key] == entry.value) {
        continue;
      }
      try {
        await manager.setCookie(
          url: webUri,
          name: entry.key,
          value: entry.value,
        );
      } catch (_) {}
    }
  }

  static List<String> _expandUrlsForCookies(Iterable<String> urls) {
    final out = <String>{};
    for (final rawUrl in urls) {
      final normalized = DioHttpClient.normalizeUrlScheme(rawUrl);
      final parsed = Uri.tryParse(normalized);
      if (parsed == null || !parsed.hasScheme || parsed.host.isEmpty) {
        continue;
      }
      out.add(normalized);
      out.add('${parsed.scheme}://${parsed.host}');
      final host = parsed.host.toLowerCase();
      final reg = HostUserAgentStore.registrableDomain(host);
      if (reg != null && reg != host) {
        out.add('${parsed.scheme}://$reg');
      }
    }
    return out.toList(growable: false);
  }

  Future<Map<String, String>> _extractAndSaveCookies(
    List<String> urls,
    String ua,
  ) async {
    final result = <String, String>{};
    final manager = CookieManager.instance();
    try {
      await manager
          .flush()
          .timeout(const Duration(milliseconds: 150), onTimeout: () {});
    } catch (_) {}

    final byHost = <String, Map<String, String>>{};
    final schemeByHost = <String, String>{};
    final expanded = _expandUrlsForCookies(urls);

    for (final normalized in expanded) {
      final parsed = Uri.tryParse(normalized);
      if (parsed == null || !parsed.hasScheme || parsed.host.isEmpty) {
        continue;
      }
      final hostLower = parsed.host.toLowerCase();
      schemeByHost[hostLower] ??= parsed.scheme;
      try {
        final cookies = await manager.getCookies(url: WebUri(normalized));
        final hostMap = byHost.putIfAbsent(hostLower, () => <String, String>{});
        for (final c in cookies) {
          final val = c.value?.toString() ?? '';
          if (c.name.isNotEmpty && val.isNotEmpty) {
            hostMap[c.name] = val;
            result[c.name] = val;
            final cDomain = (c.domain ?? '')
                .trim()
                .toLowerCase()
                .replaceFirst(RegExp(r'^\.+'), '');
            if (cDomain.isNotEmpty &&
                cDomain != hostLower &&
                !HostUserAgentStore.isPublicSuffix(cDomain) &&
                hostLower.endsWith('.$cDomain')) {
              schemeByHost[cDomain] ??= parsed.scheme;
              byHost.putIfAbsent(cDomain, () => <String, String>{})[c.name] = val;
            }
          }
        }
        userAgentStore?.setForUri(parsed, ua);
      } catch (_) {}
    }

    for (final entry in byHost.entries) {
      if (entry.value.isNotEmpty) {
        await cookieStore?.saveCookies(
          Uri(scheme: schemeByHost[entry.key] ?? 'https', host: entry.key),
          entry.value,
        );
      }
    }
    return result;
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
      );
    }
    return URLRequest(
      url: WebUri(normalizedUrl),
      headers: sanitizedHeaders.isEmpty ? null : sanitizedHeaders,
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
  }) async {
    SourceTransportMetrics.recordWebView();
    final normalizedUrl = DioHttpClient.normalizeUrlScheme(url);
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
    final requestUa = (storedUa != null && storedUa.isNotEmpty)
        ? storedUa
        : ((headerUa != null && headerUa.trim().isNotEmpty)
            ? headerUa.trim()
            : defaultUa);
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
        sharedCookiesEnabled: true,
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
        }
      }

      final cookies = await _extractAndSaveCookies(
        <String>[normalizedUrl, finalUrl],
        requestUa,
      );
      return WebViewFetchResult(
        html: resultHtml,
        finalUrl: finalUrl,
        matchedResource: matchedResource,
        cookies: cookies,
        userAgent: requestUa,
      );
    } finally {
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
        completer.complete(res ?? const InteractiveBrowserResult());
      } catch (_) {
        if (!completer.isCompleted) {
          completer.complete(const InteractiveBrowserResult());
        }
      }
    });
    return completer.future;
  }
}
