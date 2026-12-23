import 'dart:async';

import 'package:core_network/core_network.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

/// Short-lived handoff storing real verified HTML returned by a visible
/// `InteractiveWebViewScreen` so the immediately following retry (and a
/// back-to-back `getBookInfo` + `getChapterList` pair on the same URL) can
/// reuse that exact page instead of re-fetching it through a background
/// WebView (which Cloudflare can re-challenge on iOS).
class VerifiedPageHandoff {
  VerifiedPageHandoff({
    this.ttl = const Duration(seconds: 90),
    this.reuseWindow = const Duration(seconds: 10),
  });

  final Duration ttl;
  final Duration reuseWindow;
  _VerifiedSnapshot? _pending;
  DateTime? _firstConsumedAt;

  void record({
    required String requestedUrl,
    required String finalUrl,
    required String html,
    Map<String, String> cookies = const <String, String>{},
    String? userAgent,
    DateTime? now,
  }) {
    if (html.trim().isEmpty) {
      return;
    }
    _firstConsumedAt = null;
    _pending = _VerifiedSnapshot(
      requestedUrl: DioHttpClient.normalizeUrlScheme(requestedUrl),
      finalUrl: DioHttpClient.normalizeUrlScheme(finalUrl),
      html: html,
      cookies: Map<String, String>.unmodifiable(cookies),
      userAgent: userAgent,
      storedAt: now ?? DateTime.now(),
    );
  }

  /// Returns the verified snapshot when [url] matches either the exact
  /// requested/final URL or the same `(path, query)` on a mirror redirect.
  /// After the first consume, the same snapshot remains reusable for
  /// [reuseWindow] so `getBookInfo` and `getChapterList` on an identical URL
  /// share it without triggering a duplicate background fetch.
  WebViewFetchResult? consume(String url, {DateTime? now}) {
    final snap = _pending;
    if (snap == null) {
      return null;
    }
    final current = now ?? DateTime.now();
    if (current.difference(snap.storedAt) > ttl) {
      clear();
      return null;
    }
    final consumedAt = _firstConsumedAt;
    if (consumedAt != null && current.difference(consumedAt) > reuseWindow) {
      clear();
      return null;
    }
    final normalized = DioHttpClient.normalizeUrlScheme(url);
    var matched = normalized == snap.requestedUrl || normalized == snap.finalUrl;
    if (!matched) {
      final reqUri = Uri.tryParse(normalized);
      final snapReqUri = Uri.tryParse(snap.requestedUrl);
      final snapFinalUri = Uri.tryParse(snap.finalUrl);
      if (reqUri != null && reqUri.hasScheme && reqUri.host.isNotEmpty) {
        final reqKey = pathQueryKey(reqUri);
        matched = (snapReqUri != null && pathQueryKey(snapReqUri) == reqKey) ||
            (snapFinalUri != null && pathQueryKey(snapFinalUri) == reqKey);
      }
    }
    if (!matched) {
      return null;
    }
    _firstConsumedAt ??= current;
    if (reuseWindow <= Duration.zero) {
      _pending = null;
      _firstConsumedAt = null;
    }
    return WebViewFetchResult(
      html: snap.html,
      finalUrl: snap.finalUrl.isNotEmpty ? snap.finalUrl : normalized,
      cookies: snap.cookies,
      userAgent: snap.userAgent,
    );
  }

  static String pathQueryKey(Uri uri) {
    var path = uri.path.isEmpty ? '/' : uri.path;
    if (path.length > 1 && path.endsWith('/')) {
      path = path.substring(0, path.length - 1);
    }
    return uri.hasQuery ? '$path?${uri.query}' : path;
  }

  void clear() {
    _pending = null;
    _firstConsumedAt = null;
  }
}

/// Remembers same-path mirror host redirects (e.g. `old.example/book/1` ->
/// `new.example/book/1`) so subsequent background WebView fetches skip the
/// dead mirror 302 hop and connect directly to the live host that holds the
/// active `cf_clearance` session.
class MirrorRedirectCache {
  MirrorRedirectCache({
    this.ttl = const Duration(hours: 6),
  });

