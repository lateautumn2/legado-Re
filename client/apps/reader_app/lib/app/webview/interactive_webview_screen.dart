import 'dart:async';
import 'dart:convert';

import 'package:core_network/core_network.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reader_app/app/external_url_launcher.dart';

class InteractiveWebViewScreen extends StatefulWidget {
  const InteractiveWebViewScreen({
    super.key,
    required this.url,
    required this.title,
    this.headers = const <String, String>{},
    this.cookieStore,
    this.userAgentStore,
    this.defaultUserAgent = DioHttpClient.defaultUserAgent,
    this.initialHtml,
    this.customJsHandlers,
    this.shouldOverrideUrlLoading,
    this.showVerifyAction = true,
    this.onDownloadUrl,
    this.testWebViewBuilder,
  });

  final String url;
  final String title;
  final Map<String, String> headers;
  final CookieStorePort? cookieStore;
  final HostUserAgentStore? userAgentStore;
  final String defaultUserAgent;
  final String? initialHtml;
  final Map<String, FutureOr<dynamic> Function(List<dynamic>)>?
      customJsHandlers;
  final Future<bool> Function(String url)? shouldOverrideUrlLoading;
  final bool showVerifyAction;
  final ExternalUrlLauncher? onDownloadUrl;
  final Widget Function(
    BuildContext context,
    Future<void> Function(String url) onDownload,
  )? testWebViewBuilder;

  static const Set<String> _safeRequestHeaderNames = <String>{
    'referer',
    'accept-language',
    'authorization',
    'origin',
  };

  /// Keeps only safe top-level navigation request headers for Chromium `URLRequest`.
  /// Strips HTTP response headers (e.g. `cf-*`, `server`, `set-cookie`) and
  /// forbidden request headers that trigger `net::ERR_INVALID_ARGUMENT`.
  static Map<String, String> sanitizeWebViewRequestHeaders(
    Map<String, String> raw,
  ) {
    if (raw.isEmpty) {
      return const <String, String>{};
    }
    final sanitized = <String, String>{};
    for (final entry in raw.entries) {
      final key = entry.key.trim();
      final val = entry.value.trim();
      if (key.isEmpty ||
          val.isEmpty ||
          _hasHeaderControlChars(key) ||
          _hasHeaderControlChars(val)) {
        continue;
      }
      final lower = key.toLowerCase();
      if (_safeRequestHeaderNames.contains(lower) ||
          (lower.startsWith('x-') && !lower.startsWith('x-cache'))) {
        sanitized[key] = val;
      }
    }
    return sanitized;
  }

  static bool _hasHeaderControlChars(String s) =>
      s.contains('\r') || s.contains('\n') || s.contains('\u0000');

  /// Determines whether an interactive verification flow succeeded.
  ///
  /// When the user dismisses the screen (`markCompleted == false`), a stale
  /// `cf_clearance` cookie that was already present before opening the page
  /// must NOT be treated as a fresh verification pass.
  static bool resolveCompletionState({
    required bool markCompleted,
    required String? initialCfClearance,
    required String? currentCfClearance,
  }) {
    if (markCompleted) {
      return true;
    }
    final current = currentCfClearance?.trim();
    if (current == null || current.isEmpty) {
      return false;
    }
    final initial = initialCfClearance?.trim();
    return current != initial;
  }

  @override
  State<InteractiveWebViewScreen> createState() =>
      _InteractiveWebViewScreenState();
}

class _InteractiveWebViewScreenState extends State<InteractiveWebViewScreen> {
  InAppWebViewController? _controller;
  double _progress = 0.0;
  late String _currentUrl = DioHttpClient.normalizeUrlScheme(widget.url);
  late final String? _inlineHtml =
      _decodeInlineHtml(widget.url, widget.initialHtml);
  String? _initialCfClearance;
  bool _finishing = false;
  bool _initialLoadStarted = false;

  static String? _decodeInlineHtml(String url, String? initialHtml) {
    if (initialHtml != null && initialHtml.isNotEmpty) {
      return initialHtml;
    }
    final trimmed = url.trim();
    if (!trimmed.toLowerCase().startsWith('data:text/html')) {
      return null;
    }
    final comma = trimmed.indexOf(',');
    if (comma < 0) {
      return null;
    }
    final meta = trimmed.substring(5, comma).toLowerCase();
    final payload = trimmed.substring(comma + 1);
    if (meta.contains(';base64')) {
      try {
        final compact = payload.replaceAll(RegExp(r'\s+'), '');
        final normalized = base64.normalize(
          compact.replaceAll('-', '+').replaceAll('_', '/'),
        );
        return utf8.decode(base64Decode(normalized), allowMalformed: true);
      } catch (_) {
        return payload;
      }
    }
    try {
      return Uri.decodeComponent(payload);
    } catch (_) {
      return payload;
    }
  }

