import 'dart:async';
import 'dart:convert';
import 'dart:io' show HttpDate;

import 'package:charset/charset.dart';
import 'package:core_network/src/http_client_port.dart';
import 'package:core_network/src/source_request_deadline.dart';
import 'package:core_network/src/webview_bridge_port.dart';
import 'package:dio/dio.dart';

class DioHttpClient implements HttpClientPort, CharsetDecoderPort {
  DioHttpClient({
    Dio? dio,
    CookieStorePort? cookieStore,
    HostUserAgentStore? userAgentStore,
  }) : _dio =
           dio ??
           Dio(
             BaseOptions(
               responseType: ResponseType.bytes,
               connectTimeout: const Duration(seconds: 15),
               sendTimeout: const Duration(seconds: 15),
               receiveTimeout: const Duration(seconds: 15),
               followRedirects: true,
               maxRedirects: 5,
               validateStatus: (status) => status != null && status < 600,
             ),
           ),
       _allowCoalescing = dio == null,
       _cookieStore = cookieStore,
       _userAgentStore = userAgentStore;

  static const String defaultUserAgent =
      'Mozilla/5.0 (Linux; Android 14; Mobile) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Mobile Safari/537.36';

  final Dio _dio;
  final bool _allowCoalescing;
  final _inFlightReads = <String, Future<NetworkResponse>>{};
  final CookieStorePort? _cookieStore;
  final HostUserAgentStore? _userAgentStore;

  void close({bool force = false}) {
    _dio.close(force: force);
  }

  static String normalizeUrlScheme(String rawUrl) {
    final trimmed = rawUrl.trim();
    if (trimmed.startsWith('http2://')) {
      return 'https://${trimmed.substring(8)}';
    }
    if (trimmed.startsWith('https2://')) {
      return 'https://${trimmed.substring(9)}';
    }
    return trimmed;
  }

  static Map<String, String> _parseCookieHeader(String raw) {
    final map = <String, String>{};
    for (final part in raw.split(';')) {
      final eq = part.indexOf('=');
      if (eq > 0) {
        final name = part.substring(0, eq).trim();
        final value = part.substring(eq + 1).trim();
        if (name.isNotEmpty) {
          map[name] = value;
        }
      }
    }
    return map;
  }

  @override
  Future<NetworkResponse> send(NetworkRequest request) async {
    final normalizedUrl = normalizeUrlScheme(request.url);
    final uri = Uri.parse(normalizedUrl);
    final verifiedUa = _userAgentStore?.getForUri(uri);
    final mergedHeaders = <String, String>{...request.headers};

    if (verifiedUa != null && verifiedUa.isNotEmpty) {
      mergedHeaders.removeWhere((k, _) => k.toLowerCase() == 'user-agent');
      mergedHeaders['User-Agent'] = verifiedUa;
    } else if (!mergedHeaders.keys.any(
      (k) => k.toLowerCase() == 'user-agent',
    )) {
      mergedHeaders['User-Agent'] = defaultUserAgent;
    }

    final cookieStore = _cookieStore;
    if (cookieStore != null) {
      final stored = await cookieStore.loadCookies(uri);
      if (stored.isNotEmpty) {
        final explicit = <String, String>{};
        final existingCookieKeys = mergedHeaders.keys
            .where((k) => k.toLowerCase() == 'cookie')
            .toList(growable: false);
        for (final key in existingCookieKeys) {
          explicit.addAll(_parseCookieHeader(mergedHeaders[key] ?? ''));
          mergedHeaders.remove(key);
        }
        final combined = <String, String>{...explicit, ...stored};
        mergedHeaders['Cookie'] = combined.entries
            .map((entry) => '${entry.key}=${entry.value}')
            .join('; ');
      }
    }

    final methodUpper = request.method.toUpperCase();
    final hasBody = methodUpper != 'GET' && methodUpper != 'HEAD';
    final hasContentType = mergedHeaders.keys.any(
      (k) => k.toLowerCase() == 'content-type',
    );
    if (!hasContentType && request.body is String && hasBody) {
      final bodyText = (request.body as String).trim();
      mergedHeaders['Content-Type'] =
          bodyText.startsWith('{') || bodyText.startsWith('[')
          ? Headers.jsonContentType
          : Headers.formUrlEncodedContentType;
    }

    SourceRequestDeadline.check();
    final scope = request.coalescingScope;
    if (_allowCoalescing &&
        scope != null &&
        (methodUpper == 'GET' || methodUpper == 'HEAD') &&
        request.body == null &&
        !request.useWebView) {
      // Cookie and verified UA are already resolved. Never reuse across
      // different source configs or credential snapshots.
      final headerKeys = mergedHeaders.keys.toList()..sort();
      final key = jsonEncode([
        scope,
        normalizedUrl,
        methodUpper,
        request.charset,
        request.followRedirects,
        request.timeout.inMicroseconds,
        for (final name in headerKeys) [name, mergedHeaders[name]],
      ]);
      final existing = _inFlightReads[key];
      if (existing != null) return existing;
      final pending =
          _sendResolved(
            request,
            uri,
            normalizedUrl,
            methodUpper,
            mergedHeaders,
            shared: true,
          ).whenComplete(() {
            _inFlightReads.remove(key);
          });
      _inFlightReads[key] = pending;
      return pending;
    }
    return _sendResolved(
      request,
      uri,
      normalizedUrl,
      methodUpper,
      mergedHeaders,
    );
  }

