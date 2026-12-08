import 'package:core_domain/core_domain.dart';
import 'package:core_storage/src/repositories/search_keyword_repository.dart';
import 'package:core_storage/src/sqlite/legado_database.dart';
import 'package:sqlite3/sqlite3.dart';

class SqliteSearchKeywordRepository implements SearchKeywordRepository {
  const SqliteSearchKeywordRepository(this._database);

  final LegadoDatabase _database;

  static SearchKeyword _fromRow(Row row) {
    return SearchKeyword(
      word: row['word'] as String,
      usage: row['usage'] as int,
      lastUseTime: row['last_use_time'] as int,
    );
  }

  @override
  Future<List<SearchKeyword>> listKeywords({int limit = 30}) async {
    final rows = _database.raw.select(
      '''
      SELECT * FROM search_keywords
      ORDER BY last_use_time DESC
      LIMIT ?;
      ''',
      <Object?>[limit],
    );
    return rows.map(_fromRow).toList(growable: false);
  }

  @override
  Future<void> recordKeyword(String word) async {
    final trimmed = word.trim();
    if (trimmed.isEmpty) {
      return;
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    final stmt = _database.raw.prepare('''
      INSERT INTO search_keywords (word, usage, last_use_time)
      VALUES (?, 1, ?)
      ON CONFLICT(word) DO UPDATE SET
        usage = search_keywords.usage + 1,
        last_use_time = excluded.last_use_time;
    ''');
    try {
      stmt.execute(<Object?>[trimmed, now]);
    } finally {
      stmt.close();
    }
  }

  @override
  Future<void> removeKeyword(String word) async {
    final stmt = _database.raw.prepare(
      'DELETE FROM search_keywords WHERE word = ?;',
    );
    try {
      stmt.execute(<Object?>[word]);
    } finally {
      stmt.close();
    }
  }

  @override
  Future<void> clearAll() async {
    _database.raw.execute('DELETE FROM search_keywords;');
  }
}
