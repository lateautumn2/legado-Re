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
  int _generation = 0;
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
    final gen = _generation;
    _pending[key] = next;
    try {
      final kinds = List<ExploreKind>.unmodifiable(await next);
      // A transient empty response must not overwrite a usable version, and
      // an in-flight fetch from before clear() must not repopulate the cache.
      if (kinds.isNotEmpty && gen == _generation) _save(key, kinds);
      return kinds;
    } finally {
      if (gen == _generation) {
        _pending.removeWhere((entry, _) => entry == key);
      }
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

  /// Counts cached discovery control snapshots and estimates their UTF-8 byte size.
  ({int count, int bytes}) inspect() {
    try {
      final db = _database?.raw;
      if (db == null) {
        var bytes = 0;
        for (final kinds in _last.values) {
          bytes += utf8.encode(_encodeKinds(kinds)).length;
        }
        return (count: _last.length, bytes: bytes);
      }
      final rows = db.select(
        'SELECT COALESCE(LENGTH(CAST(value AS BLOB)), 0) AS sz '
        'FROM app_kv WHERE key GLOB ?',
        ['$_prefix*'],
      );
      var bytes = 0;
      for (final row in rows) {
        bytes += (row['sz'] as num?)?.toInt() ?? 0;
      }
      return (count: rows.length, bytes: bytes);
    } catch (_) {
      return (count: _last.length, bytes: 0);
    }
  }

  /// Removes cached discovery control snapshots from both memory and SQLite.
  int clear() {
    _generation++;
    final memoryCount = _last.length;
    _last.clear();
    _pending.clear();
    try {
      final db = _database?.raw;
      if (db == null) return memoryCount;
      final rows = db.select(
        'SELECT COUNT(*) AS cnt FROM app_kv WHERE key GLOB ?',
        ['$_prefix*'],
      );
      final count = rows.isEmpty ? 0 : ((rows.first['cnt'] as num?)?.toInt() ?? 0);
      db.execute('DELETE FROM app_kv WHERE key GLOB ?', ['$_prefix*']);
      return count > 0 ? count : memoryCount;
    } catch (_) {
      return memoryCount;
    }
  }

  String _encodeKinds(List<ExploreKind> kinds) => jsonEncode([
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

  void _save(String key, List<ExploreKind> kinds) {
    _last.remove(key);
    _last[key] = kinds;
    if (_last.length > _maxEntries) _last.remove(_last.keys.first);
    try {
      final db = _database?.raw;
      if (db == null) return;
      final data = _encodeKinds(kinds);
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
