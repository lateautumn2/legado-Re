import 'dart:convert';

import 'package:core_domain/core_domain.dart';
import 'package:core_storage/core_storage.dart';
import 'package:crypto/crypto.dart';

/// Local-only snapshots of the discovery controls/categories, never book rows.
class DiscoverKindsCache {
  DiscoverKindsCache(this._database);

  final LegadoDatabase? _database;
  final _pending = <String, Future<List<ExploreKind>>>{};
  final _last = <String, List<ExploreKind>>{};
  static const _prefix = 'discover_kinds_v1:';
  static const _maxEntries = 128;
  static const _maxPayload = 512 * 1024;

  String _key(BookSource s) {
    // Runtime variables may be written during every find(). That must not
    // invalidate the tabs. An explicit control/config change refreshes them.
    final definition = jsonEncode([
      s.url,
      s.format.name,
      s.exploreUrl,
      s.qysgHtml,
      s.loginUi,
      s.jsLib,
      s.header,
    ]);
    return '$_prefix${sha256.convert(utf8.encode(definition))}';
  }

  Future<List<ExploreKind>> get(
    BookSource source,
    Future<List<ExploreKind>> Function() fetch, {
    bool refresh = false,
  }) async {
    final key = _key(source);
    if (!refresh) {
      final saved = _last[key] ?? _read(key);
      if (saved != null) return saved;
    }
    final existing = _pending[key];
    if (existing != null) return existing;
    final next = Future.sync(fetch);
    _pending[key] = next;
    try {
      final kinds = List<ExploreKind>.unmodifiable(await next);
      // A transient empty response must not overwrite a usable version.
      if (kinds.isNotEmpty) _save(key, kinds);
      return kinds;
    } finally {
      _pending.removeWhere((entry, _) => entry == key);
    }
  }

  List<ExploreKind>? _read(String key) {
    try {
      final rows = _database?.raw.select(
        'SELECT value FROM app_kv WHERE key = ? LIMIT 1',
        [key],
      );
      if (rows == null || rows.isEmpty) return null;
      final value = rows.first['value'] as String;
      if (value.length > _maxPayload) return null;
      final rowsJson = jsonDecode(value) as List<dynamic>;
      final kinds = List<ExploreKind>.unmodifiable(
        rowsJson.map((raw) {
          final item = raw as Map<String, dynamic>;
          return ExploreKind(
            title: item['title'] as String,
            url: item['url'] as String?,
            js: item['js'] as String?,
            type: item['type'] as int,
            width: item['width'] as int,
            kindType: item['kindType'] as String,
            action: item['action'] as String?,
            chars: List<String>.unmodifiable(item['chars'] as List<dynamic>),
            defaultValue: item['defaultValue'] as String?,
            viewName: item['viewName'] as String?,
            flexBasisPercent: (item['flexBasisPercent'] as num?)?.toDouble(),
            flexGrow: (item['flexGrow'] as num?)?.toDouble(),
          );
        }),
      );
      if (kinds.isEmpty) return null;
      _last.remove(key);
      _last[key] = kinds;
      if (_last.length > _maxEntries) _last.remove(_last.keys.first);
      return kinds;
    } catch (_) {
      return null;
    }
  }

  void _save(String key, List<ExploreKind> kinds) {
    _last.remove(key);
    _last[key] = kinds;
    if (_last.length > _maxEntries) _last.remove(_last.keys.first);
    try {
      final db = _database?.raw;
      if (db == null) return;
      final data = jsonEncode([
        for (final kind in kinds)
          {
            'title': kind.title,
            'url': kind.url,
            'js': kind.js,
            'type': kind.type,
            'width': kind.width,
            'kindType': kind.kindType,
            'action': kind.action,
            'chars': kind.chars,
            'defaultValue': kind.defaultValue,
            'viewName': kind.viewName,
            'flexBasisPercent': kind.flexBasisPercent,
            'flexGrow': kind.flexGrow,
          },
      ]);
      if (data.length > _maxPayload) return;
      db.execute('INSERT OR REPLACE INTO app_kv (key, value) VALUES (?, ?)', [
        key,
        data,
      ]);
      db.execute(
        '''
        DELETE FROM app_kv WHERE key IN (
          SELECT key FROM app_kv WHERE key GLOB ?
          ORDER BY rowid DESC LIMIT -1 OFFSET ?
        )
        ''',
        ['$_prefix*', _maxEntries],
      );
    } catch (_) {
      // Discovery continues even when the optional cache is unavailable.
    }
  }
}
