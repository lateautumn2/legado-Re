import 'package:core_domain/core_domain.dart';
import 'package:core_storage/src/repositories/reading_highlight_repository.dart';
import 'package:core_storage/src/sqlite/legado_database.dart';
import 'package:sqlite3/sqlite3.dart';

class SqliteReadingHighlightRepository implements ReadingHighlightRepository {
  const SqliteReadingHighlightRepository(this._database);

  final LegadoDatabase _database;

  static ReadingHighlight _fromRow(Row row) {
    return ReadingHighlight(
      id: row['id'] as String,
      bookId: row['book_id'] as String,
      chapterIndex: row['chapter_index'] as int,
      chapterTitle: row['chapter_title'] as String,
      startOffset: row['start_offset'] as int,
      endOffset: row['end_offset'] as int,
      selectedText: row['selected_text'] as String,
      note: (row['note'] as String?) ?? '',
      colorIndex: ((row['color_index'] as int?) ?? 0).clamp(0, 3),
      createdAtEpochMs: row['created_at'] as int,
      updatedAtEpochMs: row['updated_at'] as int,
    );
  }

  @override
  Future<List<ReadingHighlight>> listHighlights(String bookId) async {
    final rows = _database.raw.select(
      '''
      SELECT * FROM reading_highlights
      WHERE book_id = ?
      ORDER BY created_at DESC;
      ''',
      <Object?>[bookId],
    );
    return rows.map(_fromRow).toList(growable: false);
  }

  @override
  Future<List<ReadingHighlight>> listHighlightsForChapter(
    String bookId,
    int chapterIndex,
  ) async {
    final rows = _database.raw.select(
      '''
      SELECT * FROM reading_highlights
      WHERE book_id = ? AND chapter_index = ?
      ORDER BY start_offset ASC;
      ''',
      <Object?>[bookId, chapterIndex],
    );
    return rows.map(_fromRow).toList(growable: false);
  }

  @override
  Future<List<ReadingHighlight>> listAllHighlights() async {
    final rows = _database.raw.select('''
      SELECT * FROM reading_highlights
      ORDER BY created_at DESC;
    ''');
    return rows.map(_fromRow).toList(growable: false);
  }

  @override
  Future<void> upsertHighlight(ReadingHighlight highlight) async {
    final stmt = _database.raw.prepare('''
      INSERT INTO reading_highlights (
        id, book_id, chapter_index, chapter_title, start_offset, end_offset,
        selected_text, note, color_index, created_at, updated_at
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT(id) DO UPDATE SET
        chapter_index = excluded.chapter_index,
        chapter_title = excluded.chapter_title,
        start_offset = excluded.start_offset,
        end_offset = excluded.end_offset,
        selected_text = excluded.selected_text,
        note = excluded.note,
        color_index = excluded.color_index,
        updated_at = excluded.updated_at;
    ''');
    try {
      stmt.execute(<Object?>[
        highlight.id,
        highlight.bookId,
        highlight.chapterIndex,
        highlight.chapterTitle,
        highlight.startOffset,
        highlight.endOffset,
        highlight.selectedText,
        highlight.note,
        highlight.colorIndex.clamp(0, 3),
        highlight.createdAtEpochMs,
        highlight.updatedAtEpochMs,
      ]);
    } finally {
      stmt.close();
    }
  }

  @override
  Future<void> removeHighlight(String id) async {
    final stmt = _database.raw.prepare(
      'DELETE FROM reading_highlights WHERE id = ?;',
    );
    try {
      stmt.execute(<Object?>[id]);
    } finally {
      stmt.close();
    }
  }

  @override
  Future<void> removeHighlightsForBook(String bookId) async {
    final stmt = _database.raw.prepare(
      'DELETE FROM reading_highlights WHERE book_id = ?;',
    );
    try {
      stmt.execute(<Object?>[bookId]);
    } finally {
      stmt.close();
    }
  }
}
