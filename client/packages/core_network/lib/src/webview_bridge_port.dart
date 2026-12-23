import 'dart:async';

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
  HostUserAgentStore({
    void Function(Map<String, Object?> data)? onChanged,
  }) : _onChanged = onChanged;

  final void Function(Map<String, Object?> data)? _onChanged;
  final Map<String, String> _byHost = <String, String>{};
  final Map<String, int> _verifiedAtMs = <String, int>{};

  static final RegExp _ipv4Pattern = RegExp(r'^\d{1,3}(?:\.\d{1,3}){3}$');

  static const Set<String> _multiLabelPublicSuffixes = <String>{
    'com.cn', 'net.cn', 'org.cn', 'gov.cn', 'edu.cn', 'ac.cn',
    'com.hk', 'net.hk', 'org.hk', 'gov.hk', 'edu.hk',
    'com.tw', 'net.tw', 'org.tw', 'gov.tw', 'edu.tw',
    'co.uk', 'org.uk', 'ac.uk', 'gov.uk', 'me.uk', 'net.uk',
    'co.jp', 'ne.jp', 'or.jp', 'ac.jp', 'go.jp', 'gr.jp', 'ed.jp',
    'co.kr', 'ne.kr', 'or.kr', 're.kr', 'pe.kr', 'go.kr',
    'com.au', 'net.au', 'org.au', 'edu.au', 'gov.au',
    'com.br', 'net.br', 'org.br', 'gov.br',
    'com.sg', 'net.sg', 'org.sg', 'edu.sg', 'gov.sg',
    'com.my', 'net.my', 'org.my', 'edu.my', 'gov.my',
    'co.in', 'net.in', 'org.in', 'gov.in', 'ac.in',
    'co.nz', 'net.nz', 'org.nz', 'govt.nz', 'ac.nz',
    'co.id', 'or.id', 'web.id', 'my.id',
    'co.th', 'in.th', 'ac.th', 'go.th', 'or.th',
    'com.vn', 'net.vn', 'org.vn', 'edu.vn', 'gov.vn',
    'com.ru', 'net.ru', 'org.ru',
    'github.io', 'gitlab.io', 'pages.dev', 'vercel.app', 'netlify.app',
    'cloudfront.net', 'amazonaws.com', 'azurewebsites.net', 'appspot.com',
    'herokuapp.com', 'workers.dev', 'r2.dev', 'blogspot.com', 'wordpress.com',
  };

  static String _normalizeHost(String raw) =>
      raw.trim().toLowerCase().replaceFirst(RegExp(r'^\.+'), '');

  static bool isPublicSuffix(String rawHost) {
    final host = _normalizeHost(rawHost);
    if (host.isEmpty || isIpOrLocalhost(host)) {
      return false;
    }
    final parts = host.split('.');
    if (parts.length <= 1) {
      return true;
    }
    if (parts.length == 2 && _multiLabelPublicSuffixes.contains(host)) {
      return true;
    }
    return false;
  }

  /// Returns the registrable domain (eTLD+1) for common public suffixes,
  /// or `null` if [rawHost] is empty, an IP/localhost, or itself a public suffix.
  static String? registrableDomain(String rawHost) {
    final host = _normalizeHost(rawHost);
    if (host.isEmpty || isIpOrLocalhost(host)) {
      return null;
    }
    final parts = host.split('.');
    if (parts.length < 2) {
      return null;
    }
    if (parts.length >= 2) {
      final lastTwo = '${parts[parts.length - 2]}.${parts.last}';
      if (_multiLabelPublicSuffixes.contains(lastTwo)) {
        if (parts.length < 3) {
          return null;
        }
        return '${parts[parts.length - 3]}.$lastTwo';
      }
      return lastTwo;
    }
    return null;
  }

  static bool isIpOrLocalhost(String host) {
    final normalized = _normalizeHost(host);
    if (normalized.isEmpty) {
      return false;
    }
    return normalized == 'localhost' ||
        normalized.contains(':') ||
        _ipv4Pattern.hasMatch(normalized);
  }

  static List<String> _lookupHosts(String normalizedHost) {
    if (normalizedHost.isEmpty) {
      return const <String>[];
    }
    if (isIpOrLocalhost(normalizedHost)) {
      return <String>[normalizedHost];
    }
    final reg = registrableDomain(normalizedHost);
    if (reg == null) {
      return <String>[normalizedHost];
    }
    final parts = normalizedHost.split('.');
    final regLabelCount = reg.split('.').length;
    if (parts.length <= regLabelCount) {
      return <String>[normalizedHost];
    }
    final hosts = <String>[normalizedHost];
    for (var i = 1; i <= parts.length - regLabelCount; i++) {
      hosts.add(parts.sublist(i).join('.'));
    }
    return hosts;
  }

  String? getForUri(Uri uri) {
    final host = _normalizeHost(uri.host);
    for (final candidate in _lookupHosts(host)) {
      final ua = _byHost[candidate];
      if (ua != null && ua.isNotEmpty) {
        return ua;
      }
    }
    return null;
  }

  void setForUri(Uri uri, String userAgent) {
    if (_writeUserAgent(uri, userAgent)) {
      _onChanged?.call(toJson());
    }
  }

  void markVerified(Uri uri, String userAgent) {
    final host = _normalizeHost(uri.host);
    if (host.isEmpty) {
      return;
    }
    final changed = _writeUserAgent(uri, userAgent);
    final now = DateTime.now().millisecondsSinceEpoch;
    _verifiedAtMs[host] = now;
    final parent = registrableDomain(host);
    if (parent != null && parent != host) {
      _verifiedAtMs[parent] = now;
    }
    if (changed || _onChanged != null) {
      _onChanged?.call(toJson());
    }
  }

  bool isRecentlyVerified(
    Uri uri, {
    Duration maxAge = const Duration(minutes: 30),
  }) {
    final host = _normalizeHost(uri.host);
    if (host.isEmpty) {
      return false;
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    for (final candidate in _lookupHosts(host)) {
      final ts = _verifiedAtMs[candidate];
      if (ts != null && ts > 0 && now - ts <= maxAge.inMilliseconds) {
        return true;
      }
    }
    return false;
  }

  bool _writeUserAgent(Uri uri, String userAgent) {
    final cleanUa = userAgent.trim();
    final host = _normalizeHost(uri.host);
    if (host.isEmpty || cleanUa.isEmpty) {
      return false;
    }
    var changed = _byHost[host] != cleanUa;
    _byHost[host] = cleanUa;
    final parent = registrableDomain(host);
    if (parent != null && parent != host) {
      if (_byHost[parent] != cleanUa) {
        changed = true;
      }
      _byHost[parent] = cleanUa;
    }
    return changed;
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'userAgents': Map<String, String>.from(_byHost),
        'verifiedAtMs': Map<String, int>.from(_verifiedAtMs),
      };

  void loadFromJson(Map<String, Object?> json) {
    final rawUas = json['userAgents'];
    if (rawUas is Map) {
      for (final entry in rawUas.entries) {
        final k = entry.key?.toString().trim() ?? '';
        final v = entry.value?.toString().trim() ?? '';
        if (k.isNotEmpty && v.isNotEmpty) {
          _byHost[_normalizeHost(k)] = v;
        }
      }
    } else if (!json.containsKey('verifiedAtMs')) {
      for (final entry in json.entries) {
        if (entry.value is String && (entry.value as String).trim().isNotEmpty) {
          _byHost[_normalizeHost(entry.key)] = (entry.value as String).trim();
        }
      }
    }
    final rawTs = json['verifiedAtMs'];
    if (rawTs is Map) {
      for (final entry in rawTs.entries) {
        final k = entry.key?.toString().trim() ?? '';
        final v = entry.value;
        final ts = v is num ? v.toInt() : int.tryParse('${v ?? ''}');
        if (k.isNotEmpty && ts != null && ts > 0) {
          _verifiedAtMs[_normalizeHost(k)] = ts;
        }
      }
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
    String? initialHtml,
    Map<String, FutureOr<dynamic> Function(List<dynamic>)>? customJsHandlers,
    Future<bool> Function(String url)? shouldOverrideUrlLoading,
    bool showVerifyAction = true,
  });
}