  Future<NetworkResponse> _sendResolved(
    NetworkRequest request,
    Uri uri,
    String normalizedUrl,
    String methodUpper,
    Map<String, String> mergedHeaders, {
    bool shared = false,
  }) async {
    final hasBody = methodUpper != 'GET' && methodUpper != 'HEAD';
    final cookieStore = _cookieStore;
    final bounded =
        SourceRequestDeadline.isActive || request.coalescingScope != null;
    // A shared read can have callers with independent operation deadlines.
    // Keep its own hard limit rather than give the first caller ownership.
    final timeout = shared
        ? request.timeout
        : SourceRequestDeadline.limitTransportTimeout(request.timeout)!;
    final cancelToken = bounded ? CancelToken() : null;
    var timedOut = false;
    final timer = cancelToken == null
        ? null
        : Timer(timeout, () {
            timedOut = true;
            cancelToken.cancel('Source HTTP request timed out');
          });
    late final Response<List<int>> response;
    try {
      SourceTransportMetrics.recordHttp();
      response = await _dio.request<List<int>>(
        normalizedUrl,
        data: hasBody ? request.body : null,
        cancelToken: cancelToken,
        options: Options(
          method: methodUpper,
          headers: mergedHeaders,
          responseType: ResponseType.bytes,
          followRedirects: request.followRedirects,
          maxRedirects: 5,
          connectTimeout: timeout,
          sendTimeout: timeout,
          receiveTimeout: timeout,
          validateStatus: (status) => status != null && status < 600,
        ),
      );
    } on DioException {
      if (timedOut) {
        throw TimeoutException('Source HTTP request timed out', timeout);
      }
      rethrow;
    } finally {
      timer?.cancel();
    }

    final responseHeaders = <String, String>{};
    final rawHeadersMap = <String, List<String>>{};
    response.headers.forEach((name, values) {
      if (values.isNotEmpty) {
        final lowerName = name.toLowerCase();
        responseHeaders[lowerName] = values.join(', ');
        rawHeadersMap[lowerName] = List<String>.unmodifiable(values);
      }
    });

    if (cookieStore != null) {
      final setCookieValues = response.headers['set-cookie'];
      if (setCookieValues != null && setCookieValues.isNotEmpty) {
        await _saveSetCookies(
          cookieStore: cookieStore,
          requestUri: uri,
          finalUri: response.realUri,
          rawHeaders: setCookieValues,
        );
      }
    }

    final headerCharset = _extractCharsetFromContentType(
      responseHeaders['content-type'],
    );
    final normalizedReqCharset = request.charset.trim().toLowerCase();
    final preferredCharset =
        normalizedReqCharset.isNotEmpty &&
            normalizedReqCharset != 'utf-8' &&
            normalizedReqCharset != 'utf8'
        ? request.charset
        : headerCharset;

    final bytes = response.data ?? const <int>[];
    final body = decode(bytes, declaredCharset: preferredCharset);

    return NetworkResponse(
      statusCode: response.statusCode ?? 0,
      body: body,
      headers: request.coalescingScope == null
          ? responseHeaders
          : Map.unmodifiable(responseHeaders),
      finalUrl: response.realUri.toString(),
      rawBytes: request.coalescingScope == null
          ? bytes
          : List.unmodifiable(bytes),
      rawHeaders: request.coalescingScope == null
          ? rawHeadersMap
          : Map.unmodifiable(rawHeadersMap),
    );
  }

  @override
  String decode(List<int> bytes, {String? declaredCharset}) {
    if (bytes.isEmpty) {
      return '';
    }
    final lower = declaredCharset?.trim().toLowerCase() ?? '';
    if (lower == 'gbk' || lower == 'gb2312' || lower == 'gb18030') {
      try {
        return gbk.decode(bytes);
      } catch (_) {
        return utf8.decode(bytes, allowMalformed: true);
      }
    }

    try {
      return utf8.decode(bytes, allowMalformed: false);
    } on FormatException {
      try {
        return gbk.decode(bytes);
      } catch (_) {
        return utf8.decode(bytes, allowMalformed: true);
      }
    }
  }

