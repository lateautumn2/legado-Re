import 'package:core_domain/core_domain.dart';
import 'package:core_storage/src/repositories/read_record_repository.dart';
import 'package:core_storage/src/sqlite/legado_database.dart';
import 'package:sqlite3/sqlite3.dart';

class SqliteReadRecordRepository implements ReadRecordRepository {
  const SqliteReadRecordRepository(this._database);

  final LegadoDatabase _database;

  static ReadRecord _bookFromRow(Row row) {
    return ReadRecord(
      bookId: row['book_id'] as String,
      bookTitle: row['book_title'] as String,
      author: (row['author'] as String?) ?? '',
      coverUrl: row['cover_url'] as String?,
      readTimeMs: row['read_time_ms'] as int,
      lastReadAtEpochMs: row['last_read_at'] as int,
    );
  }

  static ReadRecordDaily _dailyFromRow(Row row) {
    return ReadRecordDaily(
      date: row['date'] as String,
      readTimeMs: row['read_time_ms'] as int,
      updatedAtEpochMs: row['updated_at'] as int,
    );
  }

  @override
  Future<List<ReadRecord>> listBookRecords() async {
    final rows = _database.raw.select(
      'SELECT * FROM read_records ORDER BY last_read_at DESC;',
    );
    return rows.map(_bookFromRow).toList(growable: false);
  }

  @override
  Future<List<ReadSession>> listBookSessions(String bookId) async {
    final rows = _database.raw.select(
      '''
      SELECT started_at, duration_ms
      FROM read_sessions
      WHERE book_id = ?
      ORDER BY started_at DESC, id DESC;
    ''',
      [bookId],
    );
    return rows
        .map(
          (row) => ReadSession(
            startedAtEpochMs: row['started_at'] as int,
            durationMs: row['duration_ms'] as int,
          ),
        )
        .toList(growable: false);
  }

  @override
  Future<List<ReadRecordDaily>> listDailyRecords({int days = 90}) async {
    final rows = _database.raw.select(
      '''
      SELECT * FROM read_record_daily
      ORDER BY date DESC
      LIMIT ?;
      ''',
      <Object?>[days],
    );
    return rows.map(_dailyFromRow).toList(growable: false);
  }

  @override
  Future<void> addReadDuration({
    required String bookId,
    required String bookTitle,
    String author = '',
    String? coverUrl,
    required int deltaMs,
    int? nowEpochMs,
    int? startedAtEpochMs,
  }) async {
    if (deltaMs <= 0) {
      return;
    }
    final now = nowEpochMs ?? DateTime.now().millisecondsSinceEpoch;
    final dateKey = formatReadRecordDateKey(now);

    _database.runInTransaction(() {
      final bookStmt = _database.raw.prepare('''
        INSERT INTO read_records (
          book_id, book_title, author, cover_url, read_time_ms, last_read_at
        ) VALUES (?, ?, ?, ?, ?, ?)
        ON CONFLICT(book_id) DO UPDATE SET
          book_title = excluded.book_title,
          author = excluded.author,
          cover_url = COALESCE(excluded.cover_url, read_records.cover_url),
          read_time_ms = read_records.read_time_ms + excluded.read_time_ms,
          last_read_at = excluded.last_read_at;
      ''');
      try {
        bookStmt.execute(<Object?>[
          bookId,
          bookTitle,
          author,
          coverUrl,
          deltaMs,
          now,
        ]);
      } finally {
        bookStmt.close();
      }

      _database.raw.execute(
        '''
        INSERT INTO read_sessions (book_id, started_at, duration_ms)
        VALUES (?, ?, ?);
      ''',
        [bookId, startedAtEpochMs ?? now - deltaMs, deltaMs],
      );

      final dayStmt = _database.raw.prepare('''
        INSERT INTO read_record_daily (date, read_time_ms, updated_at)
        VALUES (?, ?, ?)
        ON CONFLICT(date) DO UPDATE SET
          read_time_ms = read_record_daily.read_time_ms + excluded.read_time_ms,
          updated_at = excluded.updated_at;
      ''');
      try {
        dayStmt.execute(<Object?>[dateKey, deltaMs, now]);
      } finally {
        dayStmt.close();
      }

      final bookUpdateStmt = _database.raw.prepare('''
        UPDATE books
        SET read_time_ms = read_time_ms + ?
        WHERE id = ?;
      ''');
      try {
        bookUpdateStmt.execute(<Object?>[deltaMs, bookId]);
      } finally {
        bookUpdateStmt.close();
      }
    });
  }

  @override
  Future<void> deleteBookRecord(String bookId) async {
    _database.raw.execute('DELETE FROM read_records WHERE book_id = ?;', [
      bookId,
    ]);
  }

  @override
  Future<void> clearAll() async {
    _database.runInTransaction(() {
      _database.raw.execute('DELETE FROM read_records;');
      _database.raw.execute('DELETE FROM read_record_daily;');
    });
  }
}