/// Sanitized, in-memory ring buffer for diagnosing Cloudflare / Turnstile
/// verification issues on real devices (especially iOS) without ever storing
/// cookie values, query strings, tokens, or user credentials.
class CloudflareDiagnostics {
  CloudflareDiagnostics._();

  static final CloudflareDiagnostics instance = CloudflareDiagnostics._();
  static const int _maxEntries = 18;

  final List<String> _entries = <String>[];

  static String sanitizeOrigin(String? rawUrl) {
    final trimmed = (rawUrl ?? '').trim();
    if (trimmed.isEmpty) return '-';
    final uri = Uri.tryParse(trimmed);
    if (uri == null || uri.host.isEmpty) return '-';
    return '${uri.scheme.isEmpty ? '?' : uri.scheme}://${uri.host}';
  }

  static String summarizeUserAgent(String? rawUa) {
    final ua = (rawUa ?? '').trim();
    if (ua.isEmpty) return 'empty';
    final platform = ua.contains('iPhone') || ua.contains('iPad')
        ? 'iOS'
        : (ua.contains('Android')
            ? 'Android'
            : (ua.contains('Macintosh')
                ? 'macOS'
                : (ua.contains('Windows') ? 'Windows' : 'other')));
    final chrome = RegExp(r'Chrome/(\d+)').firstMatch(ua)?.group(1);
    final version = RegExp(r'Version/([\d.]+)').firstMatch(ua)?.group(1);
    final webView = ua.contains('; wv');
    final parts = <String>[
      platform,
      if (version != null) 'Safari/$version',
      if (chrome != null) 'Chrome/$chrome',
      if (webView) 'wv',
    ];
    return parts.join(' ');
  }

  void record(String stage, Map<String, Object?> fields) {
    final now = DateTime.now();
    final ts =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';
    final details = fields.entries
        .map((e) => '${e.key}=${e.value}')
        .join(' ');
    _entries.add('[$ts] $stage $details');
    if (_entries.length > _maxEntries) {
      _entries.removeRange(0, _entries.length - _maxEntries);
    }
  }

  String formatReport({String? platformLabel}) {
    final header = StringBuffer()
      ..writeln('Legado-Re CF Diagnostics (sanitized)')
      ..writeln('platform=${platformLabel ?? '-'} entries=${_entries.length}');
    if (_entries.isEmpty) {
      header.writeln('(no verification events recorded yet)');
    } else {
      for (final line in _entries) {
        header.writeln(line);
      }
    }
    return header.toString().trimRight();
  }

  void clear() => _entries.clear();
}