  static DateTime? _parseCookieExpires(String rawValue) {
    final trimmed = rawValue.trim();
    if (trimmed.isEmpty) {
      return null;
    }
    try {
      return HttpDate.parse(trimmed).toUtc();
    } catch (_) {
      // Handle legacy Netscape format e.g. `Thu, 01-Jan-1970 00:00:00 GMT`.
      final normalized = trimmed.replaceFirstMapped(
        RegExp(r'(\d{1,2})-([A-Za-z]{3})-(\d{2,4})'),
        (m) => '${m.group(1)} ${m.group(2)} ${m.group(3)}',
      );
      try {
        return HttpDate.parse(normalized).toUtc();
      } catch (_) {
        return null;
      }
    }
  }

  Future<void> _saveSetCookies({
    required CookieStorePort cookieStore,
    required Uri requestUri,
    required Uri finalUri,
    required List<String> rawHeaders,
    DateTime? nowUtc,
  }) async {
    final targetUri = finalUri.host.isNotEmpty ? finalUri : requestUri;
    final targetHost = targetUri.host.toLowerCase();
    final byHost = <String, Map<String, String>>{};
    final deleteByHost = <String, Set<String>>{};
    final currentUtc = (nowUtc ?? DateTime.now()).toUtc();

    for (final raw in rawHeaders) {
      final segments = raw.split(';');
      if (segments.isEmpty) {
        continue;
      }
      final pair = segments.first.trim();
      final eq = pair.indexOf('=');
      if (eq <= 0) {
        continue;
      }
      final name = pair.substring(0, eq).trim();
      final value = pair.substring(eq + 1).trim();
      if (name.isEmpty) {
        continue;
      }

      String? cookieDomain;
      int? maxAge;
      DateTime? expiresAt;
      for (var i = 1; i < segments.length; i++) {
        final attr = segments[i].trim();
        final lower = attr.toLowerCase();
        if (lower.startsWith('domain=')) {
          final rawDom = attr
              .substring(7)
              .trim()
              .toLowerCase()
              .replaceFirst(RegExp(r'^\.+'), '');
          if (rawDom.isNotEmpty) {
            cookieDomain = rawDom;
          }
        } else if (lower.startsWith('max-age=')) {
          maxAge = int.tryParse(attr.substring(8).trim());
        } else if (lower.startsWith('expires=')) {
          expiresAt = _parseCookieExpires(attr.substring(8));
        }
      }

      final isExpired = (maxAge != null && maxAge <= 0) ||
          (maxAge == null && expiresAt != null && !expiresAt.isAfter(currentUtc));

      final isDomainCookie =
          cookieDomain != null &&
          cookieDomain != targetHost &&
          !HostUserAgentStore.isPublicSuffix(cookieDomain) &&
          targetHost.endsWith('.$cookieDomain');
      final targetCookieHost = isDomainCookie ? cookieDomain : targetHost;

      if (isExpired) {
        byHost[targetCookieHost]?.remove(name);
        deleteByHost.putIfAbsent(targetCookieHost, () => <String>{}).add(name);
        if (isDomainCookie) {
          // Clear any legacy host-only copy shadowed under targetHost.
          byHost[targetHost]?.remove(name);
          deleteByHost.putIfAbsent(targetHost, () => <String>{}).add(name);
        }
      } else {
        deleteByHost[targetCookieHost]?.remove(name);
        byHost.putIfAbsent(targetCookieHost, () => <String, String>{})[name] =
            value;
      }
    }

    for (final entry in deleteByHost.entries) {
      if (entry.key.isEmpty || entry.value.isEmpty) {
        continue;
      }
      await cookieStore.removeCookieKeys(
        Uri(scheme: targetUri.scheme, host: entry.key),
        entry.value,
      );
    }

    for (final entry in byHost.entries) {
      if (entry.key.isEmpty || entry.value.isEmpty) {
        continue;
      }
      await cookieStore.saveCookies(
        Uri(scheme: targetUri.scheme, host: entry.key),
        entry.value,
      );
    }
  }

  String? _extractCharsetFromContentType(String? contentType) {
    if (contentType == null) {
      return null;
    }
    final match = RegExp(
      r'charset=([A-Za-z0-9_\-]+)',
      caseSensitive: false,
    ).firstMatch(contentType);
    return match?.group(1);
  }
}