  final Duration ttl;
  final Map<String, ({String scheme, String host, DateTime updatedAt})>
      _mappings =
      <String, ({String scheme, String host, DateTime updatedAt})>{};

  static bool _isIgnoredHost(String host) =>
      host.isEmpty ||
      host == 'cloudflare.com' ||
      host.endsWith('.cloudflare.com') ||
      host == 'about:blank';

  /// Records `originHost -> finalHost` when both URLs are HTTP(S) with
  /// different non-Cloudflare hosts and the same normalized path.
  bool record(String requestedUrl, String finalUrl, {DateTime? now}) {
    final reqUri = Uri.tryParse(DioHttpClient.normalizeUrlScheme(requestedUrl));
    final finalUri = Uri.tryParse(DioHttpClient.normalizeUrlScheme(finalUrl));
    if (reqUri == null ||
        finalUri == null ||
        (reqUri.scheme != 'http' && reqUri.scheme != 'https') ||
        (finalUri.scheme != 'http' && finalUri.scheme != 'https')) {
      return false;
    }
    final reqHost = WebViewCookieSync.normalizeDomain(reqUri.host);
    final finalHost = WebViewCookieSync.normalizeDomain(finalUri.host);
    if (_isIgnoredHost(reqHost) ||
        _isIgnoredHost(finalHost) ||
        reqHost == finalHost) {
      return false;
    }
    if (VerifiedPageHandoff.pathQueryKey(reqUri) !=
        VerifiedPageHandoff.pathQueryKey(finalUri)) {
      return false;
    }
    final ts = now ?? DateTime.now();
    _mappings[reqHost] = (
      scheme: finalUri.scheme.toLowerCase(),
      host: finalHost,
      updatedAt: ts,
    );
    return true;
  }

  /// Rewrites [url] to the learned live mirror host when a fresh mapping
  /// exists; otherwise returns `null`.
  String? rewrite(String url, {DateTime? now}) {
    final uri = Uri.tryParse(DioHttpClient.normalizeUrlScheme(url));
    if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
      return null;
    }
    final reqHost = WebViewCookieSync.normalizeDomain(uri.host);
    final entry = _mappings[reqHost];
    if (entry == null) {
      return null;
    }
    if ((now ?? DateTime.now()).difference(entry.updatedAt) > ttl) {
      _mappings.remove(reqHost);
      return null;
    }
    return uri.replace(scheme: entry.scheme, host: entry.host).toString();
  }

  /// Returns origin hosts known to redirect to any host in [urls].
  List<String> aliasesFor(Iterable<String> urls) {
    final targets = <String>{};
    for (final raw in urls) {
      final parsed = Uri.tryParse(DioHttpClient.normalizeUrlScheme(raw));
      if (parsed == null || parsed.host.isEmpty) continue;
      targets.add(WebViewCookieSync.normalizeDomain(parsed.host));
    }
    if (targets.isEmpty) return const <String>[];
    final out = <String>[];
    _mappings.forEach((originHost, entry) {
      if (targets.contains(entry.host)) {
        out.add('${entry.scheme}://$originHost');
      }
    });
    return out;
  }

  void clearForOrigin(String url) {
    final uri = Uri.tryParse(DioHttpClient.normalizeUrlScheme(url));
    if (uri == null || uri.host.isEmpty) return;
    _mappings.remove(WebViewCookieSync.normalizeDomain(uri.host));
  }

  void clearAll() => _mappings.clear();
}

class _VerifiedSnapshot {
  const _VerifiedSnapshot({
    required this.requestedUrl,
    required this.finalUrl,
    required this.html,
    required this.cookies,
    required this.userAgent,
    required this.storedAt,
  });

  final String requestedUrl;
  final String finalUrl;
  final String html;
  final Map<String, String> cookies;
  final String? userAgent;
  final DateTime storedAt;
}

