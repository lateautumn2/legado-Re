import 'dart:convert';

import 'package:core_domain/core_domain.dart';
import 'package:core_network/core_network.dart';
import 'package:core_storage/core_storage.dart';
import 'package:feature_discover/feature_discover.dart';
import 'package:rule_engine/rule_engine.dart';

class OnlineBookService {
  const OnlineBookService({
    required BookRepository bookRepo,
    required ChapterRepository chapterRepo,
    required BookSourceRepository sourceRepo,
    required ReplaceRuleRepository replaceRuleRepo,
    required SourceExecutorRouter router,
    HttpClientPort? httpClient,
    CookieStorePort? cookieStore,
    WebViewBridgePort? webViewBridge,
    QysgSourceExecutorPort? qysgExecutor,
    HostUserAgentStore? userAgentStore,
    ReplaceRuleEngine replaceEngine = const ReplaceRuleEngine(),
  })  : _bookRepo = bookRepo,
        _chapterRepo = chapterRepo,
        _sourceRepo = sourceRepo,
        _replaceRuleRepo = replaceRuleRepo,
        _router = router,
        _httpClient = httpClient,
        _cookieStore = cookieStore,
        _webViewBridge = webViewBridge,
        _qysgExecutor = qysgExecutor,
        _userAgentStore = userAgentStore,
        _replaceEngine = replaceEngine;

  final BookRepository _bookRepo;
  final ChapterRepository _chapterRepo;
  final BookSourceRepository _sourceRepo;
  final ReplaceRuleRepository _replaceRuleRepo;
  final SourceExecutorRouter _router;
  final HttpClientPort? _httpClient;
  final CookieStorePort? _cookieStore;
  final WebViewBridgePort? _webViewBridge;
  final QysgSourceExecutorPort? _qysgExecutor;
  final HostUserAgentStore? _userAgentStore;
  final ReplaceRuleEngine _replaceEngine;

  static const List<ReplaceRule> _defaultCleanupRules = <ReplaceRule>[
    ReplaceRule(
      id: 'default-whitespace',
      name: '清理多余空行',
      pattern: r'\n{3,}',
      replacement: '\n\n',
    ),
  ];

  DiscoverSearchBook _mapResult(SearchResultItem item, String sourceName) {
    return DiscoverSearchBook(
      title: item.title,
      author: item.author,
      bookUrl: item.bookUrl,
      sourceUrl: item.sourceUrl,
      sourceName: sourceName,
      coverUrl: item.coverUrl,
      latestChapter: item.latestChapter,
      intro: item.intro,
      kind: item.kind,
      wordCount: item.wordCount,
    );
  }

  Future<List<DiscoverSearchBook>> exploreSource(
    BookSource source,
    String exploreUrl, {
    int page = 1,
  }) async {
    final timeout = source.isQysg
        ? const Duration(seconds: 120)
        : const Duration(seconds: 30);
    final result = await _router
        .explore(source, exploreUrl, page: page)
        .timeout(timeout);
    return result.data
        .map((item) => _mapResult(item, source.name))
        .toList(growable: false);
  }

  Future<List<AggregatedSearchBook>> searchAcrossEnabledSources(
    String keyword, {
    String? groupFilter,
  }) async {
    final trimmed = keyword.trim();
    if (trimmed.isEmpty) {
      return const <AggregatedSearchBook>[];
    }

    final sources = await _sourceRepo.listSources();
    final activeSearchSources = sources
        .where(
          (source) =>
              source.enabled &&
              source.searchUrl != null &&
              source.searchUrl!.trim().isNotEmpty &&
              (groupFilter == null || source.group == groupFilter),
        )
        .take(15)
        .toList(growable: false);

    if (activeSearchSources.isEmpty) {
      return const <AggregatedSearchBook>[];
    }

    final perSourceFutures = activeSearchSources.map((source) async {
      try {
        final result = await _router
            .search(source, trimmed)
            .timeout(const Duration(seconds: 12));
        return result.data
            .map((item) => _mapResult(item, source.name))
            .toList(growable: false);
      } catch (_) {
        return const <DiscoverSearchBook>[];
      }
    });

    final nested = await Future.wait(perSourceFutures);
    final rawItems = nested.expand((list) => list).toList(growable: false);
    final grouped = <String, List<DiscoverSearchBook>>{};

    for (final item in rawItems) {
      final key =
          '${item.title.trim().toLowerCase()}|${item.author.trim().toLowerCase()}';
      grouped.putIfAbsent(key, () => <DiscoverSearchBook>[]).add(item);
    }

    final aggregated = grouped.values
        .map(
          (candidates) => AggregatedSearchBook(
            primary: candidates.first,
            candidates: List<DiscoverSearchBook>.unmodifiable(candidates),
          ),
        )
        .toList();

    aggregated.sort((a, b) => b.candidates.length.compareTo(a.candidates.length));
    return aggregated;
  }

