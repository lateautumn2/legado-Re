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
}