/// Short per-host cooldown circuit breaker preventing back-to-back CPU-heavy
/// `HeadlessInAppWebView` loops when Cloudflare returns a challenge page.
/// Clearing a verified target host also clears any mirror/source host whose
/// cached `finalUrl` redirected to that target host.
class HeadlessChallengeCooldown {
  HeadlessChallengeCooldown({
    this.duration = const Duration(seconds: 8),
  });

  final Duration duration;
  final Map<String, ({DateTime until, WebViewFetchResult result})> _entries =
      <String, ({DateTime until, WebViewFetchResult result})>{};

  void record(
    Iterable<String> urls,
    WebViewFetchResult result, {
    DateTime? now,
  }) {
    final until = (now ?? DateTime.now()).add(duration);
    for (final raw in urls) {
      final parsed = Uri.tryParse(DioHttpClient.normalizeUrlScheme(raw));
      if (parsed == null || parsed.host.isEmpty) continue;
      _entries[WebViewCookieSync.normalizeDomain(parsed.host)] = (
        until: until,
        result: result,
      );
    }
  }

  WebViewFetchResult? check(String url, {DateTime? now}) {
    final parsed = Uri.tryParse(DioHttpClient.normalizeUrlScheme(url));
    if (parsed == null || parsed.host.isEmpty) return null;
    final host = WebViewCookieSync.normalizeDomain(parsed.host);
    final entry = _entries[host];
    if (entry == null) return null;
    if ((now ?? DateTime.now()).isAfter(entry.until)) {
      _entries.remove(host);
      return null;
    }
    return entry.result;
  }

  void clearForUrls(Iterable<String> urls) {
    final targetHosts = <String>{};
    for (final raw in urls) {
      final parsed = Uri.tryParse(DioHttpClient.normalizeUrlScheme(raw));
      if (parsed == null || parsed.host.isEmpty) continue;
      final host = WebViewCookieSync.normalizeDomain(parsed.host);
      targetHosts.add(host);
      final reg = HostUserAgentStore.registrableDomain(host);
      if (reg != null) {
        targetHosts.add(reg);
      }
    }
    if (targetHosts.isEmpty) return;
    _entries.removeWhere((key, entry) {
      if (targetHosts.contains(key)) return true;
      final finalParsed = Uri.tryParse(
        DioHttpClient.normalizeUrlScheme(entry.result.finalUrl),
      );
      if (finalParsed != null && finalParsed.host.isNotEmpty) {
        final finalHost = WebViewCookieSync.normalizeDomain(finalParsed.host);
        if (targetHosts.contains(finalHost)) return true;
        final finalReg = HostUserAgentStore.registrableDomain(finalHost);
        if (finalReg != null && targetHosts.contains(finalReg)) return true;
      }
      return false;
    });
  }

  void clearAll() => _entries.clear();
}

/// Shared cookie & User-Agent synchronization helpers for both
/// `InteractiveWebViewScreen` and `FlutterInAppWebViewBridge`.
///
/// Specifically addresses iOS `WKHTTPCookieStore` quirks where:
/// - `CookieManager.flush()` is a no-op;
/// - `getCookies(url:)` can miss `HttpOnly` / `.domain.com` `cf_clearance`;
/// - Calling `setCookie(name: 'cf_clearance', ...)` without native attributes
///   creates a duplicate host-only/non-Secure cookie that breaks CF validation.
class WebViewCookieSync {
  const WebViewCookieSync._();

  static bool get isApplePlatform =>
      defaultTargetPlatform == TargetPlatform.iOS ||
      defaultTargetPlatform == TargetPlatform.macOS;

  /// On iOS/macOS, never force the Android Chrome fallback UA onto `WKWebView`,
  /// as Cloudflare flags UA-vs-WebKit fingerprint mismatches.
  static String? resolveWebViewUserAgent(String? candidate) {
    final trimmed = candidate?.trim() ?? '';
    if (trimmed.isEmpty) {
      return null;
    }
    if (isApplePlatform && trimmed == DioHttpClient.defaultUserAgent) {
      return null;
    }
    return trimmed;
  }

