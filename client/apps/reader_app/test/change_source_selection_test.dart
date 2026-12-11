import 'package:core_domain/core_domain.dart';
import 'package:core_network/core_network.dart';
import 'package:core_storage/core_storage.dart';
import 'package:design_system/design_system.dart';
import 'package:feature_bookshelf/feature_bookshelf.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reader_app/app/online_book_service.dart';
import 'package:rule_engine/rule_engine.dart';

const current = Book(
  id: 'shelf-id',
  title: '明朝那些事儿',
  author: '当年明月',
  mediaType: BookMediaType.text,
  sourceUrl: 'https://original.example',
  originUrl: 'https://original.example/book',
  originName: '原书源',
  latestChapterTitle: '第十章 旧源更新',
  bookUrl: 'https://original.example/book',
  currentChapterIndex: 0,
  currentChapterTitle: '第二章',
  currentPageIndex: 3,
  progress: .4,
);

const oldChapter = BookChapter(
  id: 'old',
  bookId: 'shelf-id',
  index: 0,
  title: '第二章',
  url: 'https://original.example/old',
  content: '旧书源正文',
);

const exact = BookSourceCandidate(
  title: '《明朝那些事儿》',
  author: '作者：当年明月',
  sourceName: '同书新源',
  latestChapter: '第十二章 新源更新',
  intro: '用于比较不同版本的书籍简介。',
  coverUrl: 'https://new.example/cover.jpg',
  sourceUrl: 'https://new.example',
  bookUrl: 'https://new.example/book',
);

const different = BookSourceCandidate(
  title: '明朝那些事儿',
  author: '另一位作者',
  sourceName: '同名书源',
  sourceUrl: 'https://new.example',
  bookUrl: 'https://new.example/other',
);

const similar = BookSourceCandidate(
  title: '明朝那些事儿续篇',
  author: '当年明月',
  sourceName: '近似书源',
  sourceUrl: 'https://new.example',
  bookUrl: 'https://new.example/sequel',
);

const source = BookSource(
  name: '同书新源',
  url: 'https://new.example',
  searchUrl: '/search?q={{key}}',
  ruleSearch: BookSearchRule(
    bookList: '.result',
    name: 'a@text',
    author: 'span@text',
    coverUrl: 'img@src',
    intro: 'p@text',
    lastChapter: 'em@text',
    bookUrl: 'a@href',
  ),
  ruleToc: BookTocRule(
    chapterList: '#toc a',
    chapterName: 'text',
    chapterUrl: 'href',
  ),
  ruleContent: BookContentRule(content: '#body@text'),
);

class _Mock implements HttpClientPort {
  bool bodyWorks = true;
  final paths = <String>[];

  @override
  Future<NetworkResponse> send(NetworkRequest request) async {
    final url = Uri.parse(request.url);
    paths.add(url.path);
    final html = switch (url.path) {
      '/search' =>
        '''
        <div class="result"><a href="/book">《明朝那些事儿》</a><span>当年明月</span><img src="/cover.jpg"><p>完整简介</p><em>第十二章</em></div>
        <div class="result"><a href="/other">明朝那些事儿</a><span>另一位作者</span></div>
        <div class="result"><a href="/sequel">明朝那些事儿续篇</a><span>当年明月</span></div>
        <div class="result"><a href="/noise">遮天</a><span>辰东</span></div>
        <div class="result"><a href="/book">《明朝那些事儿》</a><span class="duplicate">当年明月</span></div>
      ''',
      '/book' =>
        '<section id="toc"><a href="/chapter-one">第一章</a><a href="/chapter-two">第二章</a></section>',
      '/chapter-two' => bodyWorks ? '<article id="body">第二章正文</article>' : '',
      _ => '',
    };
    return NetworkResponse(statusCode: 200, body: html, finalUrl: request.url);
  }
}

