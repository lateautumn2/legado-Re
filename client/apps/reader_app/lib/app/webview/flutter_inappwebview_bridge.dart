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
    for (final entry in stored.entries) {
      try {
        await manager.setCookie(
          url: webUri,
          name: entry.key,
          value: entry.value,
        );
      } catch (_) {}
    }
  }

  Future<Map<String, String>> _extractAndSaveCookies(
    List<String> urls,
    String ua,
  ) async {
    final result = <String, String>{};
    final manager = CookieManager.instance();
    for (final rawUrl in urls) {
      final normalized = DioHttpClient.normalizeUrlScheme(rawUrl);
      final parsed = Uri.tryParse(normalized);
      if (parsed == null || !parsed.hasScheme || parsed.host.isEmpty) {
        continue;
      }
      try {
        final cookies = await manager.getCookies(url: WebUri(normalized));
        final hostMap = <String, String>{};
        for (final c in cookies) {
          final val = c.value?.toString() ?? '';
          if (c.name.isNotEmpty && val.isNotEmpty) {
            hostMap[c.name] = val;
            result[c.name] = val;
          }
        }
        if (hostMap.isNotEmpty) {
          await cookieStore?.saveCookies(parsed, hostMap);
        }
        userAgentStore?.setForUri(parsed, ua);
      } catch (_) {}
    }
    return result;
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
    final normalizedUrl = DioHttpClient.normalizeUrlScheme(url);
    final defaultUa = await getDefaultUserAgent();
    final requestUa = headers['User-Agent'] ??
        headers['user-agent'] ??
        defaultUa;
    await _seedCookiesForUrl(normalizedUrl);

    final loadCompleter = Completer<void>();
    String? matchedResource;
    final hasOverrideRegex =
        overrideUrlRegex != null && overrideUrlRegex.trim().isNotEmpty;
    final hasSourceRegex = sourceRegex != null && sourceRegex.trim().isNotEmpty;
    final hasAjaxRegex = ajaxRegex != null && ajaxRegex.trim().isNotEmpty;
    final overridePattern = hasOverrideRegex ? RegExp(overrideUrlRegex) : null;
    final sourcePattern = hasSourceRegex ? RegExp(sourceRegex) : null;
    final ajaxPattern = hasAjaxRegex ? RegExp(ajaxRegex) : null;

    var postDispatched = false;
    final headless = HeadlessInAppWebView(
      initialUrlRequest: (html != null && html.trim().isNotEmpty) ||
              (body != null && body.trim().isNotEmpty)
          ? null
          : URLRequest(
              url: WebUri(normalizedUrl),
              headers: headers.isEmpty ? null : headers,
            ),
      initialData: (html != null && html.trim().isNotEmpty)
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
      onWebViewCreated: (controller) {
        if ((html == null || html.trim().isEmpty) &&
            body != null &&
            body.trim().isNotEmpty) {
          postDispatched = true;
          unawaited(
            controller.postUrl(
              url: WebUri(normalizedUrl),
              postData: Uint8List.fromList(utf8.encode(body)),
            ),
          );
        }
      },
      onLoadStop: (controller, loadedUrl) {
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
      await headless.run();
      await loadCompleter.future.timeout(timeout, onTimeout: () {});
      if (postDispatched) {
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }

      final controller = headless.webViewController;
      var resultHtml = '';
      var finalUrl = normalizedUrl;
      if (controller != null) {
        try {
          final u = await controller.getUrl();
          if (u != null && u.toString().isNotEmpty) {
            finalUrl = u.toString();
          }
        } catch (_) {}

        final cleanJs = js?.trim() ?? '';
        if (matchedResource != null) {
          resultHtml = matchedResource!;
        } else if (cleanJs.isNotEmpty) {
          try {
            final evaluated = await controller.evaluateJavascript(
              source: cleanJs,
            );
            resultHtml = evaluated?.toString() ?? '';
          } catch (_) {
            resultHtml = (await controller.getHtml()) ?? '';
          }
        } else {
          resultHtml = (await controller.getHtml()) ?? '';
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
      await headless.dispose();
    }
  }

  @override
  Future<InteractiveBrowserResult> openInteractiveBrowser({
    required String url,
    String title = '浏览器验证',
    Map<String, String> headers = const <String, String>{},
    Future<bool> Function(String url)? shouldOverrideUrlLoading,
  }) {
    final completer = Completer<InteractiveBrowserResult>();
    _interactiveLock = _interactiveLock.then((_) async {
      final nav = navigatorKey.currentState;
      if (nav == null) {
        completer.complete(const InteractiveBrowserResult());
        return;
      }
      try {
        final ua = await getDefaultUserAgent();
        final res = await nav.push<InteractiveBrowserResult>(
          MaterialPageRoute<InteractiveBrowserResult>(
            builder: (_) => InteractiveWebViewScreen(
              url: url,
              title: title,
              headers: headers,
              cookieStore: cookieStore,
              userAgentStore: userAgentStore,
              defaultUserAgent: ua,
              shouldOverrideUrlLoading: shouldOverrideUrlLoading,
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
