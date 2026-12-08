import 'package:core_domain/core_domain.dart';
import 'package:core_storage/src/repositories/replace_rule_repository.dart';
import 'package:core_storage/src/sqlite/legado_database.dart';
import 'package:sqlite3/sqlite3.dart';

class SqliteReplaceRuleRepository implements ReplaceRuleRepository {
  const SqliteReplaceRuleRepository(this._database);

  final LegadoDatabase _database;

  static ReplaceRule _fromRow(Row row) {
    return ReplaceRule(
      id: row['id'] as String,
      name: row['name'] as String,
      pattern: row['pattern'] as String,
      replacement: row['replacement'] as String,
      isRegex: (row['is_regex'] as int) == 1,
      enabled: (row['enabled'] as int) == 1,
      scope: row['scope'] as String,
    );
  }

  @override
  Future<List<ReplaceRule>> listRules() async {
    final rows = _database.raw.select(
      'SELECT * FROM replace_rules ORDER BY name ASC;',
    );
    return rows.map(_fromRow).toList(growable: false);
  }

  @override
  Future<void> upsertRule(ReplaceRule rule) async {
    final stmt = _database.raw.prepare('''
      INSERT INTO replace_rules (
        id, name, pattern, replacement, is_regex, enabled, scope
      ) VALUES (?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT(id) DO UPDATE SET
        name = excluded.name,
        pattern = excluded.pattern,
        replacement = excluded.replacement,
        is_regex = excluded.is_regex,
        enabled = excluded.enabled,
        scope = excluded.scope;
    ''');
    try {
      stmt.execute(<Object?>[
        rule.id,
        rule.name,
        rule.pattern,
        rule.replacement,
        rule.isRegex ? 1 : 0,
        rule.enabled ? 1 : 0,
        rule.scope,
      ]);
    } finally {
      stmt.close();
    }
  }

  @override
  Future<void> setEnabled(String id, {required bool enabled}) async {
    final stmt = _database.raw.prepare(
      'UPDATE replace_rules SET enabled = ? WHERE id = ?;',
    );
    try {
      stmt.execute(<Object?>[enabled ? 1 : 0, id]);
    } finally {
      stmt.close();
    }
  }

  @override
  Future<void> removeRule(String id) async {
    final stmt = _database.raw.prepare(
      'DELETE FROM replace_rules WHERE id = ?;',
    );
    try {
      stmt.execute(<Object?>[id]);
    } finally {
      stmt.close();
    }
  }
}