  static String normalizeDomain(String raw) =>
      raw.trim().toLowerCase().replaceFirst(RegExp(r'^\.+'), '');

  /// Expands raw URLs into normalized URLs covering exact path, origin with
  /// and without trailing slash, and registrable parent domain.
  static List<String> expandUrlsForCookies(Iterable<String> rawUrls) {
    final out = <String>{};
    for (final raw in rawUrls) {
      final normalized = DioHttpClient.normalizeUrlScheme(raw);
      final parsed = Uri.tryParse(normalized);
      if (parsed == null || !parsed.hasScheme || parsed.host.isEmpty) {
        continue;
      }
      out.add(normalized);
      out.add('${parsed.scheme}://${parsed.host}');
      out.add('${parsed.scheme}://${parsed.host}/');
      final host = parsed.host.toLowerCase();
      final reg = HostUserAgentStore.registrableDomain(host);
      if (reg != null && reg != host) {
        out.add('${parsed.scheme}://$reg');
        out.add('${parsed.scheme}://$reg/');
      }
    }
    return out.toList(growable: false);
  }

  /// Returns `true` when a cookie with [rawCookieDomain] applies to [rawHost].
  static bool cookieDomainMatchesHost(String? rawCookieDomain, String rawHost) {
    final host = normalizeDomain(rawHost);
    if (host.isEmpty) {
      return false;
    }
    final domain = normalizeDomain(rawCookieDomain ?? '');
    if (domain.isEmpty) {
      return false;
    }
    if (domain == host) {
      return true;
    }
    if (HostUserAgentStore.isPublicSuffix(domain)) {
      return false;
    }
    return host.endsWith('.$domain');
  }

  /// Matches cookies from [allCookies] against the hosts present in [urls] and
  /// returns both the merged flat cookie map and per-domain cookie maps.
  static ({
    Map<String, String> merged,
    Map<String, Map<String, String>> byHost,
    Map<String, String> schemeByHost,
  }) matchCookiesForUrls({
    required Iterable<Cookie> allCookies,
    required Iterable<String> urls,
  }) {
    final hosts = <String>{};
    final schemeByHost = <String, String>{};
    String? primaryScheme;
    for (final raw in urls) {
      final parsed = Uri.tryParse(DioHttpClient.normalizeUrlScheme(raw));
      if (parsed == null || !parsed.hasScheme || parsed.host.isEmpty) {
        continue;
      }
      final h = normalizeDomain(parsed.host);
      hosts.add(h);
      schemeByHost[h] ??= parsed.scheme;
      primaryScheme ??= parsed.scheme;
    }

    final merged = <String, String>{};
    final byHost = <String, Map<String, String>>{};
    for (final c in allCookies) {
      final value = c.value?.toString() ?? '';
      if (c.name.isEmpty || value.isEmpty) {
        continue;
      }
      final cDomain = normalizeDomain(c.domain ?? '');
      for (final host in hosts) {
        if (!cookieDomainMatchesHost(cDomain, host)) {
          continue;
        }
        final hostScheme = schemeByHost[host] ?? primaryScheme ?? 'https';
        byHost.putIfAbsent(host, () => <String, String>{})[c.name] = value;
        merged[c.name] = value;
        if (cDomain.isNotEmpty &&
            cDomain != host &&
            !HostUserAgentStore.isPublicSuffix(cDomain) &&
            host.endsWith('.$cDomain')) {
          schemeByHost[cDomain] ??= hostScheme;
          byHost.putIfAbsent(cDomain, () => <String, String>{})[c.name] = value;
        }
      }
    }
    return (merged: merged, byHost: byHost, schemeByHost: schemeByHost);
  }