  Future<({Book book, List<BookChapter> chapters})> fetchBookDetailsAndChapters(
    DiscoverSearchBook item,
  ) async {
    final source = await _findSourceByUrlOrName(
      sourceUrl: item.sourceUrl,
      sourceName: item.sourceName,
    );

    final initialMedia = switch (source?.type) {
      BookSourceType.manga => BookMediaType.manga,
      BookSourceType.audio => BookMediaType.audio,
      BookSourceType.video => BookMediaType.video,
      _ => BookMediaType.text,
    };

    var book = Book(
      id: _fallbackOnlineId(item.sourceUrl, item.bookUrl),
      title: item.title,
      author: item.author,
      mediaType: initialMedia,
      coverUrl: item.coverUrl,
      originUrl: item.bookUrl,
      originName: item.sourceName,
      latestChapterTitle: item.latestChapter,
      lastReadAtEpochMs: DateTime.now().millisecondsSinceEpoch,
      isLocal: false,
      intro: item.intro,
      kind: item.kind,
      bookUrl: item.bookUrl,
      sourceUrl: item.sourceUrl,
      tocUrl: item.bookUrl,
    );

    var chapters = const <BookChapter>[];
    Object? infoError;
    Object? tocError;
    if (source != null) {
      if (source.isQysg || source.ruleBookInfo != null) {
        try {
          final infoResult = await _router.getBookInfo(source, item.bookUrl);
          final info = infoResult.data;
          book = info.copyWith(
            id: book.id,
            title: info.title == '未命名书籍' || info.title.trim().isEmpty
                ? item.title
                : info.title,
            author: info.author == '未知作者' || info.author.trim().isEmpty
                ? item.author
                : info.author,
            coverUrl: (info.coverUrl != null && info.coverUrl!.trim().isNotEmpty)
                ? info.coverUrl
                : item.coverUrl,
            latestChapterTitle: info.latestChapterTitle.isEmpty
                ? item.latestChapter
                : info.latestChapterTitle,
            intro: info.intro.isEmpty ? item.intro : info.intro,
            kind: info.kind.isEmpty ? item.kind : info.kind,
            bookUrl: info.bookUrl.isEmpty ? item.bookUrl : info.bookUrl,
            sourceUrl: info.sourceUrl.isEmpty ? item.sourceUrl : info.sourceUrl,
            originUrl: info.originUrl.isEmpty ? item.bookUrl : info.originUrl,
            originName:
                info.originName.isEmpty ? item.sourceName : info.originName,
            tocUrl: info.tocUrl.isEmpty ? book.tocUrl : info.tocUrl,
          );
        } on AntiBotChallengeException {
          rethrow;
        } catch (error) {
          infoError = error;
        }
      }

      if (source.isQysg || source.ruleToc != null) {
        try {
          final tocBook = book.tocUrl.isNotEmpty
              ? book
              : book.copyWith(tocUrl: item.bookUrl);
          final tocResult = await _router.getChapterList(source, tocBook);
          chapters = tocResult.data
              .map((ch) => ch.copyWith(bookId: book.id))
              .toList(growable: false);
        } on AntiBotChallengeException {
          rethrow;
        } catch (error) {
          tocError = error;
        }
      }
    }

    if (chapters.isEmpty && tocError != null) {
      Error.throwWithStackTrace(tocError, StackTrace.current);
    }
    if (chapters.isEmpty && infoError != null) {
      Error.throwWithStackTrace(infoError, StackTrace.current);
    }

    if (chapters.isNotEmpty) {
      book = book.copyWith(
        totalChapters: chapters.length,
        currentChapterTitle: book.currentChapterTitle.isEmpty
            ? chapters.first.title
            : book.currentChapterTitle,
        latestChapterTitle: chapters.last.title,
      );
    }
    return (book: book, chapters: chapters);
  }

  Future<void> addOrUpdateBookOnShelf(
    Book book,
    List<BookChapter> chapters,
  ) async {
    await _bookRepo.upsertBook(book);
    if (chapters.isNotEmpty) {
      await _chapterRepo.replaceChapters(book.id, chapters);
    }
  }

