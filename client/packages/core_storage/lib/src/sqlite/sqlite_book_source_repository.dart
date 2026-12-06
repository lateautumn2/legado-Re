import 'package:core_domain/core_domain.dart';
import 'package:core_storage/src/repositories/book_source_repository.dart';
import 'package:core_storage/src/sqlite/legado_database.dart';
import 'package:sqlite3/sqlite3.dart';

class SqliteBookSourceRepository implements BookSourceRepository {
  const SqliteBookSourceRepository(this._database);

  final LegadoDatabase _database;

  static BookSourceType _parseType(String? raw) {
    for (final item in BookSourceType.values) {
      if (item.name == raw) {
        return item;
      }
    }
    return BookSourceType.text;
  }

  static SourceExecutionPolicy _parsePolicy(String? raw) {
    for (final item in SourceExecutionPolicy.values) {
      if (item.name == raw) {
        return item;
      }
    }
    return SourceExecutionPolicy.preferLocalFallbackRemote;
  }

  static BookSource _fromRow(Row row) {
    return BookSource(
      url: row['url'] as String,
      name: row['name'] as String,
      group: row['group_name'] as String,
      type: _parseType(row['source_type'] as String?),
      enabled: (row['enabled'] as int) == 1,
      enabledExplore: (row['enabled_explore'] as int) == 1,
      executionPolicy: _parsePolicy(row['execution_policy'] as String?),
      weight: row['weight'] as int,
      comment: row['comment'] as String,
    );
  }

  @override
  Future<List<BookSource>> listSources() async {
    final rows = _database.raw.select(
      'SELECT * FROM book_sources ORDER BY weight DESC, name ASC;',
    );
    return rows.map(_fromRow).toList(growable: false);
  }

  @override
  Future<void> upsertSource(BookSource source) async {
    final stmt = _database.raw.prepare('''
      INSERT INTO book_sources (
        url, name, group_name, source_type, enabled, enabled_explore,
        execution_policy, weight, comment
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT(url) DO UPDATE SET
        name = excluded.name,
        group_name = excluded.group_name,
        source_type = excluded.source_type,
        enabled = excluded.enabled,
        enabled_explore = excluded.enabled_explore,
        execution_policy = excluded.execution_policy,
        weight = excluded.weight,
        comment = excluded.comment;
    ''');
    try {
      stmt.execute(<Object?>[
        source.url,
        source.name,
        source.group,
        source.type.name,
        source.enabled ? 1 : 0,
        source.enabledExplore ? 1 : 0,
        source.executionPolicy.name,
        source.weight,
        source.comment,
      ]);
    } finally {
      stmt.close();
    }
  }

  @override
  Future<void> setEnabled(String url, {required bool enabled}) async {
    final stmt = _database.raw.prepare(
      'UPDATE book_sources SET enabled = ? WHERE url = ?;',
    );
    try {
      stmt.execute(<Object?>[enabled ? 1 : 0, url]);
    } finally {
      stmt.close();
    }
  }
}
