import 'package:core_domain/core_domain.dart';
import 'package:core_storage/core_storage.dart';
import 'package:test/test.dart';

void main() {
  group('SQLite storage repositories', () {
    late LegadoDatabase db;
    late SqliteBookRepository bookRepo;
    late SqliteChapterRepository chapterRepo;
    late SqliteBookmarkRepository bookmarkRepo;
    late SqliteBookSourceRepository sourceRepo;
    late SqliteSettingsRepository settingsRepo;

    setUp(() {
      db = LegadoDatabase.openInMemory();
      bookRepo = SqliteBookRepository(db);
      chapterRepo = SqliteChapterRepository(db);
      bookmarkRepo = SqliteBookmarkRepository(db);
      sourceRepo = SqliteBookSourceRepository(db);
      settingsRepo = SqliteSettingsRepository(db);
    });

    tearDown(() {
      db.dispose();
    });

    test('Book, Chapter, and Bookmark CRUD with reading position and cascade delete',
        () async {
      const book = Book(
        id: 'local-1',
        title: '测试本地书',
        author: '作者甲',
        mediaType: BookMediaType.text,
        filePath: '/docs/books/local-1.txt',
        charset: 'gbk',
        totalChapters: 2,
        wordCount: 500,
        isLocal: true,
      );
      await bookRepo.upsertBook(book);

      await chapterRepo.replaceChapters('local-1', const <BookChapter>[
        BookChapter(
          id: 'local-1:0',
          bookId: 'local-1',
          index: 0,
          title: '第 1 章 起点',
          url: 'local://local-1/0',
          content: '第一章正文内容',
        ),
        BookChapter(
          id: 'local-1:1',
          bookId: 'local-1',
          index: 1,
          title: '第 2 章 旅途',
          url: 'local://local-1/1',
          content: '第二章正文内容',
        ),
      ]);

      await bookmarkRepo.addBookmark(
        const Bookmark(
          id: 'bm-1',
          bookId: 'local-1',
          chapterIndex: 1,
          chapterTitle: '第 2 章 旅途',
          excerpt: '第二章正文',
          createdAtEpochMs: 123456,
        ),
      );

      await bookRepo.updateReadingPosition(
        bookId: 'local-1',
        chapterIndex: 1,
        chapterTitle: '第 2 章 旅途',
        pageIndex: 2,
        progress: 0.75,
        lastReadAtEpochMs: 999999,
      );

      final loadedBook = await bookRepo.getBookById('local-1');
      expect(loadedBook, isNotNull);
      expect(loadedBook!.currentChapterIndex, 1);
      expect(loadedBook.currentChapterTitle, '第 2 章 旅途');
      expect(loadedBook.currentPageIndex, 2);
      expect(loadedBook.progress, 0.75);
      expect(loadedBook.charset, 'gbk');

      final chapters = await chapterRepo.listChapters('local-1');
      expect(chapters, hasLength(2));
      expect(chapters[0].content, isNull);
      expect(await chapterRepo.getChapterContent('local-1', 1), '第二章正文内容');

      final bookmarks = await bookmarkRepo.listBookmarks('local-1');
      expect(bookmarks, hasLength(1));
      expect(bookmarks.first.excerpt, '第二章正文');

      await bookRepo.removeBook('local-1');
      expect(await bookRepo.getBookById('local-1'), isNull);
      expect(await chapterRepo.listChapters('local-1'), isEmpty);
      expect(await bookmarkRepo.listBookmarks('local-1'), isEmpty);
    });

    test('BookSource and AppSettings persist and round-trip cleanly', () async {
      const source = BookSource(
        url: 'https://src.example.com',
        name: '测试源',
        group: '精选',
        type: BookSourceType.manga,
        executionPolicy: SourceExecutionPolicy.remoteOnly,
        weight: 50,
        comment: '说明',
      );
      await sourceRepo.upsertSource(source);
      await sourceRepo.setEnabled('https://src.example.com', enabled: false);

      final sources = await sourceRepo.listSources();
      expect(sources, hasLength(1));
      expect(sources.first.enabled, isFalse);
      expect(sources.first.executionPolicy, SourceExecutionPolicy.remoteOnly);

      const settings = AppSettings(
        themePreset: ThemePreset.inkDark,
        accentPreset: AccentPreset.terracotta,
        bookshelfLayout: BookshelfLayout.list,
        preloadChapterCount: 6,
        enableReplaceRules: false,
        remoteParserEndpoint: 'https://proxy.example.com',
        reader: ReaderSettings(
          fontSize: 20.5,
          lineHeight: 1.9,
          horizontalPadding: 30.0,
          pageTurnMode: PageTurnMode.scroll,
        ),
      );
      await settingsRepo.save(settings);
      final loadedSettings = await settingsRepo.load();
      expect(loadedSettings, settings);
    });
  });
}
