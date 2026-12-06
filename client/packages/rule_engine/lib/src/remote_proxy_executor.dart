import 'package:core_domain/core_domain.dart';
import 'package:core_network/core_network.dart';
import 'package:rule_engine/src/source_executor.dart';

/// Reserved executor for forwarding complex Rhino / anti-bot book sources
/// to a lightweight self-hosted parser service.
class RemoteProxyExecutor implements SourceExecutor {
  const RemoteProxyExecutor({
    required this.endpoint,
    required this.httpClient,
  });

  final String endpoint;
  final HttpClientPort httpClient;

  bool get isConfigured => endpoint.trim().isNotEmpty;

  @override
  RuleExecutionOrigin get origin => RuleExecutionOrigin.remoteProxy;

  @override
  Future<List<SearchResultItem>> search(
    BookSource source,
    String keyword, {
    int page = 1,
  }) async {
    _ensureConfigured();
    throw UnimplementedError(
      'RemoteProxyExecutor.search will connect to $endpoint in follow-up phase',
    );
  }

  @override
  Future<List<SearchResultItem>> explore(
    BookSource source,
    String exploreUrl, {
    int page = 1,
  }) async {
    _ensureConfigured();
    throw UnimplementedError(
      'RemoteProxyExecutor.explore will connect to $endpoint in follow-up phase',
    );
  }

  @override
  Future<Book> getBookInfo(BookSource source, String bookUrl) async {
    _ensureConfigured();
    throw UnimplementedError(
      'RemoteProxyExecutor.getBookInfo will connect to $endpoint in follow-up phase',
    );
  }

  @override
  Future<List<BookChapter>> getChapterList(BookSource source, Book book) async {
    _ensureConfigured();
    throw UnimplementedError(
      'RemoteProxyExecutor.getChapterList will connect to $endpoint in follow-up phase',
    );
  }

  @override
  Future<String> getContent(
    BookSource source,
    Book book,
    BookChapter chapter,
  ) async {
    _ensureConfigured();
    throw UnimplementedError(
      'RemoteProxyExecutor.getContent will connect to $endpoint in follow-up phase',
    );
  }

  void _ensureConfigured() {
    if (!isConfigured) {
      throw const RemoteExecutorUnavailableException(
        'Remote parser endpoint is not configured',
      );
    }
  }
}
