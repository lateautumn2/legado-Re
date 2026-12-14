import 'dart:convert';
import 'dart:io';

import 'package:core_domain/core_domain.dart';
import 'package:core_network/core_network.dart';
import 'package:core_storage/core_storage.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

class _FakeWebDavHttpClient implements HttpClientPort {
  final List<NetworkRequest> requests = <NetworkRequest>[];
  String? storedBackupBody;

  @override
  Future<NetworkResponse> send(NetworkRequest request) async {
    requests.add(request);
    switch (request.method.toUpperCase()) {
      case 'PROPFIND':
        return const NetworkResponse(statusCode: 207, body: '<multistatus/>');
      case 'MKCOL':
        return const NetworkResponse(statusCode: 201, body: '');
      case 'PUT':
        storedBackupBody = request.body?.toString();
        return const NetworkResponse(statusCode: 201, body: '');
      case 'GET':
        if (storedBackupBody == null) {
          return const NetworkResponse(statusCode: 404, body: 'Not found');
        }
        return NetworkResponse(statusCode: 200, body: storedBackupBody!);
      default:
        return const NetworkResponse(statusCode: 405, body: '');
    }
  }
}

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

    for (final sqlite in [false, true]) {
      test('TOC refresh preserves only unambiguous matching bodies (sqlite=$sqlite)', () async {
        const id = 'toc-test';
        await bookRepo.upsertBook(const Book(id: id, title: 'Book', author: 'Author', mediaType: BookMediaType.text));
        final ChapterRepository repo = sqlite ? chapterRepo : InMemoryChapterRepository();
        List<BookChapter> toc(List<String> urls) => [
          for (var i = 0; i < urls.length; i++)
            BookChapter(id: '$id:$i', bookId: id, index: i, title: 'Chapter $i', url: urls[i]),
        ];
        Future<List<String?>> bodies(int count) async => [
          for (var i = 0; i < count; i++) await repo.getChapterContent(id, i),
        ];
        final original = toc(['a', 'b', 'remove', 'dup', 'dup', '', 'now-twice']);
        await repo.replaceChapters(id, original);
        for (var i = 0; i < original.length; i++) {
          await repo.saveChapterContent(id, i, 'body $i');
        }
        await repo.replaceChapters(id, original, preserveCachedContent: true);
        expect(await bodies(7), ['body 0', 'body 1', 'body 2', null, null, null, 'body 6']);
        final next = toc(['new', 'b', 'a', 'now-twice', 'now-twice']);
        await repo.replaceChapters(id, next, preserveCachedContent: true);
        expect(await bodies(5), [null, 'body 1', 'body 0', null, null]);
        expect((await repo.listChapters(id)).map((c) => c.url), next.map((c) => c.url));
        await repo.replaceChapters(id, next);
        expect(await bodies(5), everyElement(isNull));
      });
    }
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

    test('BookSource rawJson, removeSource, CookieStore, and AppSettings persist',
        () async {
      final parsedSources = BookSource.parseListFromJson('''
        {
          "bookSourceUrl": "https://src.example.com",
          "bookSourceName": "测试源",
          "bookSourceGroup": "精选",
          "bookSourceType": 2,
          "searchUrl": "/s?k={{key}}",
          "ruleSearch": {
            "bookList": ".item",
            "name": "a@text",
            "bookUrl": "a@href"
          }
        }
      ''');
      final source = parsedSources.first;
      await sourceRepo.upsertSource(source);
      await sourceRepo.setEnabled('https://src.example.com', enabled: false);

      final sources = await sourceRepo.listSources();
      expect(sources, hasLength(1));
      expect(sources.first.enabled, isFalse);
      expect(sources.first.searchUrl, '/s?k={{key}}');
      expect(sources.first.ruleSearch?.bookList, '.item');

      await sourceRepo.removeSource('https://src.example.com');
      expect(await sourceRepo.listSources(), isEmpty);

      await sourceRepo.upsertSources(const <BookSource>[
        BookSource(
          url: 'https://batch1.example.com',
          name: '批量源 1',
          weight: 10,
        ),
        BookSource(
          url: 'https://batch2.example.com',
          name: '批量源 2',
          weight: 20,
        ),
      ]);
      await sourceRepo.upsertSources(const <BookSource>[
        BookSource(
          url: 'https://batch1.example.com',
          name: '批量源 1 更新',
          weight: 50,
        ),
      ]);
      final batched = await sourceRepo.listSources();
      expect(batched, hasLength(2));
      expect(batched.first.url, 'https://batch2.example.com');
      expect(batched.last.url, 'https://batch1.example.com');
      expect(batched.last.name, '批量源 1 更新');

      final cookieStore = SqliteCookieStore(db);
      final uri = Uri.parse('https://src.example.com/login');
      await cookieStore.saveCookies(uri, const <String, String>{
        'sid': 'abc123',
        'theme': 'paper',
      });
      final loadedCookies = await cookieStore.loadCookies(uri);
      expect(loadedCookies['sid'], 'abc123');
      expect(loadedCookies['theme'], 'paper');
      await cookieStore.clear();
      expect(await cookieStore.loadCookies(uri), isEmpty);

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

    test('BookGroup, SearchKeyword, ReadRecord, ReplaceRule, allBookmarks & online cache cleanup',
        () async {
      final groupRepo = SqliteBookGroupRepository(db);
      await groupRepo.upsertGroup(
        const BookGroup(id: 'grp-1', name: '仙侠精品', order: 1),
      );
      final groups = await groupRepo.listGroups();
      expect(groups.single.name, '仙侠精品');

      final keywordRepo = SqliteSearchKeywordRepository(db);
      await keywordRepo.recordKeyword('诡秘之主');
      await keywordRepo.recordKeyword('三体');
      await keywordRepo.recordKeyword('诡秘之主');
      final keywords = await keywordRepo.listKeywords();
      expect(keywords, hasLength(2));
      final guimi = keywords.firstWhere((k) => k.word == '诡秘之主');
      expect(guimi.usage, 2);

      await bookRepo.upsertBook(
        const Book(
          id: 'online-1',
          title: '在线书',
          author: '作者',
          mediaType: BookMediaType.text,
          intro: '测试简介',
          kind: '玄幻,连载',
          bookUrl: 'https://book.example/1',
          sourceUrl: 'https://src.example',
          tocUrl: 'https://book.example/1/toc',
        ),
      );
      await chapterRepo.replaceChapters('online-1', const <BookChapter>[
        BookChapter(
          id: 'online-1:0',
          bookId: 'online-1',
          index: 0,
          title: '第 1 章',
          url: 'https://book.example/1/0',
          content: '在线正文缓存',
        ),
      ]);
      expect(await chapterRepo.countCachedOnlineChapters(), 1);

      final loadedOnline = await bookRepo.getBookById('online-1');
      expect(loadedOnline?.intro, '测试简介');
      expect(loadedOnline?.kind, '玄幻,连载');
      expect(loadedOnline?.sourceUrl, 'https://src.example');

      final readRecordRepo = SqliteReadRecordRepository(db);
      final fixedMs = DateTime(2026, 12, 6, 10, 0).millisecondsSinceEpoch;
      await readRecordRepo.addReadDuration(
        bookId: 'online-1',
        bookTitle: '在线书',
        author: '作者',
        deltaMs: 180000,
        nowEpochMs: fixedMs,
      );
      final bookRecords = await readRecordRepo.listBookRecords();
      final dailyRecords = await readRecordRepo.listDailyRecords();
      expect(bookRecords.single.readTimeMs, 180000);
      expect(dailyRecords.single.date, '2026-12-06');
      expect(dailyRecords.single.readTimeMs, 180000);

      final replaceRepo = SqliteReplaceRuleRepository(db);
      await replaceRepo.upsertRule(
        const ReplaceRule(
          id: 'rr-1',
          name: '去广告',
          pattern: '广告',
        ),
      );
      expect(await replaceRepo.listRules(), hasLength(1));

      await bookmarkRepo.addBookmark(
        const Bookmark(
          id: 'bm-all',
          bookId: 'online-1',
          chapterIndex: 0,
          chapterTitle: '第 1 章',
          excerpt: '摘要',
          createdAtEpochMs: 500,
        ),
      );
      expect(await bookmarkRepo.listAllBookmarks(), hasLength(1));

      expect(await chapterRepo.clearCachedOnlineChapters(), 1);
      expect(await chapterRepo.countCachedOnlineChapters(), 0);

      await chapterRepo.saveChapterContent('online-1', 0, '再次缓存正文');
      await bookRepo.upsertBook(
        const Book(
          id: 'online-2',
          title: '在线书二',
          author: '作者二',
          mediaType: BookMediaType.text,
          bookUrl: 'https://book.example/2',
          sourceUrl: 'https://src.example',
        ),
      );
      await chapterRepo.replaceChapters('online-2', const <BookChapter>[
        BookChapter(
          id: 'online-2:0',
          bookId: 'online-2',
          index: 0,
          title: '第 1 章',
          url: 'https://book.example/2/0',
          content: '第二本书在线正文',
        ),
      ]);
      expect(await chapterRepo.clearCachedChaptersForBook('online-1'), 1);
      expect(await chapterRepo.getChapterContent('online-1', 0), isNull);
      expect(
        await chapterRepo.getChapterContent('online-2', 0),
        '第二本书在线正文',
      );
      expect(await chapterRepo.clearCachedOnlineChapters(), 1);

      await sourceRepo.upsertSource(
        const BookSource(
          url: 'https://var.example.com',
          name: '变量源',
        ),
      );
      await sourceRepo.setSourceVariable(
        'https://var.example.com',
        '{"token":"xyz-123"}',
      );
      expect(
        await sourceRepo.getSourceVariable('https://var.example.com'),
        '{"token":"xyz-123"}',
      );
      final listedVarSources = await sourceRepo.listSources();
      expect(listedVarSources.single.variable, '{"token":"xyz-123"}');

      final qysgSource = BookSource.parseSources('''
<!DOCTYPE html>
<html>
<head><title>持久化轻悦源</title></head>
<script>
  var baseurl = "https://qysg.example.com";
  async function search(key, page) { return "[]"; }
  async function getfinds() { return "[]"; }
</script>
</html>
''').single;
      await sourceRepo.upsertSource(qysgSource);
      final reloadedSources = await sourceRepo.listSources();
      final reloadedQysg = reloadedSources.firstWhere(
        (s) => s.url == 'https://qysg.example.com',
      );
      expect(reloadedQysg.isQysg, isTrue);
      expect(reloadedQysg.qysgHtml, contains('async function getfinds'));

      final cookieStore = SqliteCookieStore(db);
      await cookieStore.saveCookies(
        Uri.parse('https://cloudflare.test'),
        const <String, String>{'cf_clearance': 'verified-token-abc'},
      );
      final subdomainCookies = await cookieStore.loadCookies(
        Uri.parse('https://www.cloudflare.test/explore/1'),
      );
      expect(subdomainCookies['cf_clearance'], 'verified-token-abc');
      await cookieStore.removeCookies(Uri.parse('https://cloudflare.test'));
      expect(
        await cookieStore.loadCookies(Uri.parse('https://www.cloudflare.test')),
        isEmpty,
      );
    });

    test('WebDavSyncRepository exports, pushes, pulls, and restores backup JSON',
        () async {
      await bookRepo.upsertBook(
        const Book(
          id: 'bk-sync-1',
          title: '同步之书',
          author: '备份作者',
          mediaType: BookMediaType.epub,
          intro: '用于 WebDAV 测试的书籍简介',
        ),
      );
      await sourceRepo.upsertSource(
        const BookSource(
          url: 'https://sync.example.com',
          name: '同步书源',
          searchUrl: '/s?k={{key}}',
        ),
      );
      await sourceRepo.setSourceVariable('https://sync.example.com', 'var1');
      await settingsRepo.save(
        const AppSettings(
          webDavUrl: 'https://dav.example.com/legado',
          webDavAccount: 'alice',
          webDavPassword: 'pw',
        ),
      );

      final httpClient = _FakeWebDavHttpClient();
      final currentSettings = await settingsRepo.load();
      final syncRepo = WebDavSyncRepository(
        database: db,
        httpClient: httpClient,
        readSettings: () => currentSettings,
      );

      expect(await syncRepo.testConnection(), isTrue);
      final localBackup = jsonDecode(await syncRepo.exportLocalBackupJson())
          as Map<String, dynamic>;
      expect(localBackup['sourceVariables'], {'https://sync.example.com': 'var1'});
      final pushSummary = await syncRepo.pushToRemote();
      expect(pushSummary, isNotNull);
      expect(pushSummary!.bookCount, 1);
      expect(pushSummary.sourceCount, 1);
      expect(httpClient.storedBackupBody, isNotNull);
      expect(
        httpClient.requests.any(
          (r) =>
              r.method == 'PUT' &&
              r.url == 'https://dav.example.com/legado/legado_flutter_backup.json' &&
              (r.headers['Authorization']?.startsWith('Basic ') ?? false),
        ),
        isTrue,
      );

      // Wipe destination DB and restore via pullFromRemote().
      final db2 = LegadoDatabase.openInMemory();
      try {
        var restoredSettings = const AppSettings(
          webDavUrl: 'https://dav.example.com/legado',
          webDavAccount: 'alice',
          webDavPassword: 'pw',
        );
        final syncRepo2 = WebDavSyncRepository(
          database: db2,
          httpClient: httpClient,
          readSettings: () => restoredSettings,
          onSettingsRestored: (next) async {
            restoredSettings = next;
          },
        );
        final pullSummary = await syncRepo2.pullFromRemote();
        expect(pullSummary, isNotNull);
        expect(pullSummary!.bookCount, 1);
        expect(pullSummary.sourceCount, 1);

        final restoredBooks = await SqliteBookRepository(db2).listBooks();
        expect(restoredBooks.single.title, '同步之书');
        expect(
          await SqliteBookSourceRepository(db2)
              .getSourceVariable('https://sync.example.com'),
          '',
        );
      } finally {
        db2.dispose();
      }
    });

    test('WebDAV selection is persisted and protects remote-only data, local progress and paths', () async {
      const local = Book(id: 'local', title: '本地书', author: '', mediaType: BookMediaType.text,
          isLocal: true, filePath: 'C:/private.txt', originUrl: 'C:/private.txt');
      const online = Book(id: 'online', title: '在线书', author: '', mediaType: BookMediaType.text,
          lastReadAtEpochMs: 10, progress: .2);
      await bookRepo.upsertBook(local);
      await bookRepo.upsertBook(online);
      await chapterRepo.replaceChapters(local.id, const [
        BookChapter(id: 'local:0', bookId: 'local', index: 0, title: '章节',
            url: 'local://local/0', content: '可离线阅读的正文\n[IMG:C:/private.jpg]'),
      ]);
      final remoteOnline = {
        'id': online.id, 'title': online.title, 'author': '',
        'mediaType': 'text', 'lastReadAtEpochMs': 20, 'progress': .5,
      };
      final http = _FakeWebDavHttpClient()..storedBackupBody = jsonEncode({
        'books': [
          remoteOnline,
          {'id': 'remote-only', 'title': '另一设备新增'},
        ],
        'bookSources': [{'bookSourceUrl': 'https://cloud.example', 'bookSourceName': '云端书源'}],
        'settings': {'webDavPassword': 'never imported or re-uploaded'},
        'sourceVariables': {'https://cloud.example': 'legacy'},
      });
      const settings = AppSettings(
        webDavUrl: 'https://dav.example',
        webDavSync: WebDavSyncSettings(syncOnOpen: true, syncOnClose: true,
          localBooks: true, bookSources: false, annotations: false, readRecords: false),
      );
      expect(AppSettings.fromJson(settings.toJson()), settings);
      final repo = WebDavSyncRepository(database: db, httpClient: http, readSettings: () => settings);
      await repo.pushToRemote();
      final payload = jsonDecode(http.storedBackupBody!) as Map<String, dynamic>;
      expect(payload.containsKey('settings'), isFalse);
      expect(payload['bookSources'], hasLength(1));
      expect(payload['sourceVariables'], {'https://cloud.example': 'legacy'});
      expect(payload.containsKey('readRecords'), isFalse);
      final books = (payload['books'] as List).cast<Map<String, dynamic>>();
      expect(books, hasLength(3));
      expect(books.singleWhere((book) => book['id'] == 'online')['progress'], .5);
      expect(books.singleWhere((book) => book['id'] == 'local').containsKey('filePath'), isFalse);
      expect(await repo.pullFromRemote(), isNotNull);
      expect((await bookRepo.getBookById('online'))?.progress, .5);
      expect(await sourceRepo.listSources(), isEmpty);
      expect((await bookRepo.getBookById('local'))?.filePath, 'C:/private.txt');

      final other = LegadoDatabase.openInMemory();
      addTearDown(other.dispose);
      await SqliteBookRepository(other).upsertBook(online.copyWith(
        lastReadAtEpochMs: 40, progress: .8,
      ));
      final otherSources = SqliteBookSourceRepository(other);
      await otherSources.upsertSource(const BookSource(
        url: 'https://cloud.example',
        name: '本地已更新的书源',
        enabled: false,
      ));
      final receive = WebDavSyncRepository(database: other,
          httpClient: http, readSettings: () => settings.copyWith(
            webDavSync: settings.webDavSync.copyWith(bookSources: true),
          ));
      await receive.pullFromRemote(preserveLocalDefinitions: true);
      final restoredChapter = await SqliteChapterRepository(other).getChapterContent('local', 0);
      expect(restoredChapter, contains('可离线阅读的正文'));
      expect(restoredChapter, isNot(contains('private.jpg')));
      expect((await SqliteBookRepository(other).getBookById('online'))?.progress, .8);
      expect((await otherSources.listSources()).single.name, '本地已更新的书源');
      expect((await otherSources.listSources()).single.enabled, isFalse);
      expect(await otherSources.getSourceVariable('https://cloud.example'), '');
    });

    test('SQLite schemaVersion 4 -> 5 migration is idempotent and supports reading_highlights CRUD & cascade delete',
        () async {
      final tempDir = await Directory.systemTemp.createTemp('legado_v5_test_');
      addTearDown(() async {
        if (tempDir.existsSync()) {
          await tempDir.delete(recursive: true);
        }
      });
      final dbPath = '${tempDir.path}${Platform.pathSeparator}legacy_v4.db';

      // Create a genuine v4 schema database with an existing book.
      final rawDb = sqlite3.open(dbPath);
      rawDb.execute('''
        CREATE TABLE books (
          id TEXT PRIMARY KEY,
          title TEXT NOT NULL,
          author TEXT NOT NULL,
          media_type TEXT NOT NULL,
          cover_url TEXT,
          origin_url TEXT NOT NULL,
          origin_name TEXT NOT NULL,
          file_path TEXT,
          charset TEXT NOT NULL,
          group_id TEXT NOT NULL,
          latest_chapter_title TEXT NOT NULL,
          current_chapter_index INTEGER NOT NULL,
          current_chapter_title TEXT NOT NULL,
          current_page_index INTEGER NOT NULL,
          total_chapters INTEGER NOT NULL,
          progress REAL NOT NULL,
          last_read_at INTEGER NOT NULL,
          word_count INTEGER NOT NULL,
          is_local INTEGER NOT NULL
        );
      ''');
      rawDb.execute('''
        INSERT INTO books VALUES (
          'legacy-book', '老版本书', '作者', 'text', NULL,
          'local', '本地', NULL, 'utf-8', 'default', '', 0, '', 0, 1, 0.0, 0, 100, 1
        );
      ''');
      rawDb.execute('PRAGMA user_version = 4;');
      rawDb.close();

      // Open via LegadoDatabase -> should migrate v4 -> v5 seamlessly.
      final upgraded = LegadoDatabase.openFile(dbPath);
      expect(
        upgraded.raw.select('PRAGMA user_version;').first['user_version'],
        LegadoDatabase.schemaVersion,
      );
      final tableCheck = upgraded.raw.select(
        "SELECT name FROM sqlite_master WHERE type='table' AND name='reading_highlights';",
      );
      expect(tableCheck, hasLength(1));

      final hlRepo = SqliteReadingHighlightRepository(upgraded);
      const hl = ReadingHighlight(
        id: 'hl-v5-1',
        bookId: 'legacy-book',
        chapterIndex: 0,
        chapterTitle: '第一章',
        startOffset: 2,
        endOffset: 10,
        selectedText: '重要句子',
        note: '笔记内容',
        colorIndex: 1,
        createdAtEpochMs: 1111,
        updatedAtEpochMs: 2222,
      );
      await hlRepo.upsertHighlight(hl);
      await hlRepo.upsertHighlight(hl.copyWith(note: '更新后笔记', colorIndex: 3));
      final loaded = await hlRepo.listHighlights('legacy-book');
      expect(loaded, hasLength(1));
      expect(loaded.single.note, '更新后笔记');
      expect(loaded.single.colorIndex, 3);
      expect(await hlRepo.listHighlightsForChapter('legacy-book', 0), hasLength(1));
      upgraded.dispose();

      // Re-open again to verify idempotency and preserved highlight data.
      final reopened = LegadoDatabase.openFile(dbPath);
      try {
        final bookRepo2 = SqliteBookRepository(reopened);
        final hlRepo2 = SqliteReadingHighlightRepository(reopened);
        expect((await bookRepo2.getBookById('legacy-book'))?.title, '老版本书');
        expect(await hlRepo2.listAllHighlights(), hasLength(1));

        // Removing parent book must cascade delete reading_highlights.
        await bookRepo2.removeBook('legacy-book');
        expect(await hlRepo2.listAllHighlights(), isEmpty);
      } finally {
        reopened.dispose();
      }
    });

    test('SqliteChapterRepository.clearChapterContent clears only target online chapter',
        () async {
      await bookRepo.upsertBook(
        const Book(
          id: 'online-clear',
          title: '在线书',
          author: '作者',
          mediaType: BookMediaType.text,
          isLocal: false,
        ),
      );
      await chapterRepo.replaceChapters('online-clear', const <BookChapter>[
        BookChapter(
          id: 'oc-0',
          bookId: 'online-clear',
          index: 0,
          title: '第一章',
          url: 'https://book/0',
          content: '第一章内容',
        ),
        BookChapter(
          id: 'oc-1',
          bookId: 'online-clear',
          index: 1,
          title: '第二章',
          url: 'https://book/1',
          content: '第二章内容',
        ),
      ]);
      await chapterRepo.clearChapterContent('online-clear', 0);
      expect(await chapterRepo.getChapterContent('online-clear', 0), isNull);
      expect(await chapterRepo.getChapterContent('online-clear', 1), '第二章内容');
    });

    test('SqliteBookSourceRepository preserves import order and built-in default variable',
        () async {
      await sourceRepo.upsertSources(<BookSource>[
        const BookSource(
          url: 'https://z-first.test',
          name: 'Z第一个导入',
          weight: 1,
          variable: '{"host":"default-z"}',
          rawJson: '{"bookSourceUrl":"https://z-first.test","bookSourceName":"Z第一个导入","variable":"{\\"host\\":\\"default-z\\"}"}',
        ),
        const BookSource(
          url: 'https://a-second.test',
          name: 'A第二个导入',
          weight: 999,
        ),
        const BookSource(
          url: 'https://m-third.test',
          name: 'M第三个导入',
          weight: 50,
        ),
      ]);

      // Updating enabled or editing must keep newest-to-oldest import order.
      await sourceRepo.setEnabled('https://z-first.test', enabled: false);
      final ordered = await sourceRepo.listSources();
      expect(
        ordered.map((s) => s.url).toList(),
        const <String>[
          'https://m-third.test',
          'https://a-second.test',
          'https://z-first.test',
        ],
      );
      expect(ordered.last.variable, '{"host":"default-z"}');

      await sourceRepo.setSourceVariable(
        'https://z-first.test',
        '{"host":"saved-z"}',
      );
      final afterOverride = await sourceRepo.getSourceByUrl('https://z-first.test');
      expect(afterOverride?.variable, '{"host":"saved-z"}');
    });
  });
}
