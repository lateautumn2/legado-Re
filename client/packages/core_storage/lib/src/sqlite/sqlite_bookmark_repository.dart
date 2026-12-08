import 'package:core_domain/core_domain.dart';
import 'package:core_storage/src/repositories/bookmark_repository.dart';
import 'package:core_storage/src/sqlite/legado_database.dart';
import 'package:sqlite3/sqlite3.dart';

class SqliteBookmarkRepository implements BookmarkRepository {
  const SqliteBookmarkRepository(this._database);

  final LegadoDatabase _database;

  static Bookmark _fromRow(Row row) {
    return Bookmark(
      id: row['id'] as String,
      bookId: row['book_id'] as String,
      chapterIndex: row['chapter_index'] as int,
      chapterTitle: row['chapter_title'] as String,
      excerpt: row['excerpt'] as String,
      note: row['note'] as String,
      createdAtEpochMs: row['created_at'] as int,
    );
  }

  @override
  Future<List<Bookmark>> listBookmarks(String bookId) async {
    final rows = _database.raw.select(
      '''
      SELECT * FROM bookmarks
      WHERE book_id = ?
      ORDER BY created_at DESC;
      ''',
      <Object?>[bookId],
    );
    return rows.map(_fromRow).toList(growable: false);
  }

  @override
  Future<List<Bookmark>> listAllBookmarks() async {
    final rows = _database.raw.select('''
      SELECT * FROM bookmarks
      ORDER BY created_at DESC;
    ''');
    return rows.map(_fromRow).toList(growable: false);
  }

  @override
  Future<void> addBookmark(Bookmark bookmark) async {
    final stmt = _database.raw.prepare('''
      INSERT INTO bookmarks (
        id, book_id, chapter_index, chapter_title, excerpt, note, created_at
      ) VALUES (?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT(id) DO UPDATE SET
        chapter_index = excluded.chapter_index,
        chapter_title = excluded.chapter_title,
        excerpt = excluded.excerpt,
        note = excluded.note,
        created_at = excluded.created_at;
    ''');
    try {
      stmt.execute(<Object?>[
        bookmark.id,
        bookmark.bookId,
        bookmark.chapterIndex,
        bookmark.chapterTitle,
        bookmark.excerpt,
        bookmark.note,
        bookmark.createdAtEpochMs,
      ]);
    } finally {
      stmt.close();
    }
  }

  @override
  Future<void> removeBookmark(String id) async {
    final stmt = _database.raw.prepare('DELETE FROM bookmarks WHERE id = ?;');
    try {
      stmt.execute(<Object?>[id]);
    } finally {
      stmt.close();
    }
  }
}