  static String _registrableDomain(String host) {
    final lower = host.trim().toLowerCase();
    if (lower.isEmpty || HostUserAgentStore.isIpOrLocalhost(lower)) {
      return lower;
    }
    final parts = lower.split('.');
    if (parts.length >= 2) {
      return '${parts[parts.length - 2]}.${parts.last}';
    }
    return lower;
  }

  Future<Book> addBookByUrl(String url) async {
    final sources = await _sourceRepo.listSources();
    final targetHost = (Uri.tryParse(url)?.host ?? '').toLowerCase();
    final targetRoot = _registrableDomain(targetHost);
    BookSource? matched;
    for (final s in sources) {
      if (!s.enabled) {
        continue;
      }
      final sHost = (Uri.tryParse(s.url)?.host ?? '').toLowerCase();
      final sRoot = _registrableDomain(sHost);
      if (url.startsWith(s.url) ||
          (targetHost.isNotEmpty && targetHost == sHost) ||
          (targetRoot.isNotEmpty && sRoot.isNotEmpty && targetRoot == sRoot)) {
        matched = s;
        break;
      }
    }
    if (matched == null) {
      throw StateError('未找到与链接域名匹配的已启用书源: $targetHost');
    }

    var book = await _router.getBookInfo(matched, url).then((r) => r.data);
    if (book.tocUrl.isEmpty) {
      book = book.copyWith(tocUrl: url);
    }
    var chapters = const <BookChapter>[];
    if (matched.isQysg || matched.ruleToc != null) {
      final tocRes = await _router.getChapterList(matched, book);
      chapters = tocRes.data
          .map((ch) => ch.copyWith(bookId: book.id))
          .toList(growable: false);
      if (chapters.isNotEmpty) {
        book = book.copyWith(
          totalChapters: chapters.length,
          currentChapterTitle: chapters.first.title,
          latestChapterTitle: chapters.last.title,
        );
      }
    }
    await addOrUpdateBookOnShelf(book, chapters);
    return book;
  }

  Future<({Book book, List<BookChapter> chapters})> refreshBookDetailAndToc(
    Book book,
  ) async {
    if (book.isLocal) {
      final existing = await _chapterRepo.listChapters(book.id);
      return (book: book, chapters: existing);
    }

    final source = await _findSourceByUrlOrName(
      sourceUrl: book.sourceUrl.isNotEmpty ? book.sourceUrl : book.originUrl,
      sourceName: book.originName,
    );
    if (source == null) {
      final existing = await _chapterRepo.listChapters(book.id);
      return (book: book, chapters: existing);
    }

    var updatedBook = book;
    final detailUrl = book.bookUrl.isNotEmpty ? book.bookUrl : book.originUrl;
    if ((source.isQysg || source.ruleBookInfo != null) &&
        detailUrl.isNotEmpty) {
      try {
        final infoRes = await _router.getBookInfo(source, detailUrl);
        final info = infoRes.data;
        updatedBook = updatedBook.copyWith(
          title: info.title == '未命名书籍' || info.title.trim().isEmpty
              ? updatedBook.title
              : info.title,
          author: info.author == '未知作者' || info.author.trim().isEmpty
              ? updatedBook.author
              : info.author,
          coverUrl: (info.coverUrl != null && info.coverUrl!.trim().isNotEmpty)
              ? info.coverUrl
              : updatedBook.coverUrl,
          intro: info.intro.isEmpty ? updatedBook.intro : info.intro,
          kind: info.kind.isEmpty ? updatedBook.kind : info.kind,
          tocUrl: info.tocUrl.isEmpty ? updatedBook.tocUrl : info.tocUrl,
          latestChapterTitle: info.latestChapterTitle.isEmpty
              ? updatedBook.latestChapterTitle
              : info.latestChapterTitle,
        );
      } on AntiBotChallengeException {
        rethrow;
      } catch (_) {
        // Keep existing detail metadata if detail rule fails while TOC works.
      }
    }

    var chapters = await _chapterRepo.listChapters(updatedBook.id);
    if (source.isQysg || source.ruleToc != null) {
      final effectiveTocBook = updatedBook.tocUrl.isNotEmpty
          ? updatedBook
          : updatedBook.copyWith(
              tocUrl: detailUrl,
            );
      final tocRes = await _router.getChapterList(source, effectiveTocBook);
      final parsed = tocRes.data
          .map((ch) => ch.copyWith(bookId: updatedBook.id))
          .toList(growable: false);
      if (parsed.isNotEmpty) {
        chapters = parsed;
        updatedBook = updatedBook.copyWith(
          totalChapters: chapters.length,
          latestChapterTitle: chapters.last.title,
          currentChapterTitle: updatedBook.currentChapterTitle.isEmpty
              ? chapters.first.title
              : updatedBook.currentChapterTitle,
        );
        await _chapterRepo.replaceChapters(updatedBook.id, chapters);
      }
    }
    await _bookRepo.upsertBook(updatedBook);
    return (book: updatedBook, chapters: chapters);
  }

