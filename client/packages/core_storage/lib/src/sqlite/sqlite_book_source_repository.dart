import 'dart:convert';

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
    final rawJson = (row['raw_json'] as String?) ?? '';
    final url = row['url'] as String;
    final name = row['name'] as String;
    final group = row['group_name'] as String;
    final type = _parseType(row['source_type'] as String?);
    final enabled = (row['enabled'] as int) == 1;
    final enabledExplore = (row['enabled_explore'] as int) == 1;
    final executionPolicy = _parsePolicy(row['execution_policy'] as String?);
    final weight = row['weight'] as int;
    final comment = row['comment'] as String;
    final hasVarRow = row['var_value'] != null;
    final variable = (row['var_value'] as String?) ?? '';

    if (rawJson.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(rawJson);
        if (decoded is Map) {
          final typed = <String, Object?>{};
          for (final entry in decoded.entries) {
            if (entry.key is String) {
              typed[entry.key as String] = entry.value;
            }
          }
          final parsed = BookSource.fromLegadoJson(typed, rawJson: rawJson);
          final resolvedType =
              parsed.isQysg && type == BookSourceType.text
                  ? parsed.type
                  : type;
          return parsed.copyWith(
            url: url,
            name: name,
            group: group,
            type: resolvedType,
            enabled: enabled,
            enabledExplore: enabledExplore,
            executionPolicy: executionPolicy,
            weight: weight,
            comment: comment,
            variable: hasVarRow ? variable : parsed.variable,
          );
        }
      } catch (_) {
        // Fallback to column-only source below.
      }
    }

    return BookSource(
      url: url,
      name: name,
      group: group,
      type: type,
      enabled: enabled,
      enabledExplore: enabledExplore,
      executionPolicy: executionPolicy,
      weight: weight,
      comment: comment,
      variable: variable,
      rawJson: rawJson,
    );
  }

  @override
  Future<List<BookSource>> listSources() async {
    final rows = _database.raw.select('''
      SELECT book_sources.*, source_variables.value AS var_value
      FROM book_sources
      LEFT JOIN source_variables ON source_variables.source_url = book_sources.url
      ORDER BY
        CASE WHEN book_sources.import_order > 0 THEN book_sources.import_order ELSE book_sources.rowid END DESC,
        book_sources.rowid DESC;
    ''');
    return rows.map(_fromRow).toList(growable: false);
  }

  @override
  Future<BookSource?> getSourceByUrl(String url) async {
    final rows = _database.raw.select('''
      SELECT book_sources.*, source_variables.value AS var_value
      FROM book_sources
      LEFT JOIN source_variables ON source_variables.source_url = book_sources.url
      WHERE book_sources.url = ?
      LIMIT 1;
    ''', [url]);
    return rows.isEmpty ? null : _fromRow(rows.first);
  }

  static const String _upsertSql = '''
      INSERT INTO book_sources (
        url, name, group_name, source_type, enabled, enabled_explore,
        execution_policy, weight, comment, raw_json, import_order
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT(url) DO UPDATE SET
        name = excluded.name,
        group_name = excluded.group_name,
        source_type = excluded.source_type,
        enabled = excluded.enabled,
        enabled_explore = excluded.enabled_explore,
        execution_policy = excluded.execution_policy,
        weight = excluded.weight,
        comment = excluded.comment,
        raw_json = excluded.raw_json;
    ''';

  @override
  Future<void> upsertSource(BookSource source) =>
      upsertSources(<BookSource>[source]);

  @override
  Future<void> upsertSources(List<BookSource> sources) async {
    if (sources.isEmpty) {
      return;
    }
    _database.runInTransaction(() {
      final maxRows = _database.raw.select(
        'SELECT COALESCE(MAX(import_order), 0) AS max_order FROM book_sources;',
      );
      var nextOrder = (maxRows.first['max_order'] as int?) ?? 0;
      final stmt = _database.raw.prepare(_upsertSql);
      try {
        for (final source in sources) {
          nextOrder++;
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
            source.rawJson,
            nextOrder,
          ]);
        }
      } finally {
        stmt.close();
      }
    });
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

  @override
  Future<void> removeSource(String url) async {
    _database.runInTransaction(() {
      final stmt = _database.raw.prepare(
        'DELETE FROM book_sources WHERE url = ?;',
      );
      try {
        stmt.execute(<Object?>[url]);
      } finally {
        stmt.close();
      }
      final varStmt = _database.raw.prepare(
        'DELETE FROM source_variables WHERE source_url = ?;',
      );
      try {
        varStmt.execute(<Object?>[url]);
      } finally {
        varStmt.close();
      }
    });
  }

  @override
  Future<String> getSourceVariable(String url) async {
    final rows = _database.raw.select(
      'SELECT value FROM source_variables WHERE source_url = ? LIMIT 1;',
      <Object?>[url],
    );
    if (rows.isEmpty) {
      return '';
    }
    return (rows.first['value'] as String?) ?? '';
  }

  @override
  Future<void> setSourceVariable(String url, String value) async {
    final stmt = _database.raw.prepare('''
      INSERT INTO source_variables (source_url, value)
      VALUES (?, ?)
      ON CONFLICT(source_url) DO UPDATE SET value = excluded.value;
    ''');
    try {
      stmt.execute(<Object?>[url, value]);
    } finally {
      stmt.close();
    }
  }
}
