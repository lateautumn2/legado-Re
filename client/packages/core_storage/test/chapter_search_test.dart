import 'package:core_domain/core_domain.dart';
import 'package:core_storage/core_storage.dart';
import 'package:test/test.dart';

void main() {
  group('ChapterRepository.searchChapters', () {
    const book = Book(
      id: 'book-search-1',
      title: '星海纪元',
      author: '测试作者',
      originUrl: 'local://book-search-1',
      mediaType: BookMediaType.text,
      isLocal: true,
    );

    final chapters = <BookChapter>[
      const BookChapter(
        id: 'c0',
        bookId: 'book-search-1',
        index: 0,
        title: '第一章 启程',
        url: 'local://c0',
        content: '远方星辰大海就在前方，船长眺望地平线。',
      ),
      const BookChapter(
        id: 'c1',
        bookId: 'book-search-1',
        index: 1,
        title: '第二章 暗潮',
        url: 'local://c1',
        content: '普通段落，进度 100% 完成，变量 foo_bar 与路径 a\\b。',
      ),
      const BookChapter(
        id: 'c2',
        bookId: 'book-search-1',
        index: 2,
        title: '第三章 Alpha Title',
        url: 'local://c2',
        content: '这里没有关键词，只有普通文字 fooXbar 和 1000 数值。',
      ),
      const BookChapter(
        id: 'c3',
        bookId: 'book-search-1',
        index: 3,
        title: '第四章 无正文缓存',
        url: 'https://example.com/c3',
      ),
    ];

    Future<void> runSuite(ChapterRepository repo) async {
      await repo.replaceChapters(book.id, chapters);

      // Body text match even though listChapters() omits content in SQLite.
      final bodyHits = await repo.searchChapters(book.id, '星辰大海');
      expect(bodyHits, hasLength(1));
      expect(bodyHits.first.chapterIndex, 0);
      expect(bodyHits.first.chapterTitle, '第一章 启程');
      expect(bodyHits.first.snippet, contains('星辰大海'));

      // Case-insensitive title match.
      final titleHits = await repo.searchChapters(book.id, 'alpha');
      expect(titleHits, hasLength(1));
      expect(titleHits.first.chapterIndex, 2);
      expect(titleHits.first.snippet, '第三章 Alpha Title');

      // Empty / whitespace query returns empty list.
      expect(await repo.searchChapters(book.id, ''), isEmpty);
      expect(await repo.searchChapters(book.id, '   '), isEmpty);

      // LIKE wildcards %, _, \ are escaped and matched literally.
      final percentHits = await repo.searchChapters(book.id, '100%');
      expect(percentHits.map((m) => m.chapterIndex), <int>[1]);

      final underscoreHits = await repo.searchChapters(book.id, 'foo_bar');
      expect(underscoreHits.map((m) => m.chapterIndex), <int>[1]);

      final backslashHits = await repo.searchChapters(book.id, r'a\b');
      expect(backslashHits.map((m) => m.chapterIndex), <int>[1]);

      // Respects limit.
      final limited = await repo.searchChapters(book.id, '第', limit: 2);
      expect(limited, hasLength(2));
      expect(limited.map((m) => m.chapterIndex), <int>[0, 1]);
    }

    test('SqliteChapterRepository searches body and escapes LIKE wildcards', () async {
      final db = LegadoDatabase.openInMemory();
      addTearDown(db.dispose);
      final bookRepo = SqliteBookRepository(db);
      final chapterRepo = SqliteChapterRepository(db);
      await bookRepo.upsertBook(book);

      // Confirm listChapters still omits content for TOC performance.
      await chapterRepo.replaceChapters(book.id, chapters);
      final listed = await chapterRepo.listChapters(book.id);
      expect(listed.first.content, isNull);

      await runSuite(chapterRepo);
    });

    test('InMemoryChapterRepository searches body and title consistently', () async {
      final repo = InMemoryChapterRepository();
      await runSuite(repo);
    });
  });
}