  Future<({Book book, List<BookChapter> chapters})> refreshBookToc(
    Book book,
  ) async {
    if (book.isLocal) {
      final existing = await _chapterRepo.listChapters(book.id);
      return (book: book, chapters: existing);
    }

    final source = await _findSourceByUrlOrName(
      sourceUrl: book.sourceUrl.isNotEmpty ? book.sourceUrl : book.originUrl,
      sourceName: book.originName,
    );
    if (source == null || (!source.isQysg && source.ruleToc == null)) {
      final existing = await _chapterRepo.listChapters(book.id);
      return (book: book, chapters: existing);
    }

    final effectiveBook = book.tocUrl.isNotEmpty
        ? book
        : book.copyWith(
            tocUrl: book.bookUrl.isNotEmpty ? book.bookUrl : book.originUrl,
          );
    final result = await _router.getChapterList(source, effectiveBook);
    final chapters = result.data
        .map((ch) => ch.copyWith(bookId: book.id))
        .toList(growable: false);
    var updatedBook = book;
    if (chapters.isNotEmpty) {
      updatedBook = book.copyWith(
        totalChapters: chapters.length,
        latestChapterTitle: chapters.last.title,
        currentChapterTitle: book.currentChapterTitle.isEmpty
            ? chapters.first.title
            : book.currentChapterTitle,
      );
      await _chapterRepo.replaceChapters(book.id, chapters);
      await _bookRepo.upsertBook(updatedBook);
    }
    return (book: updatedBook, chapters: chapters);
  }

  Future<int> refreshAllOnlineBooksToc(List<Book> books) async {
    var updated = 0;
    for (final book in books) {
      if (book.isLocal) {
        continue;
      }
      try {
        await refreshBookToc(book);
        updated++;
      } catch (_) {
        // Continue checking remaining online books.
      }
    }
    return updated;
  }

  Future<List<BookChapter>> ensureChaptersLoaded(Book book) async {
    final existing = await _chapterRepo.listChapters(book.id);
    if (existing.isNotEmpty || book.isLocal) {
      return existing;
    }
    final refreshed = await refreshBookToc(book);
    return refreshed.chapters;
  }

  Future<String> loadChapterContent(
    Book book,
    BookChapter chapter, {
    required bool applyReplaceRules,
    bool forceRefresh = false,
  }) async {
    final rules = applyReplaceRules
        ? <ReplaceRule>[
            ...await _replaceRuleRepo.listRules(),
            ..._defaultCleanupRules,
          ]
        : const <ReplaceRule>[];
    final scopeUrl =
        book.sourceUrl.isNotEmpty ? book.sourceUrl : book.originUrl;

    if (!forceRefresh) {
      final cached =
          await _chapterRepo.getChapterContent(book.id, chapter.index);
      if (cached != null && cached.trim().isNotEmpty) {
        return applyReplaceRules
            ? _replaceEngine.apply(
                cached,
                rules,
                bookTitle: book.title,
                sourceUrl: scopeUrl,
              )
            : cached;
      }
    }

    if (book.isLocal) {
      final stored =
          await _chapterRepo.getChapterContent(book.id, chapter.index);
      final rawLocal = (stored != null && stored.trim().isNotEmpty)
          ? stored
          : (chapter.content ?? '本章暂无正文内容。');
      return applyReplaceRules
          ? _replaceEngine.apply(
              rawLocal,
              rules,
              bookTitle: book.title,
              sourceUrl: scopeUrl,
            )
          : rawLocal;
    }

    final source = await _findSourceByUrlOrName(
      sourceUrl: scopeUrl,
      sourceName: book.originName,
    );
    if (source == null) {
      if (forceRefresh) {
        throw StateError('未找到对应书源 (${book.originName})，无法加载章节内容。');
      }
      return '未找到对应书源 (${book.originName})，无法加载章节内容。';
    }

    final result = await _router.getContent(source, book, chapter);
    if (forceRefresh && result.data.trim().isEmpty) {
      throw StateError('刷新失败，书源返回空正文。');
    }
    final hasBody = result.data.trim().isNotEmpty;
    final rawText = hasBody ? result.data : '本章正文为空。';
    final processed = applyReplaceRules
        ? _replaceEngine.apply(
            rawText,
            rules,
            bookTitle: book.title,
            sourceUrl: source.url,
          )
        : rawText;

    if (hasBody) {
      await _chapterRepo.saveChapterContent(book.id, chapter.index, rawText);
    }
    return processed;
  }

