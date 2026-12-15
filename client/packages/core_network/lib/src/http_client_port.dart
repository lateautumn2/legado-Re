class NetworkRequest {
  const NetworkRequest({
    required this.url,
    this.method = 'GET',
    this.headers = const <String, String>{},
    this.body,
    this.charset = 'utf-8',
    this.timeout = const Duration(seconds: 20),
    this.followRedirects = true,
    this.useWebView = false,
    this.coalescingScope,
  });

  final String url;
  final String method;
  final Map<String, String> headers;
  final Object? body;
  final String charset;
  final Duration timeout;
  final bool followRedirects;
  final bool useWebView;

  /// Optional isolated identity of an idempotent, static read. Requests that
  /// change state, run script-based URLs, or need WebView should leave it null.
  final String? coalescingScope;
}

class NetworkResponse {
  const NetworkResponse({
    required this.statusCode,
    required this.body,
    this.headers = const <String, String>{},
    this.finalUrl = '',
    this.rawBytes = const <int>[],
    this.rawHeaders = const <String, List<String>>{},
  });

  final int statusCode;
  final String body;
  final Map<String, String> headers;
  final String finalUrl;
  final List<int> rawBytes;
  final Map<String, List<String>> rawHeaders;

  bool get isSuccessful => statusCode >= 200 && statusCode < 300;
}

abstract interface class HttpClientPort {
  Future<NetworkResponse> send(NetworkRequest request);
}

abstract interface class CookieStorePort {
  Future<Map<String, String>> loadCookies(Uri uri);
  Future<void> saveCookies(Uri uri, Map<String, String> cookies);
  Future<void> removeCookieKeys(Uri uri, Set<String> names);
  Future<void> removeCookies(Uri uri);
  Future<void> clear();
}

abstract interface class CharsetDecoderPort {
  String decode(List<int> bytes, {String? declaredCharset});
}
