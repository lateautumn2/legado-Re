import 'dart:convert';

import 'package:charset/charset.dart';
import 'package:core_network/src/http_client_port.dart';
import 'package:core_network/src/webview_bridge_port.dart';
import 'package:dio/dio.dart';

class DioHttpClient implements HttpClientPort, CharsetDecoderPort {
  DioHttpClient({
    Dio? dio,
    CookieStorePort? cookieStore,
    HostUserAgentStore? userAgentStore,
  })  : _dio = dio ??
            Dio(
              BaseOptions(
                responseType: ResponseType.bytes,
                connectTimeout: const Duration(seconds: 15),
                sendTimeout: const Duration(seconds: 15),
                receiveTimeout: const Duration(seconds: 15),
                followRedirects: true,
                maxRedirects: 5,
                validateStatus: (status) => status != null && status < 500,
              ),
            ),
        _cookieStore = cookieStore,
        _userAgentStore = userAgentStore;

  static const String defaultUserAgent =
      'Mozilla/5.0 (Linux; Android 14; Mobile) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Mobile Safari/537.36';

  final Dio _dio;
  final CookieStorePort? _cookieStore;
  final HostUserAgentStore? _userAgentStore;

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

  @override
  Future<NetworkResponse> send(NetworkRequest request) async {
    final normalizedUrl = normalizeUrlScheme(request.url);
    final uri = Uri.parse(normalizedUrl);
    final verifiedUa = _userAgentStore?.getForUri(uri);
    final mergedHeaders = <String, String>{
      'User-Agent': verifiedUa ?? defaultUserAgent,
      ...request.headers,
    };

    final cookieStore = _cookieStore;
    if (cookieStore != null) {
      final stored = await cookieStore.loadCookies(uri);
      if (stored.isNotEmpty) {
        if (!mergedHeaders.keys.any((k) => k.toLowerCase() == 'cookie')) {
          mergedHeaders['Cookie'] = stored.entries
              .map((entry) => '${entry.key}=${entry.value}')
              .join('; ');
        }
        // Cloudflare cf_clearance is cryptographically bound to the verifying WebView UA.
        if (verifiedUa != null && stored.containsKey('cf_clearance')) {
          final existingUaKey = mergedHeaders.keys.firstWhere(
            (k) => k.toLowerCase() == 'user-agent',
            orElse: () => 'User-Agent',
          );
          mergedHeaders[existingUaKey] = verifiedUa;
        }
      }
    }

    final methodUpper = request.method.toUpperCase();
    final hasContentType = mergedHeaders.keys.any(
      (k) => k.toLowerCase() == 'content-type',
    );
    if (!hasContentType && request.body is String && methodUpper != 'GET') {
      final bodyText = (request.body as String).trim();
      mergedHeaders['Content-Type'] =
          bodyText.startsWith('{') || bodyText.startsWith('[')
              ? Headers.jsonContentType
              : Headers.formUrlEncodedContentType;
    }

    final response = await _dio.request<List<int>>(
      normalizedUrl,
      data: request.body,
      options: Options(
        method: methodUpper,
        headers: mergedHeaders,
        responseType: ResponseType.bytes,
        followRedirects: request.followRedirects,
        maxRedirects: 5,
        connectTimeout: request.timeout,
        sendTimeout: request.timeout,
        receiveTimeout: request.timeout,
        validateStatus: (status) => status != null && status < 500,
      ),
    );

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
        final parsed = _parseSetCookies(setCookieValues);
        if (parsed.isNotEmpty) {
          await cookieStore.saveCookies(uri, parsed);
        }
      }
    }

    final headerCharset = _extractCharsetFromContentType(
      responseHeaders['content-type'],
    );
    final preferredCharset =
        request.charset.trim().isNotEmpty && request.charset.toLowerCase() != 'utf-8'
            ? request.charset
            : headerCharset;

    final bytes = response.data ?? const <int>[];
    final body = decode(bytes, declaredCharset: preferredCharset);

    return NetworkResponse(
      statusCode: response.statusCode ?? 0,
      body: body,
      headers: responseHeaders,
      finalUrl: response.realUri.toString(),
      rawBytes: bytes,
      rawHeaders: rawHeadersMap,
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

  Map<String, String> _parseSetCookies(List<String> rawHeaders) {
    final cookies = <String, String>{};
    for (final raw in rawHeaders) {
      final pair = raw.split(';').first.trim();
      final eq = pair.indexOf('=');
      if (eq > 0) {
        final name = pair.substring(0, eq).trim();
        final value = pair.substring(eq + 1).trim();
        if (name.isNotEmpty) {
          cookies[name] = value;
        }
      }
    }
    return cookies;
  }

  String? _extractCharsetFromContentType(String? contentType) {
    if (contentType == null) {
      return null;
    }
    final match =
        RegExp(r'charset=([A-Za-z0-9_\-]+)', caseSensitive: false)
            .firstMatch(contentType);
    return match?.group(1);
  }
}