  Future<List<ExploreKind>> resolveExploreKinds(BookSource source) async {
    final local = _router.localExecutor;
    if (local is LocalRuleExecutor) {
      return local.resolveExploreKinds(source);
    }
    return BookSource.parseExploreKinds(source.exploreUrl);
  }

  Future<List<RowUiItem>> resolveLoginUi(BookSource source) async {
    final local = _router.localExecutor;
    if (local is LocalRuleExecutor) {
      return local.resolveLoginUi(source);
    }
    return BookSource.parseLoginUi(source.loginUi);
  }

  Future<String?> resolveLoginWebUrl(BookSource source) async {
    if (source.isQysg && _qysgExecutor != null) {
      final url = await _qysgExecutor.getLoginUrl(source);
      if (url != null && url.trim().isNotEmpty) {
        return url.trim();
      }
    }
    if (source.hasWebLoginUrl) {
      return source.loginUrl!.trim();
    }
    return null;
  }

  Future<LoginScriptExecutionResult> executeLoginAction(
    BookSource source,
    String action, {
    Map<String, String> formValues = const <String, String>{},
    void Function(String variable)? onVariableChanged,
  }) async {
    final local = _router.localExecutor;
    if (local is LocalRuleExecutor) {
      return local.executeLoginAction(
        source,
        action,
        formValues: formValues,
        onVariableChanged: onVariableChanged,
      );
    }
    return const LoginScriptExecutionResult();
  }

  Future<LoginScriptExecutionResult> executeExploreAction(
    BookSource source,
    ExploreKind kind, {
    Map<String, String> formValues = const <String, String>{},
    void Function(String variable)? onVariableChanged,
  }) async {
    final local = _router.localExecutor;
    if (local is LocalRuleExecutor) {
      return local.executeExploreAction(
        source,
        kind,
        formValues: formValues,
        onVariableChanged: onVariableChanged,
      );
    }
    return const LoginScriptExecutionResult();
  }

  Future<bool> validateBookSource(
    BookSource source, {
    String keyword = '我的',
  }) async {
    final local = _router.localExecutor;
    if (local is LocalRuleExecutor) {
      return local.validateSource(source, keyword: keyword);
    }
    final res = await _router.search(source, keyword);
    return res.data.isNotEmpty;
  }

  Future<void> debugBookSource(
    BookSource source,
    String queryOrUrl,
    void Function(SourceDebugEvent event) onEvent,
  ) async {
    final client = _httpClient;
    if (client == null) {
      onEvent(
        SourceDebugEvent(
          stepIndex: 1,
          message: '未配置 HttpClientPort，无法启动书源调试。',
          isError: true,
        ),
      );
      return;
    }
    final debugger = SourceDebugger(
      httpClient: client,
      cookieStore: _cookieStore,
      webViewBridge: _webViewBridge,
      qysgExecutor: _qysgExecutor,
      userAgentStore: _userAgentStore,
    );
    await debugger.debug(source, queryOrUrl, onEvent: onEvent);
  }

