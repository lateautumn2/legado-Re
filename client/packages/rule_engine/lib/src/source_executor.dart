import 'package:core_domain/core_domain.dart';

class SearchResultItem {
  const SearchResultItem({
    required this.title,
    required this.author,
    required this.bookUrl,
    required this.sourceUrl,
    this.coverUrl,
    this.latestChapter = '',
    this.intro = '',
    this.kind = '',
    this.wordCount = '',
  });

  final String title;
  final String author;
  final String bookUrl;
  final String sourceUrl;
  final String? coverUrl;
  final String latestChapter;
  final String intro;
  final String kind;
  final String wordCount;
}

enum RuleExecutionOrigin {
  local,
  remoteProxy,
}

class RuleExecutionResult<T> {
  const RuleExecutionResult({
    required this.data,
    required this.origin,
  });

  final T data;
  final RuleExecutionOrigin origin;
}

class TocHttpStatusException implements Exception {
  const TocHttpStatusException(this.statusCode);

  final int statusCode;

  @override
  String toString() => '书源返回 HTTP $statusCode，无法获取目录';
}

class UnsupportedRuleException implements Exception {
  const UnsupportedRuleException(this.message);

  final String message;

  @override
  String toString() => 'UnsupportedRuleException: $message';
}

class RemoteExecutorUnavailableException implements Exception {
  const RemoteExecutorUnavailableException(this.message);

  final String message;

  @override
  String toString() => 'RemoteExecutorUnavailableException: $message';
}

abstract interface class SourceExecutor {
  RuleExecutionOrigin get origin;

  Future<List<SearchResultItem>> search(
    BookSource source,
    String keyword, {
    int page = 1,
  });

  Future<List<SearchResultItem>> explore(
    BookSource source,
    String exploreUrl, {
    int page = 1,
  });

  Future<Book> getBookInfo(BookSource source, String bookUrl);

  Future<List<BookChapter>> getChapterList(BookSource source, Book book);

  Future<String> getContent(
    BookSource source,
    Book book,
    BookChapter chapter,
  );
}
