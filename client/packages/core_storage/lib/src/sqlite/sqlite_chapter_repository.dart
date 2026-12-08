import 'package:core_domain/core_domain.dart';
import 'package:core_storage/src/repositories/chapter_repository.dart';
import 'package:core_storage/src/sqlite/legado_database.dart';
import 'package:sqlite3/sqlite3.dart';

class SqliteChapterRepository implements ChapterRepository {
  const SqliteChapterRepository(this._database);

  final LegadoDatabase _database;

  static BookChapter _fromRow(Row row, {bool includeContent = false}) {
    return BookChapter(
      id: row['id'] as String,
      bookId: row['book_id'] as String,
      index: row['chapter_index'] as int,
      title: row['title'] as String,
      url: row['url'] as String,
      startOffset: row['start_offset'] as int?,
      endOffset: row['end_offset'] as int?,
      isVolume: (row['is_volume'] as int) == 1,
      content: includeContent ? row['content'] as String? : null,
    );
  }

  @override
  Future<List<BookChapter>> listChapters(String bookId) async {
    final rows = _database.raw.select(
      '''
      SELECT id, book_id, chapter_index, title, url, start_offset, end_offset, is_volume
      FROM book_chapters
      WHERE book_id = ?
      ORDER BY chapter_index ASC;
      ''',
      <Object?>[bookId],
    );
    return rows.map((row) => _fromRow(row)).toList(growable: false);
  }

  @override
  Future<BookChapter?> getChapter(String bookId, int index) async {
    final rows = _database.raw.select(
      '''
      SELECT *
      FROM book_chapters
      WHERE book_id = ? AND chapter_index = ?
      LIMIT 1;
      ''',
      <Object?>[bookId, index],
    );
    if (rows.isEmpty) {
      return null;
    }
    return _fromRow(rows.first, includeContent: true);
  }

  @override
  Future<String?> getChapterContent(String bookId, int index) async {
    final rows = _database.raw.select(
      '''
      SELECT content
      FROM book_chapters
      WHERE book_id = ? AND chapter_index = ?
      LIMIT 1;
      ''',
      <Object?>[bookId, index],
    );
    if (rows.isEmpty) {
      return null;
    }
    return rows.first['content'] as String?;
  }

  @override
  Future<void> saveChapterContent(
    String bookId,
    int index,
    String content,
  ) async {
    final stmt = _database.raw.prepare('''
      UPDATE book_chapters
      SET content = ?
      WHERE book_id = ? AND chapter_index = ?;
    ''');
    try {
      stmt.execute(<Object?>[content, bookId, index]);
    } finally {
      stmt.close();
    }
  }

  @override
  Future<void> clearChapterContent(String bookId, int index) async {
    final stmt = _database.raw.prepare('''
      UPDATE book_chapters
      SET content = NULL
      WHERE book_id = ?
        AND chapter_index = ?
        AND content IS NOT NULL
        AND book_id IN (SELECT id FROM books WHERE is_local = 0);
    ''');
    try {
      stmt.execute(<Object?>[bookId, index]);
    } finally {
      stmt.close();
    }
  }

  @override
  Future<void> replaceChapters(String bookId, List<BookChapter> chapters) async {
    _database.runInTransaction(() {
      final deleteStmt = _database.raw.prepare(
        'DELETE FROM book_chapters WHERE book_id = ?;',
      );
      try {
        deleteStmt.execute(<Object?>[bookId]);
      } finally {
        deleteStmt.close();
      }

      if (chapters.isEmpty) {
        return;
      }

      final insertStmt = _database.raw.prepare('''
        INSERT INTO book_chapters (
          id, book_id, chapter_index, title, url, start_offset, end_offset, is_volume, content
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?);
      ''');
      try {
        for (final chapter in chapters) {
          insertStmt.execute(<Object?>[
            chapter.id,
            bookId,
            chapter.index,
            chapter.title,
            chapter.url,
            chapter.startOffset,
            chapter.endOffset,
            chapter.isVolume ? 1 : 0,
            chapter.content,
          ]);
        }
      } finally {
        insertStmt.close();
      }
    });
  }

  @override
  Future<int> countCachedOnlineChapters() async {
    final rows = _database.raw.select('''
      SELECT COUNT(*) AS cnt
      FROM book_chapters
      INNER JOIN books ON books.id = book_chapters.book_id
      WHERE books.is_local = 0 AND book_chapters.content IS NOT NULL;
    ''');
    if (rows.isEmpty) {
      return 0;
    }
    return (rows.first['cnt'] as int?) ?? 0;
  }

  @override
  Future<int> clearCachedOnlineChapters() async {
    _database.raw.execute('''
      UPDATE book_chapters
      SET content = NULL
      WHERE content IS NOT NULL
        AND book_id IN (SELECT id FROM books WHERE is_local = 0);
    ''');
    return _database.raw.updatedRows;
  }

  @override
  Future<int> clearCachedChaptersForBook(String bookId) async {
    final stmt = _database.raw.prepare('''
      UPDATE book_chapters
      SET content = NULL
      WHERE book_id = ?
        AND content IS NOT NULL
        AND book_id IN (SELECT id FROM books WHERE is_local = 0);
    ''');
    try {
      stmt.execute(<Object?>[bookId]);
    } finally {
      stmt.close();
    }
    return _database.raw.updatedRows;
  }
}