  Future<List<String>> loadMangaChapterImages(
    Book book,
    BookChapter chapter,
  ) async {
    final raw = await loadChapterContent(
      book,
      chapter,
      applyReplaceRules: false,
    );
    final urls = <String>[];
    final seen = <String>{};

    void addUrl(String candidate) {
      final clean = candidate.trim();
      if (clean.isEmpty) {
        return;
      }
      if ((clean.startsWith('http://') ||
              clean.startsWith('https://') ||
              clean.startsWith('/')) &&
          seen.add(clean)) {
        urls.add(clean);
      }
    }

    for (final match in RegExp(r'\[IMG:([^\]]+)\]').allMatches(raw)) {
      addUrl(match.group(1) ?? '');
    }
    for (final match
        in RegExp(r'''<img\b[^>]*src\s*=\s*["']([^"']+)["']''', caseSensitive: false)
            .allMatches(raw)) {
      addUrl(match.group(1) ?? '');
    }
    for (final line in LineSplitter.split(raw)) {
      final trimmed = line.trim();
      if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
        addUrl(trimmed);
      }
    }
    return urls;
  }

  Future<String?> loadMediaStreamUrl(Book book, BookChapter chapter) async {
    final direct = chapter.url.trim();
    if (_looksLikeMediaUrl(direct)) {
      return direct;
    }
    final raw = await loadChapterContent(
      book,
      chapter,
      applyReplaceRules: false,
    );
    final srcMatch = RegExp(
      r'''<(?:video|audio|source)\b[^>]*src\s*=\s*["']([^"']+)["']''',
      caseSensitive: false,
    ).firstMatch(raw);
    if (srcMatch != null) {
      final url = (srcMatch.group(1) ?? '').trim();
      if (url.isNotEmpty) {
        return url;
      }
    }
    final httpMatch = RegExp(r'https?://[^\s"\x27<>]+').firstMatch(raw);
    if (httpMatch != null) {
      return httpMatch.group(0)?.trim();
    }
    return direct.isNotEmpty && direct.startsWith('http') ? direct : null;
  }

  bool _looksLikeMediaUrl(String url) {
    final lower = url.toLowerCase().split('?').first;
    return lower.endsWith('.mp3') ||
        lower.endsWith('.m4a') ||
        lower.endsWith('.aac') ||
        lower.endsWith('.ogg') ||
        lower.endsWith('.wav') ||
        lower.endsWith('.m3u8') ||
        lower.endsWith('.mp4') ||
        lower.endsWith('.flv') ||
        lower.endsWith('.mkv') ||
        lower.endsWith('.webm');
  }

  Future<List<({int chapterIndex, String chapterTitle, String snippet})>>
      searchInBook(String bookId, String query) async {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) {
      return const <({int chapterIndex, String chapterTitle, String snippet})>[];
    }
    final chapters = await _chapterRepo.listChapters(bookId);
    final matches = <({int chapterIndex, String chapterTitle, String snippet})>[];
    for (final chapter in chapters) {
      final content = chapter.content ?? '';
      final titleMatch = chapter.title.toLowerCase().contains(q);
      final bodyIdx = content.toLowerCase().indexOf(q);
      if (titleMatch || bodyIdx >= 0) {
        var snippet = chapter.title;
        if (bodyIdx >= 0) {
          final start = (bodyIdx - 18).clamp(0, content.length);
          final end = (bodyIdx + q.length + 36).clamp(start, content.length);
          snippet = content.substring(start, end).replaceAll('\n', ' ').trim();
        }
        matches.add(
          (
            chapterIndex: chapter.index,
            chapterTitle: chapter.title,
            snippet: snippet,
          ),
        );
        if (matches.length >= 60) {
          break;
        }
      }
    }
    return matches;
  }

  Map<String, String> headersForBook(Book book, List<BookSource> sources) {
    final targetUrl =
        book.sourceUrl.isNotEmpty ? book.sourceUrl : book.originUrl;
    for (final source in sources) {
      if (source.url == targetUrl || source.name == book.originName) {
        final raw = source.header?.trim() ?? '';
        if (raw.startsWith('{')) {
          try {
            final decoded = jsonDecode(raw);
            if (decoded is Map) {
              return <String, String>{
                for (final entry in decoded.entries)
                  if (entry.key != null && entry.value != null)
                    entry.key.toString(): entry.value.toString(),
              };
            }
          } catch (_) {
            // Ignore invalid header JSON.
          }
        }
        break;
      }
    }
    return const <String, String>{};
  }

  Future<BookSource?> _findSourceByUrlOrName({
    required String sourceUrl,
    required String sourceName,
  }) async {
    final sources = await _sourceRepo.listSources();
    for (final source in sources) {
      if (source.url == sourceUrl) {
        return source;
      }
    }
    final targetHost = Uri.tryParse(sourceUrl)?.host ?? '';
    for (final source in sources) {
      if (source.name == sourceName) {
        return source;
      }
      if (targetHost.isNotEmpty &&
          (Uri.tryParse(source.url)?.host ?? '') == targetHost) {
        return source;
      }
    }
    return null;
  }

  String _fallbackOnlineId(String sourceUrl, String bookUrl) {
    final input = '$sourceUrl|$bookUrl';
    var hash = 0x811C9DC5;
    for (final unit in input.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0x7FFFFFFF;
    }
    return 'net-${hash.toRadixString(16)}';
  }
}
