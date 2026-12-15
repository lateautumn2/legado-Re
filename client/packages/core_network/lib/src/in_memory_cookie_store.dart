import 'package:core_network/src/http_client_port.dart';

class InMemoryCookieStore implements CookieStorePort {
  final Map<String, Map<String, String>> _byHost =
      <String, Map<String, String>>{};

  static String _normalizeHost(String raw) =>
      raw.trim().toLowerCase().replaceFirst(RegExp(r'^\.+'), '');

  static List<String> _domainChain(String normalizedHost) {
    if (normalizedHost.isEmpty) {
      return const <String>[];
    }
    if (normalizedHost == 'localhost' ||
        normalizedHost.contains(':') ||
        RegExp(r'^\d{1,3}(?:\.\d{1,3}){3}$').hasMatch(normalizedHost)) {
      return <String>[normalizedHost];
    }
    final parts = normalizedHost.split('.');
    if (parts.length <= 2) {
      return <String>[normalizedHost];
    }
    final chain = <String>[];
    for (var i = parts.length - 2; i >= 0; i--) {
      chain.add(parts.sublist(i).join('.'));
    }
    return chain;
  }

  @override
  Future<Map<String, String>> loadCookies(Uri uri) async {
    final host = _normalizeHost(uri.host);
    if (host.isEmpty) {
      return const <String, String>{};
    }
    final merged = <String, String>{};
    for (final domain in _domainChain(host)) {
      final entry = _byHost[domain];
      if (entry != null) {
        merged.addAll(entry);
      }
    }
    return Map<String, String>.unmodifiable(merged);
  }

  @override
  Future<void> saveCookies(Uri uri, Map<String, String> cookies) async {
    if (cookies.isEmpty) {
      return;
    }
    final host = _normalizeHost(uri.host);
    if (host.isEmpty) {
      return;
    }
    final current = _byHost.putIfAbsent(host, () => <String, String>{});
    current.addAll(cookies);
  }

  @override
  Future<void> removeCookieKeys(Uri uri, Set<String> names) async {
    if (names.isEmpty) {
      return;
    }
    final host = _normalizeHost(uri.host);
    if (host.isEmpty) {
      return;
    }
    final current = _byHost[host];
    if (current == null) {
      return;
    }
    for (final name in names) {
      current.remove(name);
    }
    if (current.isEmpty) {
      _byHost.remove(host);
    }
  }

  @override
  Future<void> removeCookies(Uri uri) async {
    final host = _normalizeHost(uri.host);
    if (host.isEmpty) {
      return;
    }
    _byHost.remove(host);
  }

  @override
  Future<void> clear() async {
    _byHost.clear();
  }
}
