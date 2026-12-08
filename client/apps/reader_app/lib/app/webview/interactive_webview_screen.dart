import 'dart:async';

import 'package:core_network/core_network.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:material_ui/material_ui.dart';

class InteractiveWebViewScreen extends StatefulWidget {
  const InteractiveWebViewScreen({
    super.key,
    required this.url,
    required this.title,
    this.headers = const <String, String>{},
    this.cookieStore,
    this.userAgentStore,
    this.defaultUserAgent = DioHttpClient.defaultUserAgent,
    this.shouldOverrideUrlLoading,
  });

  final String url;
  final String title;
  final Map<String, String> headers;
  final CookieStorePort? cookieStore;
  final HostUserAgentStore? userAgentStore;
  final String defaultUserAgent;
  final Future<bool> Function(String url)? shouldOverrideUrlLoading;

  @override
  State<InteractiveWebViewScreen> createState() =>
      _InteractiveWebViewScreenState();
}

class _InteractiveWebViewScreenState extends State<InteractiveWebViewScreen> {
  InAppWebViewController? _controller;
  double _progress = 0.0;
  late String _currentUrl = DioHttpClient.normalizeUrlScheme(widget.url);
  bool _finishing = false;
  bool _initialLoadStarted = false;

  Future<void> _seedCookiesAndLoad(InAppWebViewController controller) async {
    final targetUri = Uri.tryParse(_currentUrl);
    final store = widget.cookieStore;
    if (targetUri != null && store != null) {
      final stored = await store.loadCookies(targetUri);
      if (stored.isNotEmpty) {
        final cookieManager = CookieManager.instance();
        final webUri = WebUri(_currentUrl);
        for (final entry in stored.entries) {
          await cookieManager.setCookie(
            url: webUri,
            name: entry.key,
            value: entry.value,
          );
        }
      }
    }

    if (!mounted) {
      return;
    }

    final reqHeaders = <String, String>{
      ...widget.headers,
    };
    await controller.loadUrl(
      urlRequest: URLRequest(
        url: WebUri(_currentUrl),
        headers: reqHeaders.isEmpty ? null : reqHeaders,
      ),
    );
  }

  Future<InteractiveBrowserResult> _collectState({
    required bool markCompleted,
  }) async {
    final controller = _controller;
    var finalUrl = _currentUrl;
    var html = '';
    var ua = widget.defaultUserAgent;

    if (controller != null) {
      try {
        final uri = await controller.getUrl();
        if (uri != null && uri.toString().isNotEmpty) {
          finalUrl = uri.toString();
        }
      } catch (_) {}
      try {
        html = (await controller.getHtml()) ?? '';
      } catch (_) {}
      try {
        final rawUa = await controller.evaluateJavascript(
          source: 'navigator.userAgent',
        );
        if (rawUa is String && rawUa.trim().isNotEmpty) {
          ua = rawUa.replaceAll('; wv', '').trim();
        }
      } catch (_) {}
    }

    final collectedCookies = <String, String>{};
    final cookieManager = CookieManager.instance();
    final urlsToSync = <String>{_currentUrl, finalUrl, widget.url};
    for (final rawUrl in urlsToSync) {
      final normalized = DioHttpClient.normalizeUrlScheme(rawUrl);
      final parsed = Uri.tryParse(normalized);
      if (parsed == null || !parsed.hasScheme || parsed.host.isEmpty) {
        continue;
      }
      try {
        final cookies = await cookieManager.getCookies(url: WebUri(normalized));
        final hostMap = <String, String>{};
        for (final c in cookies) {
          final value = c.value?.toString() ?? '';
          if (c.name.isNotEmpty && value.isNotEmpty) {
            hostMap[c.name] = value;
            collectedCookies[c.name] = value;
          }
        }
        if (hostMap.isNotEmpty) {
          await widget.cookieStore?.saveCookies(parsed, hostMap);
        }
        widget.userAgentStore?.setForUri(parsed, ua);
      } catch (_) {}
    }

    final resolvedCompleted =
        markCompleted || collectedCookies.containsKey('cf_clearance');

    return InteractiveBrowserResult(
      html: html,
      finalUrl: finalUrl,
      cookies: collectedCookies,
      userAgent: ua,
      completed: resolvedCompleted,
    );
  }

  Future<void> _finish({required bool markCompleted}) async {
    if (_finishing) {
      return;
    }
    _finishing = true;
    final result = await _collectState(markCompleted: markCompleted);
    if (mounted) {
      Navigator.of(context).pop(result);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;

    return PopScope<InteractiveBrowserResult>(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) {
          unawaited(_finish(markCompleted: false));
        }
      },
      child: Scaffold(
        backgroundColor: tokens.canvasBg,
        appBar: AppBar(
          leading: IconButton(
            tooltip: '关闭',
            icon: const Icon(Icons.close_rounded),
            onPressed: () => unawaited(_finish(markCompleted: false)),
          ),
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                widget.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
              Text(
                _currentUrl,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: tokens.inkMuted,
                  fontSize: 11,
                  fontWeight: FontWeight.w400,
                ),
              ),
            ],
          ),
          actions: <Widget>[
            IconButton(
              tooltip: '刷新页面',
              icon: const Icon(Icons.refresh_rounded, size: 20),
              onPressed: () => unawaited(_controller?.reload() ?? Future.value()),
            ),
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: MinimalPill(
                label: '完成验证',
                icon: Icons.verified_user_outlined,
                selected: true,
                onTap: () => unawaited(_finish(markCompleted: true)),
              ),
            ),
          ],
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(2),
            child: _progress > 0 && _progress < 1
                ? LinearProgressIndicator(
                    value: _progress,
                    minHeight: 2,
                    color: tokens.accent,
                    backgroundColor: tokens.hairlineBorder,
                  )
                : const HairlineDivider(),
          ),
        ),
        body: InAppWebView(
          initialSettings: InAppWebViewSettings(
            javaScriptEnabled: true,
            domStorageEnabled: true,
            databaseEnabled: true,
            thirdPartyCookiesEnabled: true,
            sharedCookiesEnabled: true,
            useHybridComposition: true,
            mixedContentMode: MixedContentMode.MIXED_CONTENT_COMPATIBILITY_MODE,
            useShouldOverrideUrlLoading:
                widget.shouldOverrideUrlLoading != null,
            userAgent: widget.defaultUserAgent,
          ),
          onWebViewCreated: (controller) {
            _controller = controller;
            if (!_initialLoadStarted) {
              _initialLoadStarted = true;
              unawaited(_seedCookiesAndLoad(controller));
            }
          },
          onLoadStart: (controller, url) {
            if (mounted && url != null && url.toString().isNotEmpty) {
              setState(() => _currentUrl = url.toString());
            }
          },
          onLoadStop: (controller, url) {
            if (mounted && url != null && url.toString().isNotEmpty) {
              setState(() => _currentUrl = url.toString());
            }
          },
          onProgressChanged: (controller, progress) {
            if (mounted) {
              setState(() => _progress = progress / 100.0);
            }
          },
          shouldOverrideUrlLoading: widget.shouldOverrideUrlLoading == null
              ? null
              : (controller, navigationAction) async {
                  final url = navigationAction.request.url?.toString() ?? '';
                  final allow = await widget.shouldOverrideUrlLoading!(url);
                  return allow
                      ? NavigationActionPolicy.ALLOW
                      : NavigationActionPolicy.CANCEL;
                },
        ),
      ),
    );
  }
}
