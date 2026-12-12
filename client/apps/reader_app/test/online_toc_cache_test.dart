import 'dart:async';

import 'package:core_domain/core_domain.dart';
import 'package:core_network/core_network.dart';
import 'package:core_storage/core_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reader_app/app/online_book_service.dart';
import 'package:rule_engine/rule_engine.dart';

class _TocFixture implements HttpClientPort {
  bool offline = false;
  bool emptyChapter = false;
  List<String> chapters = ['old-a', 'old-b'];

  @override
  Future<NetworkResponse> send(NetworkRequest request) async {
    if (offline) throw StateError('Unexpected network call while offline');
    final uri = Uri.parse(request.url);
    if (uri.path == '/toc') {
      return NetworkResponse(
        statusCode: 200,
        finalUrl: request.url,
        body:
            '<ul id="chapters">${chapters.map((id) => '<li><a href="/chapter/$id">$id</a></li>').join()}</ul>',
      );
    }
    if (uri.path.startsWith('/chapter/')) {
      return NetworkResponse(
        statusCode: 200,
        finalUrl: request.url,
        body: emptyChapter
            ? '<article id="body"></article>'
            : '<article id="body">body-${uri.pathSegments.last}</article>',
      );
    }
    throw StateError('Unexpected fixture request: ${uri.path}');
  }
}

class _ExactOnlySources extends InMemoryBookSourceRepository {
  _ExactOnlySources(BookSource source) : super(initialSources: [source]);

  @override
  Future<List<BookSource>> listSources() async => throw StateError(
    'Shelf refresh must not parse the entire source library',
  );
}

class _QueuedTocFixture implements HttpClientPort {
  final started = <String>[];
  final pending = <String, Completer<NetworkResponse>>{};

  @override
  Future<NetworkResponse> send(NetworkRequest request) {
    final id = Uri.parse(request.url).pathSegments.last;
    started.add(id);
    final completer = Completer<NetworkResponse>();
    pending[id] = completer;
    return completer.future;
  }

  void finish(String id, {bool fail = false}) {
    pending
        .remove(id)!
        .complete(
          NetworkResponse(
            statusCode: fail ? 500 : 200,
            finalUrl: 'https://queue.example/toc/$id',
            body:
                '<ul id="chapters"><li><a href="/chapter/$id">$id</a></li></ul>',
          ),
        );
  }
}

