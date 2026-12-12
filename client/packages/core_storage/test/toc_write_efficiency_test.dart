import 'package:core_domain/core_domain.dart';
import 'package:core_storage/core_storage.dart';
import 'package:test/test.dart';

void main() {
  test(
    'large SQLite TOC skips unchanged writes and only appends new rows',
    () async {
      final db = LegadoDatabase.openInMemory();
      addTearDown(db.dispose);
      const id = 'long-online-book';
      const count = 3000;
      final books = SqliteBookRepository(db);
      final chapters = SqliteChapterRepository(db);
      await books.upsertBook(
        const Book(
          id: id,
          title: 'Long book',
          author: 'Fixture',
          mediaType: BookMediaType.text,
          isLocal: false,
        ),
      );

      BookChapter chapter(int index, {String? url}) => BookChapter(
        id: '$id:$index',
        bookId: id,
        index: index,
        title: 'Chapter $index',
        url: url ?? 'https://toc.example/$index',
      );
      final original = List<BookChapter>.generate(count, chapter);
      await chapters.replaceChapters(id, original);
      final body = List<String>.filled(12000, '正').join();
      for (var i = 0; i < 200; i++) {
        await chapters.saveChapterContent(id, i, body);
      }

      db.raw.execute('CREATE TEMP TABLE toc_writes (op TEXT NOT NULL);');
      for (final op in ['INSERT', 'UPDATE', 'DELETE']) {
        db.raw.execute('''
        CREATE TEMP TRIGGER count_toc_$op AFTER $op ON book_chapters
        BEGIN INSERT INTO toc_writes VALUES ('$op'); END;
      ''');
      }

      await chapters.replaceChapters(id, original, preserveCachedContent: true);
      expect(db.raw.select('SELECT op FROM toc_writes'), isEmpty);

      final appended = [...original, chapter(count)];
      await chapters.replaceChapters(id, appended, preserveCachedContent: true);
      expect(
        db.raw.select('SELECT op FROM toc_writes').map((row) => row['op']),
        ['INSERT'],
      );
      expect(await chapters.getChapterContent(id, 0), body);
      expect((await chapters.getChapter(id, count))?.url, appended.last.url);

      // An appended duplicate makes the formerly stable URL ambiguous.
      await chapters.replaceChapters(id, [
        ...appended,
        chapter(count + 1, url: original.first.url),
      ], preserveCachedContent: true);
      expect(await chapters.getChapterContent(id, 0), isNull);
      expect(await chapters.getChapterContent(id, 1), body);
      expect(await chapters.getChapterContent(id, count + 1), isNull);
    },
  );

  test(
    'exact source lookup returns saved configuration and variables',
    () async {
      final db = LegadoDatabase.openInMemory();
      addTearDown(db.dispose);
      final sources = SqliteBookSourceRepository(db);
      final target = BookSource.fromLegadoJson({
        'bookSourceUrl': 'https://toc.example',
        'bookSourceName': 'Lookup fixture',
        'ruleToc': {'chapterList': 'li', 'chapterName': 'text'},
      });
      await sources.upsertSource(target);
      await sources.setSourceVariable(target.url, 'fixture-login');
      final loaded = await sources.getSourceByUrl(target.url);
      expect(loaded?.ruleToc?.chapterList, 'li');
      expect(loaded?.variable, 'fixture-login');
      expect(await sources.getSourceByUrl('${target.url}/missing'), isNull);
    },
  );
}
