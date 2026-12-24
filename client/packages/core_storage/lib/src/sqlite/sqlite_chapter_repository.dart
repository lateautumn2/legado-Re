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
  Future<List<ChapterSearchMatch>> searchChapters(
    String bookId,
    String query, {
    int limit = 60,
  }) async {
    final q = query.trim().toLowerCase();
    if (q.isEmpty || limit <= 0) {
      return const <ChapterSearchMatch>[];
    }
    final pattern = '%${escapeSqlLikePattern(q)}%';
    final baseSnippetLen = q.runes.length + 36;
    final rows = _database.raw.select(
      r'''
      SELECT
        chapter_index,
        title,
        CASE
          WHEN match_pos > 0 THEN
            SUBSTR(
              content,
              MAX(1, match_pos - 18),
              ? + MIN(18, match_pos - 1)
            )
          ELSE NULL
        END AS snippet
      FROM (
        SELECT
          chapter_index,
          title,
          content,
          INSTR(LOWER(COALESCE(content, '')), ?) AS match_pos
        FROM book_chapters
        WHERE book_id = ?
          AND (
            LOWER(title) LIKE ? ESCAPE '\'
            OR LOWER(COALESCE(content, '')) LIKE ? ESCAPE '\'
          )
        ORDER BY chapter_index ASC
        LIMIT ?
      );
      ''',
      <Object?>[baseSnippetLen, q, bookId, pattern, pattern, limit],
    );
    return rows
        .map((row) {
          final title = row['title'] as String;
          final rawSnippet = row['snippet'] as String?;
          final cleaned = rawSnippet?.replaceAll('\n', ' ').trim() ?? '';
          return ChapterSearchMatch(
            chapterIndex: row['chapter_index'] as int,
            chapterTitle: title,
            snippet: cleaned.isNotEmpty ? cleaned : title,
          );
        })
        .toList(growable: false);
  }

  @override
  Future<List<BookChapter>> listReadableAfter(
    BookChapter current,
    int limit,
  ) async {
    if (limit <= 0) return const [];
    // The (book_id, chapter_index) index seeks directly to the next chapter.
    // The anchor guard rejects stale reader snapshots after TOC replacement.
    final rows = _database.raw.select(
      '''
      SELECT id, book_id, chapter_index, title, url, start_offset, end_offset, is_volume
      FROM book_chapters
      WHERE book_id = ? AND chapter_index > ?
        AND is_volume = 0
        AND TRIM(url, char(
          9, 10, 11, 12, 13, 32, 133, 160, 5760,
          8192, 8193, 8194, 8195, 8196, 8197, 8198, 8199, 8200, 8201, 8202,
          8232, 8233, 8239, 8287, 12288, 65279
        )) != ''
        AND EXISTS (
          SELECT 1 FROM book_chapters AS current
          WHERE current.id = ? AND current.book_id = ?
            AND current.chapter_index = ? AND current.url = ?
        )
      ORDER BY chapter_index ASC
      LIMIT ?;
      ''',
      [
        current.bookId,
        current.index,
        current.id,
        current.bookId,
        current.index,
        current.url,
        limit,
      ],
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
  Future<void> savePrefetchedChapter(BookChapter chapter, String content) async {
    _database.raw.execute('''
      UPDATE book_chapters SET content = ?
      WHERE book_id = ? AND chapter_index = ? AND id = ? AND url = ?
        AND (content IS NULL OR TRIM(content) = '')
        AND book_id IN (SELECT id FROM books WHERE is_local = 0);
    ''', [content, chapter.bookId, chapter.index, chapter.id, chapter.url]);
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
  Future<void> replaceChapters(
    String bookId,
    List<BookChapter> chapters, {
    bool preserveCachedContent = false,
  }) async {
    final retain = preserveCachedContent && chapters.isNotEmpty;
    final unique = retain ? uniqueChapterUrls(chapters) : const <String>{};
    if (retain) {
      final retainedPrefix = _unchangedPrefix(bookId, chapters, unique);
      if (retainedPrefix == chapters.length) return;
      if (retainedPrefix != null) {
        _database.runInTransaction(
          () => _insertChapters(bookId, chapters, start: retainedPrefix),
        );
        return;
      }
    }
    _database.runInTransaction(() {
      if (retain) {
        // Keep large bodies inside SQLite, not in a Dart map. DDL and the
        // replacement are part of the same transaction, including rollback.
        _database.raw.execute(
          'CREATE TEMP TABLE toc_cache (url TEXT PRIMARY KEY, content TEXT NOT NULL);',
        );
        _database.raw.execute('''
          INSERT INTO toc_cache
          SELECT url, MAX(content) FROM book_chapters
          WHERE book_id = ? AND is_volume = 0
          GROUP BY url HAVING COUNT(*) = 1 AND MAX(content) IS NOT NULL;
        ''', [bookId]);
      }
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

      _insertChapters(bookId, chapters, cachedUrls: retain ? unique : null);
      if (retain) _database.raw.execute('DROP TABLE temp.toc_cache;');
    });
  }

  /// Return the length of a cache-safe unchanged prefix, or null when the
  /// refresh needs a full replacement. No cached body is decoded in Dart.
  int? _unchangedPrefix(
    String bookId,
    List<BookChapter> chapters,
    Set<String> unique,
  ) {
    final existing = _database.raw.select('''
      SELECT id, chapter_index, title, url, start_offset, end_offset, is_volume,
             content IS NOT NULL AS has_content
      FROM book_chapters
      WHERE book_id = ?
      ORDER BY chapter_index ASC;
    ''', [bookId]);
    if (existing.length > chapters.length) return null;
    for (var i = 0; i < existing.length; i++) {
      final row = existing[i];
      final chapter = chapters[i];
      if (row['id'] != chapter.id ||
          row['chapter_index'] != chapter.index ||
          row['title'] != chapter.title ||
          row['url'] != chapter.url ||
          row['start_offset'] != chapter.startOffset ||
          row['end_offset'] != chapter.endOffset ||
          (row['is_volume'] == 1) != chapter.isVolume ||
          chapter.content != null ||
          (row['has_content'] == 1 &&
              (chapter.isVolume || !unique.contains(chapter.url)))) {
        return null;
      }
    }
    // Only treat sorted, strictly trailing entries as an append.
    for (var i = existing.length; i < chapters.length; i++) {
      if (i > 0 && chapters[i].index <= chapters[i - 1].index) return null;
    }
    return existing.length;
  }

  void _insertChapters(
    String bookId,
    List<BookChapter> chapters, {
    int start = 0,
    Set<String>? cachedUrls,
  }) {
    final body = cachedUrls != null
        ? 'COALESCE(?, (SELECT content FROM toc_cache WHERE url = ?))'
        : '?';
    final statement = _database.raw.prepare('''
      INSERT INTO book_chapters (
        id, book_id, chapter_index, title, url, start_offset, end_offset, is_volume, content
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, $body);
    ''');
    try {
      for (var i = start; i < chapters.length; i++) {
        final chapter = chapters[i];
        statement.execute(<Object?>[
          chapter.id,
          bookId,
          chapter.index,
          chapter.title,
          chapter.url,
          chapter.startOffset,
          chapter.endOffset,
          chapter.isVolume ? 1 : 0,
          chapter.content,
          if (cachedUrls != null)
            !chapter.isVolume && cachedUrls.contains(chapter.url)
                ? chapter.url
                : null,
        ]);
      }
    } finally {
      statement.close();
    }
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
