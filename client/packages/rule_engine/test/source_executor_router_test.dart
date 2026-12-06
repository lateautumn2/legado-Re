import 'package:core_domain/core_domain.dart';
import 'package:rule_engine/rule_engine.dart';
import 'package:test/test.dart';

class _FakeExecutor implements SourceExecutor {
  _FakeExecutor({
    required this.origin,
    this.throwUnsupportedOnSearch = false,
  });

  @override
  final RuleExecutionOrigin origin;
  final bool throwUnsupportedOnSearch;

  @override
  Future<List<SearchResultItem>> search(
    BookSource source,
    String keyword, {
    int page = 1,
  }) async {
    if (throwUnsupportedOnSearch) {
      throw const UnsupportedRuleException('Rhino java.lang reflection');
    }
    return <SearchResultItem>[
      SearchResultItem(
        title: '$keyword ($origin)',
        author: '测试作者',
        bookUrl: 'https://book.example/1',
        sourceUrl: source.url,
      ),
    ];
  }

  @override
  Future<List<SearchResultItem>> explore(
    BookSource source,
    String exploreUrl, {
    int page = 1,
  }) async =>
      const <SearchResultItem>[];

  @override
  Future<Book> getBookInfo(BookSource source, String bookUrl) async => Book(
        id: bookUrl,
        title: 'Book',
        author: 'Author',
        mediaType: BookMediaType.text,
      );

  @override
  Future<List<BookChapter>> getChapterList(BookSource source, Book book) async =>
      const <BookChapter>[];

  @override
  Future<String> getContent(
    BookSource source,
    Book book,
    BookChapter chapter,
  ) async =>
      'content';
}

void main() {
  group('SourceExecutorRouter', () {
    test('localOnly uses local executor directly', () async {
      final router = SourceExecutorRouter(
        localExecutor: _FakeExecutor(origin: RuleExecutionOrigin.local),
        remoteExecutor: _FakeExecutor(origin: RuleExecutionOrigin.remoteProxy),
        isRemoteAvailable: true,
      );
      const source = BookSource(
        url: 'https://a.test',
        name: 'Local Source',
        executionPolicy: SourceExecutionPolicy.localOnly,
      );

      final result = await router.search(source, '三体');
      expect(result.origin, RuleExecutionOrigin.local);
      expect(result.data, hasLength(1));
    });

    test('remoteOnly requires available remote executor', () async {
      final unavailableRouter = SourceExecutorRouter(
        localExecutor: _FakeExecutor(origin: RuleExecutionOrigin.local),
      );
      const source = BookSource(
        url: 'https://r.test',
        name: 'Remote Source',
        executionPolicy: SourceExecutionPolicy.remoteOnly,
      );

      expect(
        () => unavailableRouter.search(source, '三体'),
        throwsA(isA<RemoteExecutorUnavailableException>()),
      );

      final availableRouter = SourceExecutorRouter(
        localExecutor: _FakeExecutor(origin: RuleExecutionOrigin.local),
        remoteExecutor: _FakeExecutor(origin: RuleExecutionOrigin.remoteProxy),
        isRemoteAvailable: true,
      );
      final result = await availableRouter.search(source, '三体');
      expect(result.origin, RuleExecutionOrigin.remoteProxy);
    });

    test('preferLocalFallbackRemote uses local when supported', () async {
      final router = SourceExecutorRouter(
        localExecutor: _FakeExecutor(origin: RuleExecutionOrigin.local),
        remoteExecutor: _FakeExecutor(origin: RuleExecutionOrigin.remoteProxy),
        isRemoteAvailable: true,
      );
      const source = BookSource(
        url: 'https://hybrid.test',
        name: 'Hybrid Source',
        executionPolicy: SourceExecutionPolicy.preferLocalFallbackRemote,
      );

      final result = await router.search(source, '诡秘');
      expect(result.origin, RuleExecutionOrigin.local);
    });

    test(
      'preferLocalFallbackRemote falls back to remote on UnsupportedRuleException',
      () async {
        final router = SourceExecutorRouter(
          localExecutor: _FakeExecutor(
            origin: RuleExecutionOrigin.local,
            throwUnsupportedOnSearch: true,
          ),
          remoteExecutor: _FakeExecutor(origin: RuleExecutionOrigin.remoteProxy),
          isRemoteAvailable: true,
        );
        const source = BookSource(
          url: 'https://hybrid.test',
          name: 'Hybrid Source',
          executionPolicy: SourceExecutionPolicy.preferLocalFallbackRemote,
        );

        final result = await router.search(source, '诡秘');
        expect(result.origin, RuleExecutionOrigin.remoteProxy);
      },
    );

    test(
      'preferLocalFallbackRemote rethrows UnsupportedRuleException when remote unavailable',
      () async {
        final router = SourceExecutorRouter(
          localExecutor: _FakeExecutor(
            origin: RuleExecutionOrigin.local,
            throwUnsupportedOnSearch: true,
          ),
          isRemoteAvailable: false,
        );
        const source = BookSource(
          url: 'https://hybrid.test',
          name: 'Hybrid Source',
          executionPolicy: SourceExecutionPolicy.preferLocalFallbackRemote,
        );

        expect(
          () => router.search(source, '诡秘'),
          throwsA(isA<UnsupportedRuleException>()),
        );
      },
    );
  });
}