void main() {
  test(
    'source+book URL identify the current edition, author and title define tabs',
    () {
      expect(exact.matchFor(current), ChangeSourceMatch.exact);
      expect(different.matchFor(current), ChangeSourceMatch.differentAuthor);
      expect(similar.matchFor(current), ChangeSourceMatch.similarTitle);
      expect(exact.isCurrentFor(current), isFalse);
      expect(
        const BookSourceCandidate(
          sourceUrl: 'https://original.example',
          sourceName: '书源改名',
          bookUrl: 'https://original.example/book#top',
        ).isCurrentFor(current),
        isTrue,
      );
      expect(
        const BookSourceCandidate(
          sourceUrl: 'https://original.example',
          sourceName: '原书源',
          bookUrl: 'https://original.example/another-edition',
        ).isCurrentFor(current),
        isFalse,
      );
    },
  );

  test(
    'candidate search keeps raw editions; failing new content leaves current source intact',
    () async {
      final net = _Mock();
      final books = InMemoryBookRepository(initialBooks: [current]);
      final chapters = InMemoryChapterRepository(
        initialChapters: {
          current.id: [oldChapter],
        },
      );
      final service = OnlineBookService(
        bookRepo: books,
        chapterRepo: chapters,
        sourceRepo: InMemoryBookSourceRepository(initialSources: [source]),
        replaceRuleRepo: InMemoryReplaceRuleRepository(),
        router: SourceExecutorRouter(
          localExecutor: LocalRuleExecutor(httpClient: net),
        ),
      );
      final candidates = await service.findChangeSourceCandidates(current);
      expect(candidates.map((item) => item.bookUrl), [
        exact.bookUrl,
        different.bookUrl,
        similar.bookUrl,
      ]);
      expect(
        candidates.map((item) => item.matchFor(current)),
        ChangeSourceMatch.values,
      );
      expect(candidates.first.coverUrl, 'https://new.example/cover.jpg');
      expect(candidates.first.intro, '完整简介');
      expect(candidates.first.latestChapter, '第十二章');
      net.bodyWorks = false;
      await expectLater(
        service.changeBookSource(current, candidates.first, saveOnShelf: true),
        throwsA(anything),
      );
      expect(
        (await books.getBookById(current.id))!.sourceUrl,
        current.sourceUrl,
      );
      expect(
        await chapters.getChapterContent(current.id, 0),
        oldChapter.content,
      );
      net.bodyWorks = true;
      final switched = await service.changeBookSource(
        current,
        candidates.first,
        saveOnShelf: true,
      );
      expect(switched.book.id, current.id);
      expect(switched.book.title, current.title);
      expect(switched.book.currentChapterIndex, 1);
      expect(switched.book.currentPageIndex, 3);
      expect(switched.book.sourceUrl, source.url);
      expect(net.paths.last, '/chapter-two');
      expect(await chapters.getChapterContent(current.id, 1), '第二章正文');
    },
  );

  testWidgets('详情的换源浮层有三个标签，非精确项需确认', (tester) async {
    tester.view.physicalSize = const Size(320, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    BookSourceCandidate? chosen;
    await tester.pumpWidget(
      MaterialApp(
        home: BookInfoScreen(
          initialBook: current,
          initialChapters: const [oldChapter],
          isInBookshelf: true,
          onLoadCandidates: (_) async => [
            const BookSourceCandidate(
              title: '明朝那些事儿',
              author: '当年明月',
              sourceName: '不应列出的原书源',
              sourceUrl: 'https://original.example',
              bookUrl: 'https://original.example/book',
            ),
            exact,
            exact,
            different,
            similar,
          ],
          onSwitchSource: (book, candidate) async {
            chosen = candidate;
            return (book: book, chapters: const [oldChapter]);
          },
        ),
      ),
    );
    await tester.tap(find.text('换源'));
    await tester.pumpAndSettle();
    expect(find.text('匹配书籍'), findsOneWidget);
    expect(find.text('不同作者'), findsOneWidget);
    expect(find.text('相似名称'), findsOneWidget);
    expect(find.text('当前书源：原书源 · 当年明月'), findsOneWidget);
    expect(find.text('最新：第十章 旧源更新'), findsOneWidget);
    final card = find.byType(BookSearchResultCard);
    expect(card, findsOneWidget);
    expect(find.text('同书新源'), findsOneWidget);
    expect(find.text('最新: 第十二章 新源更新'), findsOneWidget);
    expect(find.text(exact.intro), findsOneWidget);
    expect(tester.widget<BookSearchResultCard>(card).title, exact.title);
    final cover = find.descendant(
      of: card,
      matching: find.byType(MinimalBookCover),
    );
    expect(tester.widget<MinimalBookCover>(cover).coverUrl, exact.coverUrl);
    expect(
      find.descendant(of: cover, matching: find.byType(Image)),
      findsOneWidget,
    );
    expect(find.text('不应列出的原书源'), findsNothing);
    expect(
      tester
          .widgetList<MinimalFlatTab>(find.byType(MinimalFlatTab))
          .map((tab) => tab.count),
      ['1', '1', '1'],
    );
    await tester.tap(find.text('不同作者'));
    await tester.pumpAndSettle();
    expect(find.text('另一位作者'), findsOneWidget);
    expect(find.text('同名书源'), findsOneWidget);
    expect(find.text('最新: 第十二章 新源更新'), findsNothing);
    await tester.tap(card);
    await tester.pumpAndSettle();
    expect(find.text('确认换源'), findsOneWidget);
    expect(find.textContaining('书源：同名书源' + '\n\n'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(chosen, isNull);
    await tester.tap(find.text('相似名称'));
    await tester.pumpAndSettle();
    await tester.tap(card);
    await tester.pumpAndSettle();
    await tester.tap(find.text('确认切换'));
    await tester.pumpAndSettle();
    expect(chosen, same(similar));
  });
}
