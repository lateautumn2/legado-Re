import 'package:core_domain/core_domain.dart';
import 'package:core_network/core_network.dart';
import 'package:rule_engine/src/source_executor.dart';

/// Pure-Dart + QuickJS local rule executor skeleton (implemented in M3).
class LocalRuleExecutor implements SourceExecutor {
  const LocalRuleExecutor({HttpClientPort? httpClient})
      : _httpClient = httpClient;

  // Reserved for M3 HTML / JSON / JS fetch pipeline.
  // ignore: unused_field
  final HttpClientPort? _httpClient;

  @override
  RuleExecutionOrigin get origin => RuleExecutionOrigin.local;

  @override
  Future<List<SearchResultItem>> search(
    BookSource source,
    String keyword, {
    int page = 1,
  }) async {
    throw UnsupportedRuleException(
      'LocalRuleExecutor.search is scheduled for M3 (${source.name})',
    );
  }

  @override
  Future<List<SearchResultItem>> explore(
    BookSource source,
    String exploreUrl, {
    int page = 1,
  }) async {
    throw UnsupportedRuleException(
      'LocalRuleExecutor.explore is scheduled for M3 (${source.name})',
    );
  }

  @override
  Future<Book> getBookInfo(BookSource source, String bookUrl) async {
    throw UnsupportedRuleException(
      'LocalRuleExecutor.getBookInfo is scheduled for M3 (${source.name})',
    );
  }

  @override
  Future<List<BookChapter>> getChapterList(BookSource source, Book book) async {
    throw UnsupportedRuleException(
      'LocalRuleExecutor.getChapterList is scheduled for M3 (${source.name})',
    );
  }

  @override
  Future<String> getContent(
    BookSource source,
    Book book,
    BookChapter chapter,
  ) async {
    throw UnsupportedRuleException(
      'LocalRuleExecutor.getContent is scheduled for M3 (${source.name})',
    );
  }
}