void main() {
  test('manual shelf refresh is serial with a high background limit', () async {
    final db = LegadoDatabase.openInMemory();
    addTearDown(db.dispose);
    final books = SqliteBookRepository(db);
    final fixture = _QueuedTocFixture();
    const source = BookSource(
      url: 'https://queue.example',
      name: 'Queue fixture',
      enabled: true,
      ruleToc: BookTocRule(
        chapterList: '#chapters li a',
        chapterName: 'text',
        chapterUrl: 'href',
      ),
    );
    final entries = [
      for (final id in ['a', 'b', 'c'])
        Book(
          id: id,
          title: id,
          author: '',
          mediaType: BookMediaType.text,
          sourceUrl: source.url,
          originUrl: source.url,
          bookUrl: source.url + '/book/$id',
          tocUrl: source.url + '/toc/$id',
        ),
    ];
    for (final book in entries) {
      await books.upsertBook(book);
    }
    final service = OnlineBookService(
      bookRepo: books,
      chapterRepo: SqliteChapterRepository(db),
      sourceRepo: _ExactOnlySources(source),
      replaceRuleRepo: InMemoryReplaceRuleRepository(),
      router: SourceExecutorRouter(
        localExecutor: LocalRuleExecutor(httpClient: fixture),
      ),
      sourceSettings: const SourceSettings(updateConcurrency: 16),
    );
    Future<void> tick() async {
      for (var i = 0; i < 4; i++) {
        await Future<void>.delayed(Duration.zero);
      }
    }

    final active = <String?>[];
    final firstFrame = Completer<void>();
    final refresh = service.refreshAllOnlineBooksToc(
      [...entries, entries.first],
      onActiveBook: (id) async {
        active.add(id);
        if (id == 'a') await firstFrame.future;
      },
    );
    expect(
      identical(refresh, service.refreshAllOnlineBooksToc(entries)),
      isTrue,
    );
    expect(
      (await service.refreshAllOnlineBooksToc(
        entries,
        automatic: true,
      )).succeeded,
      0,
    );
    await tick();
    expect(active, ['a']);
    expect(fixture.started, isEmpty);
    firstFrame.complete();
    await tick();
    expect(fixture.started, ['a']);
    fixture.finish('a', fail: true);
    await tick();
    expect(fixture.started, ['a', 'b']);
    fixture.finish('b');
    await tick();
    expect(fixture.started, ['a', 'b', 'c']);
    fixture.finish('c');
    final report = await refresh;
    expect(report.succeeded, 2);
    expect(report.issues.keys, ['a']);
    expect(report.issues['a']?.kind, TocRefreshFailure.http);
    expect(report.issues['a']?.httpStatus, 500);
    expect(active, ['a', 'b', 'c', null]);
  });

  test('missing and empty sources preserve existing chapters', () async {
    final db = LegadoDatabase.openInMemory();
    addTearDown(db.dispose);
    final books = SqliteBookRepository(db);
    final chapters = SqliteChapterRepository(db);
    const source = BookSource(
      url: 'https://empty.example',
      name: 'Empty fixture',
      ruleToc: BookTocRule(chapterList: '#none li', chapterName: 'text'),
    );
    final empty = Book(
      id: 'empty',
      title: 'Empty response',
      author: '',
      mediaType: BookMediaType.text,
      sourceUrl: source.url,
      tocUrl: 'https://empty.example/toc',
    );
    final missing = empty.copyWith(
      id: 'missing',
      title: 'Missing source',
      sourceUrl: 'https://deleted.example',
      originName: 'Deleted source',
    );
    for (final book in [empty, missing]) {
      await books.upsertBook(book);
      await chapters.replaceChapters(book.id, [
        BookChapter(
          id: book.id + ':0',
          bookId: book.id,
          index: 0,
          title: 'Saved chapter',
          url: 'https://fixture.example/1',
          content: 'Saved body',
        ),
      ]);
    }
    final service = OnlineBookService(
      bookRepo: books,
      chapterRepo: chapters,
      sourceRepo: InMemoryBookSourceRepository(initialSources: [source]),
      replaceRuleRepo: InMemoryReplaceRuleRepository(),
      router: SourceExecutorRouter(
        localExecutor: LocalRuleExecutor(httpClient: _TocFixture()),
      ),
    );
    final report = await service.refreshAllOnlineBooksToc([empty, missing]);
    expect(report.succeeded, 0);
    expect(report.issues[empty.id]?.kind, TocRefreshFailure.emptyDirectory);
    expect(report.issues[missing.id]?.kind, TocRefreshFailure.sourceMissing);
    for (final book in [empty, missing]) {
      expect(await chapters.getChapterContent(book.id, 0), 'Saved body');
    }
  });

  for (final withDetails in [false, true]) {
    test(
      'online ${withDetails ? 'details and ' : ''}TOC refresh preserves cached content after reorder',
      () async {
        final db = LegadoDatabase.openInMemory();
        addTearDown(db.dispose);
        final books = SqliteBookRepository(db);
        final chapters = SqliteChapterRepository(db);
        final fixture = _TocFixture();
        const source = BookSource(
          url: 'https://toc.example',
          name: 'Fixture TOC',
          ruleToc: BookTocRule(
            chapterList: '#chapters li a',
            chapterName: 'text',
            chapterUrl: 'href',
          ),
          ruleContent: BookContentRule(content: '#body@text'),
        );
        const book = Book(
          id: 'toc-regression',
          title: 'Fixture title',
          author: 'Fixture author',
          mediaType: BookMediaType.text,
          isLocal: false,
          originUrl: 'https://toc.example',
          originName: 'Fixture TOC',
          sourceUrl: 'https://toc.example',
          bookUrl: 'https://toc.example/book',
          tocUrl: 'https://toc.example/toc',
        );
        await books.upsertBook(book);
        final service = OnlineBookService(
          bookRepo: books,
          chapterRepo: chapters,
          sourceRepo: _ExactOnlySources(source),
          replaceRuleRepo: InMemoryReplaceRuleRepository(),
          router: SourceExecutorRouter(
            localExecutor: LocalRuleExecutor(httpClient: fixture),
          ),
        );
        final before = await service.refreshBookToc(book);
        expect(before.chapters.map((entry) => entry.title), ['old-a', 'old-b']);
        expect(
          await service.loadChapterContent(
            book,
            before.chapters[1],
            applyReplaceRules: false,
          ),
          'body-old-b',
        );
        fixture.chapters = ['inserted', 'old-a', 'old-b'];
        final after = await (withDetails
            ? service.refreshBookDetailAndToc(book)
            : service.refreshBookToc(book));
        expect(after.chapters.map((entry) => entry.title), [
          'inserted',
          'old-a',
          'old-b',
        ]);
        fixture.offline = true;
        expect(await chapters.getChapterContent(book.id, 0), isNull);
        expect(await chapters.getChapterContent(book.id, 1), isNull);
        expect(
          await service.loadChapterContent(
            book,
            after.chapters[2],
            applyReplaceRules: false,
          ),
          'body-old-b',
        );

        fixture.offline = false;
        fixture.emptyChapter = true;
        await expectLater(
          service.loadChapterContent(
            book,
            after.chapters.first,
            applyReplaceRules: false,
          ),
          throwsStateError,
        );
        expect(await chapters.getChapterContent(book.id, 0), isNull);
      },
    );
  }
}
