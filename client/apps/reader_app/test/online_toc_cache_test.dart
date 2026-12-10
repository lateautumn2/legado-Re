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

void main() {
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
          sourceRepo: InMemoryBookSourceRepository(initialSources: [source]),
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
