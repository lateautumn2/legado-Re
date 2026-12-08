class WebViewFetchResult {
  const WebViewFetchResult({
    required this.html,
    this.finalUrl = '',
    this.matchedResource,
    this.cookies = const <String, String>{},
    this.userAgent,
  });

  final String html;
  final String finalUrl;
  final String? matchedResource;
  final Map<String, String> cookies;
  final String? userAgent;
}

class InteractiveBrowserResult {
  const InteractiveBrowserResult({
    this.html = '',
    this.finalUrl = '',
    this.cookies = const <String, String>{},
    this.userAgent,
    this.completed = false,
  });

  final String html;
  final String finalUrl;
  final Map<String, String> cookies;
  final String? userAgent;
  final bool completed;
}

class AntiBotChallengeException implements Exception {
  const AntiBotChallengeException(
    this.message, {
    required this.challengeUrl,
    this.statusCode = 403,
    this.headers = const <String, String>{},
  });

  final String message;
  final String challengeUrl;
  final int statusCode;
  final Map<String, String> headers;

  @override
  String toString() => message;
}

class HostUserAgentStore {
  final Map<String, String> _byHost = <String, String>{};

  static String _normalizeHost(String raw) =>
      raw.trim().toLowerCase().replaceFirst(RegExp(r'^\.+'), '');

  String? getForUri(Uri uri) {
    final host = _normalizeHost(uri.host);
    if (host.isEmpty) {
      return null;
    }
    final exact = _byHost[host];
    if (exact != null && exact.isNotEmpty) {
      return exact;
    }
    final parts = host.split('.');
    for (var i = 1; i <= parts.length - 2; i++) {
      final parent = parts.sublist(i).join('.');
      final parentUa = _byHost[parent];
      if (parentUa != null && parentUa.isNotEmpty) {
        return parentUa;
      }
    }
    return null;
  }

  void setForUri(Uri uri, String userAgent) {
    final cleanUa = userAgent.trim();
    final host = _normalizeHost(uri.host);
    if (host.isEmpty || cleanUa.isEmpty) {
      return;
    }
    _byHost[host] = cleanUa;
    final parts = host.split('.');
    if (parts.length >= 3) {
      _byHost['${parts[parts.length - 2]}.${parts.last}'] = cleanUa;
    }
  }
}

abstract interface class WebViewBridgePort {
  Future<String> getDefaultUserAgent();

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
  });

  Future<InteractiveBrowserResult> openInteractiveBrowser({
    required String url,
    String title = '浏览器验证',
    Map<String, String> headers = const <String, String>{},
    Future<bool> Function(String url)? shouldOverrideUrlLoading,
  });
}
