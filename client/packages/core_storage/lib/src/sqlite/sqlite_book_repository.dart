import 'package:core_domain/core_domain.dart';
import 'package:core_storage/src/repositories/book_repository.dart';
import 'package:core_storage/src/sqlite/legado_database.dart';
import 'package:sqlite3/sqlite3.dart';

class SqliteBookRepository implements BookRepository {
  const SqliteBookRepository(this._database);

  final LegadoDatabase _database;

  static BookMediaType _parseMediaType(String? raw) {
    for (final value in BookMediaType.values) {
      if (value.name == raw) {
        return value;
      }
    }
    return BookMediaType.text;
  }

  static Book _fromRow(Row row) {
    return Book(
      id: row['id'] as String,
      title: row['title'] as String,
      author: row['author'] as String,
      mediaType: _parseMediaType(row['media_type'] as String?),
      coverUrl: row['cover_url'] as String?,
      customCoverUrl: row['custom_cover_url'] as String?,
      originUrl: row['origin_url'] as String,
      originName: row['origin_name'] as String,
      filePath: row['file_path'] as String?,
      charset: row['charset'] as String,
      groupId: row['group_id'] as String,
      latestChapterTitle: row['latest_chapter_title'] as String,
      currentChapterIndex: row['current_chapter_index'] as int,
      currentChapterTitle: row['current_chapter_title'] as String,
      currentPageIndex: row['current_page_index'] as int,
      totalChapters: row['total_chapters'] as int,
      progress: (row['progress'] as num).toDouble(),
      lastReadAtEpochMs: row['last_read_at'] as int,
      wordCount: row['word_count'] as int,
      isLocal: (row['is_local'] as int) == 1,
      intro: (row['intro'] as String?) ?? '',
      kind: (row['kind'] as String?) ?? '',
      bookUrl: (row['book_url'] as String?) ?? '',
      sourceUrl: (row['source_url'] as String?) ?? '',
      tocUrl: (row['toc_url'] as String?) ?? '',
      readTimeMs: (row['read_time_ms'] as int?) ?? 0,
    );
  }

  @override
  Future<List<Book>> listBooks() async {
    final rows = _database.raw.select(
      'SELECT * FROM books ORDER BY last_read_at DESC, title ASC;',
    );
    return rows.map(_fromRow).toList(growable: false);
  }

  @override
  Future<Book?> getBookById(String id) async {
    final rows = _database.raw.select(
      'SELECT * FROM books WHERE id = ? LIMIT 1;',
      <Object?>[id],
    );
    if (rows.isEmpty) {
      return null;
    }
    return _fromRow(rows.first);
  }

  @override
  Future<void> upsertBook(Book book) async {
    final stmt = _database.raw.prepare('''
      INSERT INTO books (
        id, title, author, media_type, cover_url, custom_cover_url, origin_url, origin_name,
        file_path, charset, group_id, latest_chapter_title,
        current_chapter_index, current_chapter_title, current_page_index,
        total_chapters, progress, last_read_at, word_count, is_local,
        intro, kind, book_url, source_url, toc_url, read_time_ms
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT(id) DO UPDATE SET
        title = excluded.title,
        author = excluded.author,
        media_type = excluded.media_type,
        cover_url = excluded.cover_url,
        custom_cover_url = excluded.custom_cover_url,
        origin_url = excluded.origin_url,
        origin_name = excluded.origin_name,
        file_path = excluded.file_path,
        charset = excluded.charset,
        group_id = excluded.group_id,
        latest_chapter_title = excluded.latest_chapter_title,
        current_chapter_index = excluded.current_chapter_index,
        current_chapter_title = excluded.current_chapter_title,
        current_page_index = excluded.current_page_index,
        total_chapters = excluded.total_chapters,
        progress = excluded.progress,
        last_read_at = excluded.last_read_at,
        word_count = excluded.word_count,
        is_local = excluded.is_local,
        intro = excluded.intro,
        kind = excluded.kind,
        book_url = excluded.book_url,
        source_url = excluded.source_url,
        toc_url = excluded.toc_url,
        read_time_ms = excluded.read_time_ms;
    ''');
    try {
      stmt.execute(<Object?>[
        book.id,
        book.title,
        book.author,
        book.mediaType.name,
        book.coverUrl,
        book.customCoverUrl,
        book.originUrl,
        book.originName,
        book.filePath,
        book.charset,
        book.groupId,
        book.latestChapterTitle,
        book.currentChapterIndex,
        book.currentChapterTitle,
        book.currentPageIndex,
        book.totalChapters,
        book.progress,
        book.lastReadAtEpochMs,
        book.wordCount,
        book.isLocal ? 1 : 0,
        book.intro,
        book.kind,
        book.bookUrl,
        book.sourceUrl,
        book.tocUrl,
        book.readTimeMs,
      ]);
    } finally {
      stmt.close();
    }
  }

  @override
  Future<void> removeBook(String id) async {
    final stmt = _database.raw.prepare('DELETE FROM books WHERE id = ?;');
    try {
      stmt.execute(<Object?>[id]);
    } finally {
      stmt.close();
    }
  }

  @override
  Future<void> updateReadingPosition({
    required String bookId,
    required int chapterIndex,
    required String chapterTitle,
    required int pageIndex,
    required double progress,
    required int lastReadAtEpochMs,
  }) async {
    final stmt = _database.raw.prepare('''
      UPDATE books
      SET current_chapter_index = ?,
          current_chapter_title = ?,
          current_page_index = ?,
          progress = ?,
          last_read_at = ?
      WHERE id = ?;
    ''');
    try {
      stmt.execute(<Object?>[
        chapterIndex,
        chapterTitle,
        pageIndex,
        progress,
        lastReadAtEpochMs,
        bookId,
      ]);
    } finally {
      stmt.close();
    }
  }
}
