import 'dart:convert';

import 'package:core_network/core_network.dart';
import 'package:core_storage/src/sqlite/legado_database.dart';

class SqliteCookieStore implements CookieStorePort {
  const SqliteCookieStore(this._database);

  final LegadoDatabase _database;

  static String _normalizeHost(String raw) =>
      raw.trim().toLowerCase().replaceFirst(RegExp(r'^\.+'), '');

  static List<String> _domainChain(String normalizedHost) {
    if (normalizedHost.isEmpty) {
      return const <String>[];
    }
    if (HostUserAgentStore.isIpOrLocalhost(normalizedHost)) {
      return <String>[normalizedHost];
    }
    final reg = HostUserAgentStore.registrableDomain(normalizedHost);
    if (reg == null) {
      return <String>[normalizedHost];
    }
    final parts = normalizedHost.split('.');
    final regLabelCount = reg.split('.').length;
    if (parts.length <= regLabelCount) {
      return <String>[normalizedHost];
    }
    final chain = <String>[];
    for (var i = parts.length - regLabelCount; i >= 0; i--) {
      chain.add(parts.sublist(i).join('.'));
    }
    return chain;
  }

  Map<String, String> _decodeCookieJson(String? raw) {
    if (raw == null || raw.isEmpty) {
      return const <String, String>{};
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        final result = <String, String>{};
        for (final entry in decoded.entries) {
          if (entry.key is String && entry.value is String) {
            result[entry.key as String] = entry.value as String;
          }
        }
        return result;
      }
    } catch (_) {
      // Ignore corrupt cookie JSON.
    }
    return const <String, String>{};
  }

  Map<String, String> _loadExactHostCookies(String hostKey) {
    final rows = _database.raw.select(
      'SELECT cookie FROM cookies WHERE host = ? LIMIT 1;',
      <Object?>[hostKey],
    );
    if (rows.isEmpty) {
      return const <String, String>{};
    }
    return _decodeCookieJson(rows.first['cookie'] as String?);
  }

  @override
  Future<Map<String, String>> loadCookies(Uri uri) async {
    final host = _normalizeHost(uri.host);
    if (host.isEmpty) {
      return const <String, String>{};
    }
    final chain = _domainChain(host);
    if (chain.isEmpty) {
      return const <String, String>{};
    }
    final placeholders = List<String>.filled(chain.length, '?').join(', ');
    final rows = _database.raw.select(
      'SELECT host, cookie FROM cookies WHERE host IN ($placeholders);',
      chain,
    );
    if (rows.isEmpty) {
      return const <String, String>{};
    }
    final byHost = <String, Map<String, String>>{};
    for (final row in rows) {
      final rowHost = row['host'] as String?;
      if (rowHost != null && rowHost.isNotEmpty) {
        byHost[rowHost] = _decodeCookieJson(row['cookie'] as String?);
      }
    }
    final merged = <String, String>{};
    for (final domain in chain) {
      final entry = byHost[domain];
      if (entry != null) {
        merged.addAll(entry);
      }
    }
    return Map<String, String>.unmodifiable(merged);
  }

  @override
  Future<void> saveCookies(Uri uri, Map<String, String> cookies) async {
    final host = _normalizeHost(uri.host);
    if (host.isEmpty || cookies.isEmpty) {
      return;
    }
    final existing = _loadExactHostCookies(host);
    final merged = <String, String>{...existing, ...cookies};
    final stmt = _database.raw.prepare('''
      INSERT INTO cookies (host, cookie) VALUES (?, ?)
      ON CONFLICT(host) DO UPDATE SET cookie = excluded.cookie;
    ''');
    try {
      stmt.execute(<Object?>[host, jsonEncode(merged)]);
    } finally {
      stmt.close();
    }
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
    final existing = _loadExactHostCookies(host);
    if (existing.isEmpty) {
      return;
    }
    final remaining = <String, String>{...existing};
    var changed = false;
    for (final name in names) {
      if (remaining.remove(name) != null) {
        changed = true;
      }
    }
    if (!changed) {
      return;
    }
    if (remaining.isEmpty) {
      await removeCookies(uri);
      return;
    }
    final stmt = _database.raw.prepare('''
      INSERT INTO cookies (host, cookie) VALUES (?, ?)
      ON CONFLICT(host) DO UPDATE SET cookie = excluded.cookie;
    ''');
    try {
      stmt.execute(<Object?>[host, jsonEncode(remaining)]);
    } finally {
      stmt.close();
    }
  }

  @override
  Future<void> removeCookies(Uri uri) async {
    final host = _normalizeHost(uri.host);
    if (host.isEmpty) {
      return;
    }
    final stmt = _database.raw.prepare('DELETE FROM cookies WHERE host = ?;');
    try {
      stmt.execute(<Object?>[host]);
    } finally {
      stmt.close();
    }
  }

  @override
  Future<void> clear() async {
    _database.raw.execute('DELETE FROM cookies;');
  }
}
