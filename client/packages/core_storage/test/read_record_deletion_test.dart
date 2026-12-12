import 'package:core_domain/core_domain.dart';
import 'package:core_storage/core_storage.dart';
import 'package:test/test.dart';

void main() {
  for (final useSqlite in [false, true]) {
    test(
      'delete one recent record without affecting other reading data (SQLite=$useSqlite)',
      () async {
        final database = useSqlite ? LegadoDatabase.openInMemory() : null;
        if (database != null) addTearDown(database.dispose);
        final records = database == null
            ? InMemoryReadRecordRepository()
            : SqliteReadRecordRepository(database);
        final books = database == null
            ? InMemoryBookRepository()
            : SqliteBookRepository(database);
        const book = Book(
          id: 'one',
          title: 'First',
          author: 'Author',
          mediaType: BookMediaType.text,
          coverUrl: 'https://example.test/cover.jpg',
          currentChapterIndex: 2,
          currentPageIndex: 5,
          progress: .42,
        );
        await books.upsertBook(book);
        final date = DateTime(2026, 12, 12, 10).millisecondsSinceEpoch;
        await records.addReadDuration(
          bookId: book.id,
          bookTitle: book.title,
          coverUrl: book.coverUrl,
          deltaMs: 10000,
          nowEpochMs: date,
        );
        await records.addReadDuration(
          bookId: 'two',
          bookTitle: 'Second',
          deltaMs: 8000,
          nowEpochMs: date + 1,
        );
        expect((await records.listBookRecords()).last.coverUrl, book.coverUrl);
        final previous = (await books.getBookById(book.id))!;
        await records.deleteBookRecord(book.id);
        await records.deleteBookRecord(book.id);
        expect((await records.listBookRecords()).single.bookId, 'two');
        expect((await records.listDailyRecords()).single.readTimeMs, 18000);
        final saved = (await books.getBookById(book.id))!;
        expect(saved.progress, previous.progress);
        expect(saved.currentChapterIndex, previous.currentChapterIndex);
        expect(saved.currentPageIndex, previous.currentPageIndex);
        expect(saved.readTimeMs, previous.readTimeMs);
      },
    );
  }
}