  Future<void> _seedCookiesAndLoad(InAppWebViewController controller) async {
    final inline = _inlineHtml;
    if (inline != null) {
      if (!mounted) {
        return;
      }
      final parsedBase = Uri.tryParse(DioHttpClient.normalizeUrlScheme(widget.url));
      final inlineBase =
          parsedBase != null &&
                  (parsedBase.scheme == 'http' || parsedBase.scheme == 'https') &&
                  parsedBase.host.isNotEmpty
              ? WebUri(parsedBase.toString())
              : WebUri('https://localhost/');
      await controller.loadData(
        data: inline,
        mimeType: 'text/html',
        encoding: 'utf-8',
        baseUrl: inlineBase,
      );
      return;
    }

    final targetUri = Uri.tryParse(_currentUrl);
    final cookieManager = CookieManager.instance();
    final initialCandidates = _syncUrlCandidates(<String>[_currentUrl, widget.url]);
    for (final candidate in initialCandidates) {
      try {
        for (final c in await cookieManager.getCookies(url: WebUri(candidate))) {
          final v = c.value?.toString().trim() ?? '';
          if (c.name == 'cf_clearance' && v.isNotEmpty) {
            _initialCfClearance = v;
            break;
          }
        }
      } catch (_) {}
      if (_initialCfClearance != null) {
        break;
      }
    }

    final store = widget.cookieStore;
    if (targetUri != null && store != null) {
      final stored = await store.loadCookies(targetUri);
      final storedCf = stored['cf_clearance']?.trim();
      if (_initialCfClearance == null &&
          storedCf != null &&
          storedCf.isNotEmpty) {
        _initialCfClearance = storedCf;
      }
      if (stored.isNotEmpty) {
        final webUri = WebUri(_currentUrl);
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
          if (existing[entry.key] == entry.value) {
            continue;
          }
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

    if (!mounted) {
      return;
    }

    final reqHeaders =
        InteractiveWebViewScreen.sanitizeWebViewRequestHeaders(widget.headers);
    await controller.loadUrl(
      urlRequest: URLRequest(
        url: WebUri(_currentUrl),
        headers: reqHeaders.isEmpty ? null : reqHeaders,
      ),
    );
  }

  static List<String> _syncUrlCandidates(Iterable<String> rawUrls) {
    final out = <String>{};
    for (final raw in rawUrls) {
      final normalized = DioHttpClient.normalizeUrlScheme(raw);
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

  Future<InteractiveBrowserResult> _collectState({
    required bool markCompleted,
  }) async {
    final controller = _controller;
    if (_inlineHtml != null) {
      if (!markCompleted) {
        return InteractiveBrowserResult(
          html: '',
          finalUrl: widget.url,
          userAgent: widget.defaultUserAgent,
          completed: false,
        );
      }
      var inlineResultHtml = '';
      var ua = widget.defaultUserAgent;
      if (controller != null) {
        try {
          inlineResultHtml =
              (await controller.getHtml().timeout(const Duration(seconds: 3))) ??
                  '';
        } catch (_) {}
        try {
          final rawUa = await controller
              .evaluateJavascript(source: 'navigator.userAgent')
              .timeout(const Duration(seconds: 3));
          if (rawUa is String && rawUa.trim().isNotEmpty) {
            ua = rawUa.trim();
          }
        } catch (_) {}
      }
      return InteractiveBrowserResult(
        html: inlineResultHtml,
        finalUrl: widget.url,
        userAgent: ua,
        completed: true,
      );
    }

    var finalUrl = _currentUrl;
    var html = '';
    var ua = widget.defaultUserAgent;
    var documentCookies = const <String, String>{};

    if (controller != null) {
      try {
        final uri = await controller.getUrl().timeout(const Duration(seconds: 3));
        if (uri != null && uri.toString().isNotEmpty) {
          finalUrl = uri.toString();
        }
      } catch (_) {}
      try {
        html = (await controller.getHtml().timeout(const Duration(seconds: 3))) ?? '';
      } catch (_) {}
      try {
        final rawUa = await controller
            .evaluateJavascript(source: 'navigator.userAgent')
            .timeout(const Duration(seconds: 3));
        if (rawUa is String && rawUa.trim().isNotEmpty) {
          ua = rawUa.trim();
        }
      } catch (_) {}
      try {
        final rawDocCookie = await controller
            .evaluateJavascript(source: 'document.cookie')
            .timeout(const Duration(seconds: 3));
        if (rawDocCookie is String && rawDocCookie.trim().isNotEmpty) {
          final parsedDoc = <String, String>{};
          for (final part in rawDocCookie.split(';')) {
            final eq = part.indexOf('=');
            if (eq > 0) {
              final k = part.substring(0, eq).trim();
              final v = part.substring(eq + 1).trim();
              if (k.isNotEmpty) {
                parsedDoc[k] = v;
              }
            }
          }
          documentCookies = parsedDoc;
        }
      } catch (_) {}
    }

    final collectedCookies = <String, String>{...documentCookies};
    final cookieManager = CookieManager.instance();
    try {
      await cookieManager
          .flush()
          .timeout(const Duration(milliseconds: 150), onTimeout: () {});
    } catch (_) {}

    final urlsToSync = _syncUrlCandidates(<String>[_currentUrl, finalUrl, widget.url]);
    final byHostToSave = <String, Map<String, String>>{};
    final schemeByHost = <String, String>{};
    String? primaryScheme;

    for (final normalized in urlsToSync) {
      final parsed = Uri.tryParse(normalized);
      if (parsed == null || !parsed.hasScheme || parsed.host.isEmpty) {
        continue;
      }
      primaryScheme ??= parsed.scheme;
      final hostLower = parsed.host.toLowerCase();
      schemeByHost[hostLower] ??= parsed.scheme;
      try {
        final cookies = await cookieManager.getCookies(url: WebUri(normalized));
        final hostMap = byHostToSave.putIfAbsent(
          hostLower,
          () => <String, String>{},
        );
        for (final c in cookies) {
          final value = c.value?.toString() ?? '';
          if (c.name.isEmpty || value.isEmpty) {
            continue;
          }
          hostMap[c.name] = value;
          collectedCookies[c.name] = value;
          final cDomain = (c.domain ?? '')
              .trim()
              .toLowerCase()
              .replaceFirst(RegExp(r'^\.+'), '');
          if (cDomain.isNotEmpty &&
              cDomain != hostLower &&
              !HostUserAgentStore.isPublicSuffix(cDomain) &&
              hostLower.endsWith('.$cDomain')) {
            schemeByHost[cDomain] ??= parsed.scheme;
            byHostToSave.putIfAbsent(
              cDomain,
              () => <String, String>{},
            )[c.name] = value;
          }
        }
      } catch (_) {}
    }

    if (documentCookies.isNotEmpty) {
      final primaryParsed = Uri.tryParse(DioHttpClient.normalizeUrlScheme(finalUrl)) ??
          Uri.tryParse(DioHttpClient.normalizeUrlScheme(_currentUrl));
      if (primaryParsed != null && primaryParsed.host.isNotEmpty) {
        final hostMap = byHostToSave.putIfAbsent(
          primaryParsed.host.toLowerCase(),
          () => <String, String>{},
        );
        for (final entry in documentCookies.entries) {
          hostMap.putIfAbsent(entry.key, () => entry.value);
        }
      }
    }

    for (final entry in byHostToSave.entries) {
      if (entry.value.isNotEmpty) {
        await widget.cookieStore?.saveCookies(
          Uri(
            scheme: schemeByHost[entry.key] ?? primaryScheme ?? 'https',
            host: entry.key,
          ),
          entry.value,
        );
      }
    }

    final resolvedCompleted = InteractiveWebViewScreen.resolveCompletionState(
      markCompleted: markCompleted,
      initialCfClearance: _initialCfClearance,
      currentCfClearance: collectedCookies['cf_clearance'],
    );

    for (final normalized in urlsToSync) {
      final parsed = Uri.tryParse(normalized);
      if (parsed == null || !parsed.hasScheme || parsed.host.isEmpty) {
        continue;
      }
      if (resolvedCompleted) {
        widget.userAgentStore?.markVerified(parsed, ua);
      } else {
        widget.userAgentStore?.setForUri(parsed, ua);
      }
    }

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
    InteractiveBrowserResult result;
    try {
      result = await _collectState(markCompleted: markCompleted);
    } catch (_) {
      result = InteractiveBrowserResult(
        finalUrl: _currentUrl,
        userAgent: widget.defaultUserAgent,
        completed: markCompleted,
      );
    }
    if (mounted) {
      Navigator.of(context).pop(result);
    } else {
      _finishing = false;
    }
  }

  Future<void> _handleDownloadRequest(String url) async {
    final cleanUrl = url.trim();
    if (cleanUrl.isEmpty) {
      return;
    }
    final launcher = widget.onDownloadUrl ?? launchExternalUrl;
    final launched = await launcher(cleanUrl);
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text(launched ? '已在外部浏览器中打开下载链接' : '无法拉起外部下载器，请复制链接到浏览器下载'),
      ),
    );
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
                _inlineHtml != null ? '应用内配置页面' : _currentUrl,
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
            if (widget.showVerifyAction)
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: MinimalPill(
                  label: _inlineHtml != null ? '保存设置' : '完成验证',
                  icon: _inlineHtml != null
                      ? Icons.check_rounded
                      : Icons.verified_user_outlined,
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
        body: widget.testWebViewBuilder != null
            ? widget.testWebViewBuilder!(context, _handleDownloadRequest)
            : InAppWebView(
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
            useOnDownloadStart: true,
            userAgent: widget.defaultUserAgent,
          ),
          onWebViewCreated: (controller) {
            _controller = controller;
            controller.addJavaScriptHandler(
              handlerName: 'back',
              callback: (_) {
                unawaited(_finish(markCompleted: _inlineHtml != null));
                return true;
              },
            );
            final customHandlers = widget.customJsHandlers;
            if (customHandlers != null) {
              for (final entry in customHandlers.entries) {
                controller.addJavaScriptHandler(
                  handlerName: entry.key,
                  callback: entry.value,
                );
              }
            }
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
          onDownloadStarting: (controller, downloadStartRequest) {
            unawaited(
              _handleDownloadRequest(downloadStartRequest.url.toString()),
            );
            return null;
          },
        ),
      ),
    );
  }
}
