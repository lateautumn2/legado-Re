import 'package:core_domain/core_domain.dart';
import 'package:core_storage/core_storage.dart';
import 'package:test/test.dart';

void main() {
  test(
    'SQLite lookahead reads only bounded metadata after the current URL',
    () async {
      final db = LegadoDatabase.openInMemory();
      addTearDown(db.dispose);
      const bookId = 'long-catalog';
      final books = SqliteBookRepository(db);
      final chapters = SqliteChapterRepository(db);
      await books.upsertBook(
        const Book(
          id: bookId,
          title: 'Long Catalog',
          author: '',
          mediaType: BookMediaType.text,
        ),
      );
      final rows = List<BookChapter>.generate(
        10000,
        (i) => BookChapter(
          id: 'long-$i',
          bookId: bookId,
          index: i,
          title: 'Chapter $i',
          url: i == 6502 ? ' \t\n\u3000' : 'https://example.invalid/$i',
          isVolume: i == 6501,
          content: i == 6503 ? 'Cached content' : null,
        ),
      );
      await chapters.replaceChapters(bookId, rows);
      final next = await chapters.listReadableAfter(rows[6500], 2);
      expect(next.map((c) => c.index), [6503, 6504]);
      expect(next.every((c) => c.content == null), isTrue);
      expect(await chapters.getChapterContent(bookId, 6503), 'Cached content');
      final stale = rows[6500].copyWith(url: 'https://example.invalid/old');
      expect(await chapters.listReadableAfter(stale, 20), isEmpty);
      expect(await chapters.listReadableAfter(rows[6500], 0), isEmpty);
      expect(await chapters.listReadableAfter(rows.last, 20), isEmpty);
    },
  );
}
