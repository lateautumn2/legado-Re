class NetworkRequest {
  const NetworkRequest({
    required this.url,
    this.method = 'GET',
    this.headers = const <String, String>{},
    this.body,
    this.charset = 'utf-8',
    this.timeout = const Duration(seconds: 20),
  });

  final String url;
  final String method;
  final Map<String, String> headers;
  final Object? body;
  final String charset;
  final Duration timeout;
}

class NetworkResponse {
  const NetworkResponse({
    required this.statusCode,
    required this.body,
    this.headers = const <String, String>{},
    this.finalUrl = '',
  });

  final int statusCode;
  final String body;
  final Map<String, String> headers;
  final String finalUrl;

  bool get isSuccessful => statusCode >= 200 && statusCode < 300;
}

abstract interface class HttpClientPort {
  Future<NetworkResponse> send(NetworkRequest request);
}

abstract interface class CookieStorePort {
  Future<Map<String, String>> loadCookies(Uri uri);
  Future<void> saveCookies(Uri uri, Map<String, String> cookies);
  Future<void> clear();
}

abstract interface class CharsetDecoderPort {
  String decode(List<int> bytes, {String? declaredCharset});
}