  /// Collects all native cookies matching [urls] via both `getCookies(url:)`
  /// and `getAllCookies()` (crucial for iOS `WKHTTPCookieStore` `HttpOnly`
  /// cookies such as `cf_clearance`).
  static Future<({
    Map<String, String> merged,
    Map<String, Map<String, String>> byHost,
    Map<String, String> schemeByHost,
  })> collectCookiesFromManager({
    required CookieManager manager,
    required Iterable<String> urls,
  }) async {
    final expanded = expandUrlsForCookies(urls);
    final merged = <String, String>{};
    final byHost = <String, Map<String, String>>{};
    final schemeByHost = <String, String>{};
    String? primaryScheme;

    // On iOS/macOS, `CookieManager.flush()` is a no-op and `getCookies(url:)`
    // internally calls `WKHTTPCookieStore.getAllCookies()` on every invocation.
    // Query `getAllCookies()` once directly to avoid 6-12x redundant IPC calls.
    var usedAllCookies = false;
    var allCookiesCount = 0;
    var allMatchedCf = false;
    var urlMatchedCf = false;
    var appleFastPathSucceeded = false;

    if (isApplePlatform) {
      usedAllCookies = true;
      try {
        final all = await manager
            .getAllCookies()
            .timeout(const Duration(seconds: 2));
        allCookiesCount = all.length;
        final matched = matchCookiesForUrls(allCookies: all, urls: expanded);
        allMatchedCf = (matched.merged['cf_clearance']?.isNotEmpty ?? false);
        merged.addAll(matched.merged);
        byHost.addAll(matched.byHost);
        schemeByHost.addAll(matched.schemeByHost);
        appleFastPathSucceeded = true;
      } catch (_) {
        // Fall back to URL-scoped queries if `getAllCookies()` fails.
      }
    }

    if (!appleFastPathSucceeded) {
      try {
        await manager
            .flush()
            .timeout(const Duration(milliseconds: 150), onTimeout: () {});
      } catch (_) {}

      for (final normalized in expanded) {
        final parsed = Uri.tryParse(normalized);
        if (parsed == null || !parsed.hasScheme || parsed.host.isEmpty) {
          continue;
        }
        primaryScheme ??= parsed.scheme;
        final hostLower = normalizeDomain(parsed.host);
        schemeByHost[hostLower] ??= parsed.scheme;
        try {
          final cookies = await manager
              .getCookies(url: WebUri(normalized))
              .timeout(const Duration(seconds: 2));
          final hostMap = byHost.putIfAbsent(hostLower, () => <String, String>{});
          for (final c in cookies) {
            final val = c.value?.toString() ?? '';
            if (c.name.isEmpty || val.isEmpty) {
              continue;
            }
            hostMap[c.name] = val;
            merged[c.name] = val;
            final cDomain = normalizeDomain(c.domain ?? '');
            if (cDomain.isNotEmpty &&
                cDomain != hostLower &&
                !HostUserAgentStore.isPublicSuffix(cDomain) &&
                hostLower.endsWith('.$cDomain')) {
              schemeByHost[cDomain] ??= parsed.scheme;
              byHost.putIfAbsent(cDomain, () => <String, String>{})[c.name] = val;
            }
          }
        } catch (_) {}
      }

      urlMatchedCf = (merged['cf_clearance']?.isNotEmpty ?? false);
      if (isApplePlatform || !urlMatchedCf) {
        usedAllCookies = true;
        try {
          final all = await manager
              .getAllCookies()
              .timeout(const Duration(seconds: 2));
          allCookiesCount = all.length;
          final matched = matchCookiesForUrls(allCookies: all, urls: expanded);
          allMatchedCf = (matched.merged['cf_clearance']?.isNotEmpty ?? false);
          for (final entry in matched.merged.entries) {
            merged.putIfAbsent(entry.key, () => entry.value);
          }
          for (final hostEntry in matched.byHost.entries) {
            final target =
                byHost.putIfAbsent(hostEntry.key, () => <String, String>{});
            schemeByHost[hostEntry.key] ??=
                matched.schemeByHost[hostEntry.key] ?? primaryScheme ?? 'https';
            for (final kv in hostEntry.value.entries) {
              target.putIfAbsent(kv.key, () => kv.value);
            }
          }
        } catch (_) {}
      }
    }

    CloudflareDiagnostics.instance.record('cookie_collect', <String, Object?>{
      'hosts': byHost.keys.join(','),
      'count': merged.length,
      'urlCf': urlMatchedCf,
      'allApi': usedAllCookies,
      'allTotal': allCookiesCount,
      'allCf': allMatchedCf,
    });

    return (merged: merged, byHost: byHost, schemeByHost: schemeByHost);
  }

