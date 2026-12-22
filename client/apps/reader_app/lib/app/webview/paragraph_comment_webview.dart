import 'dart:async';

import 'package:core_network/core_network.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reader_app/app/webview/interactive_webview_screen.dart';

/// Embedded WebView displayed directly inside the paragraph-comments popup
/// sheet so source comment pages keep their original layout and interactivity.
class ParagraphCommentWebView extends StatefulWidget {
  const ParagraphCommentWebView({
    super.key,
    required this.url,
    required this.title,
    required this.reloadSignal,
    this.headers = const <String, String>{},
    this.cookieStore,
    this.defaultUserAgent = DioHttpClient.defaultUserAgent,
  });

  final String url;
  final String title;
  final ValueListenable<int> reloadSignal;
  final Map<String, String> headers;
  final CookieStorePort? cookieStore;
  final String defaultUserAgent;

  @override
  State<ParagraphCommentWebView> createState() =>
      _ParagraphCommentWebViewState();
}

class _ParagraphCommentWebViewState extends State<ParagraphCommentWebView> {
  InAppWebViewController? _controller;
  double _progress = 0;
  bool _initialLoadStarted = false;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    widget.reloadSignal.addListener(_onReloadSignal);
  }

  @override
  void didUpdateWidget(covariant ParagraphCommentWebView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.reloadSignal != widget.reloadSignal) {
      oldWidget.reloadSignal.removeListener(_onReloadSignal);
      widget.reloadSignal.addListener(_onReloadSignal);
    }
  }

  @override
  void dispose() {
    widget.reloadSignal.removeListener(_onReloadSignal);
    super.dispose();
  }

  void _onReloadSignal() {
    final controller = _controller;
    if (controller == null) return;
    if (mounted) {
      setState(() => _loadError = null);
    }
    unawaited(controller.reload());
  }

  Future<void> _seedCookiesAndLoad(InAppWebViewController controller) async {
    final targetUri = Uri.tryParse(widget.url);
    final store = widget.cookieStore;
    if (targetUri != null && store != null) {
      final stored = await store.loadCookies(targetUri);
      if (stored.isNotEmpty) {
        final cookieManager = CookieManager.instance();
        final webUri = WebUri(widget.url);
        final existing = <String, String>{};
        try {
          for (final c in await cookieManager.getCookies(url: webUri)) {
            final v = c.value?.toString() ?? '';
            if (c.name.isNotEmpty && v.isNotEmpty) {
              existing[c.name] = v;
            }
          }
        } catch (_) {}
        for (final entry in stored.entries) {
          if (existing[entry.key] == entry.value) continue;
          try {
            await cookieManager.setCookie(
              url: webUri,
              name: entry.key,
              value: entry.value,
            );
          } catch (_) {}
        }
      }
    }

    if (!mounted) return;
    final reqHeaders =
        InteractiveWebViewScreen.sanitizeWebViewRequestHeaders(widget.headers);
    await controller.loadUrl(
      urlRequest: URLRequest(
        url: WebUri(widget.url),
        headers: reqHeaders.isEmpty ? null : reqHeaders,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    String? userAgent;
    for (final entry in widget.headers.entries) {
      if (entry.key.toLowerCase() == 'user-agent' &&
          entry.value.trim().isNotEmpty) {
        userAgent = entry.value.trim();
        break;
      }
    }

    return Stack(
      children: <Widget>[
        InAppWebView(
          gestureRecognizers: const <Factory<OneSequenceGestureRecognizer>>{
            Factory<EagerGestureRecognizer>(EagerGestureRecognizer.new),
          },
          initialSettings: InAppWebViewSettings(
            javaScriptEnabled: true,
            domStorageEnabled: true,
            databaseEnabled: true,
            thirdPartyCookiesEnabled: true,
            sharedCookiesEnabled: true,
            useHybridComposition: true,
            mixedContentMode: MixedContentMode.MIXED_CONTENT_COMPATIBILITY_MODE,
            userAgent: userAgent ?? widget.defaultUserAgent,
          ),
          onWebViewCreated: (controller) {
            _controller = controller;
            controller.addJavaScriptHandler(
              handlerName: 'back',
              callback: (_) {
                if (mounted) {
                  unawaited(Navigator.of(context).maybePop());
                }
                return true;
              },
            );
            if (!_initialLoadStarted) {
              _initialLoadStarted = true;
              unawaited(_seedCookiesAndLoad(controller));
            }
          },
          onLoadStart: (_, _) {
            if (mounted && _loadError != null) {
              setState(() => _loadError = null);
            }
          },
          onProgressChanged: (_, progress) {
            if (mounted) {
              setState(() => _progress = progress / 100.0);
            }
          },
          onReceivedError: (_, request, error) {
            if (request.isForMainFrame == true && mounted) {
              setState(() => _loadError = error.description);
            }
          },
        ),
        if (_progress > 0 && _progress < 1)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: LinearProgressIndicator(
              value: _progress,
              minHeight: 2,
              color: tokens.accent,
              backgroundColor: Colors.transparent,
            ),
          ),
        if (_loadError != null)
          Positioned.fill(
            child: ColoredBox(
              color: tokens.cardSurface,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        '网页加载失败：$_loadError',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: tokens.inkSecondary,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 12),
                      MinimalPill(
                        label: '重试',
                        selected: true,
                        onTap: _onReloadSignal,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
