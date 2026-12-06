import 'package:core_domain/core_domain.dart';
import 'package:rule_engine/src/source_executor.dart';

class SourceExecutorRouter {
  const SourceExecutorRouter({
    required this.localExecutor,
    this.remoteExecutor,
    this.isRemoteAvailable = false,
  });

  final SourceExecutor localExecutor;
  final SourceExecutor? remoteExecutor;
  final bool isRemoteAvailable;

  Future<RuleExecutionResult<List<SearchResultItem>>> search(
    BookSource source,
    String keyword, {
    int page = 1,
  }) {
    return _dispatch(
      source,
      (executor) => executor.search(source, keyword, page: page),
    );
  }

  Future<RuleExecutionResult<List<SearchResultItem>>> explore(
    BookSource source,
    String exploreUrl, {
    int page = 1,
  }) {
    return _dispatch(
      source,
      (executor) => executor.explore(source, exploreUrl, page: page),
    );
  }

  Future<RuleExecutionResult<Book>> getBookInfo(
    BookSource source,
    String bookUrl,
  ) {
    return _dispatch(
      source,
      (executor) => executor.getBookInfo(source, bookUrl),
    );
  }

  Future<RuleExecutionResult<List<BookChapter>>> getChapterList(
    BookSource source,
    Book book,
  ) {
    return _dispatch(
      source,
      (executor) => executor.getChapterList(source, book),
    );
  }

  Future<RuleExecutionResult<String>> getContent(
    BookSource source,
    Book book,
    BookChapter chapter,
  ) {
    return _dispatch(
      source,
      (executor) => executor.getContent(source, book, chapter),
    );
  }

  Future<RuleExecutionResult<T>> _dispatch<T>(
    BookSource source,
    Future<T> Function(SourceExecutor executor) action,
  ) async {
    switch (source.executionPolicy) {
      case SourceExecutionPolicy.localOnly:
        final data = await action(localExecutor);
        return RuleExecutionResult<T>(
          data: data,
          origin: localExecutor.origin,
        );
      case SourceExecutionPolicy.remoteOnly:
        final remote = _requireRemote();
        final data = await action(remote);
        return RuleExecutionResult<T>(
          data: data,
          origin: remote.origin,
        );
      case SourceExecutionPolicy.preferLocalFallbackRemote:
        try {
          final data = await action(localExecutor);
          return RuleExecutionResult<T>(
            data: data,
            origin: localExecutor.origin,
          );
        } on UnsupportedRuleException {
          final remote = remoteExecutor;
          if (remote != null && isRemoteAvailable) {
            final data = await action(remote);
            return RuleExecutionResult<T>(
              data: data,
              origin: remote.origin,
            );
          }
          rethrow;
        }
    }
  }

  SourceExecutor _requireRemote() {
    final remote = remoteExecutor;
    if (remote == null || !isRemoteAvailable) {
      throw const RemoteExecutorUnavailableException(
        'Source requires remote parser proxy, but none is configured',
      );
    }
    return remote;
  }
}