  static bool isCloudflareManagedCookie(String name) {
    final lower = name.trim().toLowerCase();
    return lower == 'cf_clearance' ||
        lower == '__cf_bm' ||
        lower == '__cflb' ||
        lower == '_cfuvid' ||
        lower.startsWith('cf_chl_');
  }

  /// Determines whether a flat SQLite cookie entry should be skipped when
  /// seeding into the native WebView cookie store.
  ///
  /// On Apple platforms, `WKHTTPCookieStore` natively persists cookies across
  /// every `WKWebView` instance with full `Domain`/`Path`/`HttpOnly`/`SameSite`
  /// attributes, so we never seed Cloudflare cookies or overwrite existing ones.
  static bool shouldSkipSeedingCookie({
    required String name,
    required String value,
    required Map<String, String> existing,
    required bool isApple,
  }) {
    if (name.isEmpty || value.isEmpty) {
      return true;
    }
    if (existing[name] == value) {
      return true;
    }
    final isCf = isCloudflareManagedCookie(name);
    if (isApple) {
      if (isCf) {
        return true;
      }
      if (existing[name]?.isNotEmpty ?? false) {
        return true;
      }
    } else if (isCf && (existing[name]?.isNotEmpty ?? false)) {
      return true;
    }
    return false;
  }

  /// Returns `true` when every non-empty cookie in [stored] would be skipped
  /// unconditionally on [isApple] without needing to query the native cookie jar.
  static bool canSkipSeedingEntirely({
    required Map<String, String> stored,
    required bool isApple,
  }) {
    if (stored.isEmpty) {
      return true;
    }
    if (!isApple) {
      return false;
    }
    for (final entry in stored.entries) {
      if (entry.key.isNotEmpty &&
          entry.value.isNotEmpty &&
          !isCloudflareManagedCookie(entry.key)) {
        return false;
      }
    }
    return true;
  }

  /// Seeds cookies from [cookieStore] into [manager] safely for [url] without
  /// overwriting native Cloudflare or Apple `WKHTTPCookieStore` cookies.
  static Future<({int seeded, int skipped})> seedCookiesForUrl({
    required CookieStorePort? cookieStore,
    required CookieManager manager,
    required String url,
  }) async {
    if (cookieStore == null || url.isEmpty) {
      return (seeded: 0, skipped: 0);
    }
    final parsed = Uri.tryParse(DioHttpClient.normalizeUrlScheme(url));
    if (parsed == null || !parsed.hasScheme || parsed.host.isEmpty) {
      return (seeded: 0, skipped: 0);
    }
    final stored = await cookieStore.loadCookies(parsed);
    if (stored.isEmpty) {
      return (seeded: 0, skipped: 0);
    }
    if (canSkipSeedingEntirely(stored: stored, isApple: isApplePlatform)) {
      return (seeded: 0, skipped: stored.length);
    }

    final existingSnapshot = await collectCookiesFromManager(
      manager: manager,
      urls: <String>[parsed.toString()],
    );
    final existing = existingSnapshot.merged;
    final webUri = WebUri('${parsed.scheme}://${parsed.host}/');
    final isSecure = parsed.scheme.toLowerCase() == 'https';
    var seeded = 0;
    var skipped = 0;

    for (final entry in stored.entries) {
      final name = entry.key;
      final value = entry.value;
      if (shouldSkipSeedingCookie(
        name: name,
        value: value,
        existing: existing,
        isApple: isApplePlatform,
      )) {
        skipped++;
        continue;
      }
      try {
        await manager.setCookie(
          url: webUri,
          name: name,
          value: value,
          path: '/',
          isSecure: isSecure,
        );
        seeded++;
      } catch (_) {
        skipped++;
      }
    }
    return (seeded: seeded, skipped: skipped);
  }
}
