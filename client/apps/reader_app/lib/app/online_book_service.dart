import 'dart:async';
import 'dart:convert';

import 'package:core_domain/core_domain.dart';
import 'package:core_network/core_network.dart';
import 'package:core_storage/core_storage.dart';
import 'package:feature_discover/feature_discover.dart';
import 'package:rule_engine/rule_engine.dart';

class OnlineBookSearchException implements Exception {
  const OnlineBookSearchException(this.message);

  final String message;

  @override
  String toString() => message;
}

class OnlineBookService {
  OnlineBookService({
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
    this.sourceSettings = const SourceSettings(),
    this.onTocLog,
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
  final SourceSettings sourceSettings;
  final void Function(String message)? onTocLog;

  final _activePrefetch = <(String, String, int)>{};
  final _inFlightChapters = <(String, String, int), Future<String>>{};
  Set<(String, String, int)> _wantedPrefetch = {};
  List<(Book, BookSource, BookChapter)> _pendingPrefetch = [];
  bool _prefetchClosed = false;
  int _prefetchGeneration = 0;
  List<ReplaceRule>? _cachedReplaceRules;
  DateTime? _cachedReplaceRulesAt;
  static const Duration _replaceRulesCacheTtl = Duration(seconds: 15);

  void invalidateReplaceRulesCache() {
    _cachedReplaceRules = null;
    _cachedReplaceRulesAt = null;
  }

  Future<List<ReplaceRule>> _getEffectiveReplaceRules() async {
    final cached = _cachedReplaceRules;
    final cachedAt = _cachedReplaceRulesAt;
    if (cached != null &&
        cachedAt != null &&
        DateTime.now().difference(cachedAt) < _replaceRulesCacheTtl) {
      return cached;
    }
    final rules = List<ReplaceRule>.unmodifiable(<ReplaceRule>[
      ...await _replaceRuleRepo.listRules(),
      ..._defaultCleanupRules,
    ]);
    _cachedReplaceRules = rules;
    _cachedReplaceRulesAt = DateTime.now();
    return rules;
  }

  Future<String> _fetchChapterRawCoalesced(
    Book book,
    BookSource source,
    BookChapter chapter, {
    bool allowCoalesce = true,
    Duration? timeout,
    bool Function()? canStart,
    bool saveAsPrefetch = false,
  }) async {
    final key = (book.id, chapter.url, chapter.index);
    if (allowCoalesce) {
      final existing = _inFlightChapters[key];
      if (existing != null) {
        return existing;
      }
    }
    final future = (() async {
      final result = await _router.getContent(
        source,
        book,
        chapter,
        timeout: timeout,
        canStart: canStart,
      );
      final rawText = result.data;
      if (rawText.trim().isNotEmpty && (canStart?.call() ?? true)) {
        if (saveAsPrefetch) {
          await _chapterRepo.savePrefetchedChapter(chapter, rawText);
        } else {
          await _chapterRepo.saveChapterContent(book.id, chapter.index, rawText);
        }
      }
      return rawText;
    })();
    if (!allowCoalesce) {
      return future;
    }
    _inFlightChapters[key] = future;
    try {
      return await future;
    } finally {
      if (identical(_inFlightChapters[key], future)) {
        unawaited(_inFlightChapters.remove(key));
      }
    }
  }

  void stopPrefetch() {
    _prefetchClosed = true;
    _pendingPrefetch.clear();
    _wantedPrefetch.clear();
  }

  static final RegExp _groupSplitRegex = RegExp(r'[,;，；]');

  static const List<ReplaceRule> _defaultCleanupRules = <ReplaceRule>[
    ReplaceRule(
      id: 'default-whitespace',
      name: '清理多余空行',
      pattern: r'\n{3,}',
      replacement: '\n\n',
    ),
  ];

  DiscoverSearchBook _mapResult(
    SearchResultItem item,
    String sourceName, {
    String? sourceUrl,
  }) {
    return DiscoverSearchBook(
      title: item.title,
      author: item.author,
      bookUrl: item.bookUrl,
      sourceUrl: sourceUrl ?? item.sourceUrl,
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
    bool Function()? keepRunning,
  }) async {
    final trimmed = exploreUrl.trim();
    if (trimmed.isEmpty || page < 1 || keepRunning?.call() == false) {
      return const <DiscoverSearchBook>[];
    }
    final result = await _router.explore(
      source,
      trimmed,
      page: page,
      canStart: keepRunning,
    );
    return result.data
        .map((item) => _mapResult(item, source.name))
        .toList(growable: false);
  }

  Future<List<DiscoverSearchBook>> searchBookResults(
    String keyword, {
    String? groupFilter,
    Set<String>? sourceUrls,
    bool changingSource = false,
    bool Function()? keepRunning,
  }) async {
    bool current() => keepRunning?.call() ?? true;
    final trimmed = keyword.trim();
    if (trimmed.isEmpty || !current()) {
      return const <DiscoverSearchBook>[];
    }

    final matchingSources = (await _sourceRepo.listSources())
        .where(
          (source) =>
              source.enabled &&
              (sourceUrls == null || sourceUrls.contains(source.url)) &&
              (groupFilter == null ||
                  source.group == groupFilter ||
                  source.group
                      .split(_groupSplitRegex)
                      .any((group) => group.trim() == groupFilter)),
        )
        .toList(growable: false);

    if (matchingSources.isEmpty || !current()) {
      return const <DiscoverSearchBook>[];
    }

    // Limit concurrent work, not the number of enabled sources considered.
    // Keep result order deterministic even when a lower-ranked source wins.
    final perSource = List<List<DiscoverSearchBook>?>.filled(
      matchingSources.length,
      null,
    );
    var unsupported = 0;
    var timedOut = 0;
    var overloaded = 0;
    var needsVerification = 0;
    var failed = 0;

    Future<void> searchSource(int index) async {
      final source = matchingSources[index];
      if (source.searchUrl?.trim().isNotEmpty != true) {
        unsupported++;
        return;
      }
      try {
        final result = await _router.search(
          source,
          trimmed,
          canStart: keepRunning,
        );
        if (!current()) return;
        perSource[index] = [
          for (final item in result.data)
            _mapResult(item, source.name, sourceUrl: source.url),
        ];
      } on SourceRequestSupersededException {
        return;
      } on UnsupportedRuleException {
        unsupported++;
      } on RemoteExecutorUnavailableException {
        unsupported++;
      } on TimeoutException {
        timedOut++;
      } on SourceRequestQueueFullException {
        overloaded++;
      } on AntiBotChallengeException {
        needsVerification++;
      } catch (_) {
        failed++;
      }
    }

    List<Future<void>> runPool(List<int> indexes, int limit) {
      var next = 0;
      Future<void> worker() async {
        while (next < indexes.length && current()) {
          await searchSource(indexes[next++]);
        }
      }
      return List.generate(indexes.length < limit ? indexes.length : limit,
          (_) => worker());
    }

    final qysgIndexes = <int>[];
    final otherIndexes = <int>[];
    for (var i = 0; i < matchingSources.length; i++) {
      (matchingSources[i].isQysg ? qysgIndexes : otherIndexes).add(i);
    }
    // The QYSG runtime only caches three WebViews. Keep a slot free for
    // browsing/reading so bulk search doesn't evict its own active sessions.
    final concurrency = (changingSource
            ? sourceSettings.switchSourceConcurrency
            : sourceSettings.searchConcurrency)
        .clamp(1, 16);
    if (concurrency == 1) {
      await Future.wait(runPool([...qysgIndexes, ...otherIndexes], 1));
    } else {
      final budget = otherIndexes.isEmpty ? concurrency : concurrency - 1;
      final qysgWorkers = qysgIndexes.length.clamp(0, budget.clamp(0, 2));
      await Future.wait([
        ...runPool(qysgIndexes, qysgWorkers),
        ...runPool(otherIndexes, concurrency - qysgWorkers),
      ]);
    }
    if (!current()) return const <DiscoverSearchBook>[];
    final rawItems = perSource.whereType<List<DiscoverSearchBook>>().expand(
      (items) => items,
    );
    if (rawItems.isEmpty &&
        unsupported + timedOut + overloaded + needsVerification + failed > 0) {
      final details = [
        if (unsupported > 0) '$unsupported 个书源没有可执行的搜索规则',
        if (timedOut > 0) '$timedOut 个书源搜索超时',
        if (overloaded > 0) '$overloaded 个书源请求繁忙，请稍后重试',
        if (needsVerification > 0) '$needsVerification 个书源需要站点验证',
        if (failed > 0) '$failed 个书源请求或解析失败',
      ];
      throw OnlineBookSearchException(details.join('，'));
    }
    final seen = <(String, String)>{};
    return [
      for (final item in rawItems)
        if (item.bookUrl.trim().isEmpty ||
            seen.add((item.sourceUrl.trim(), item.bookUrl.trim())))
          item,
    ];
  }


  // Aggregation remains available to callers such as the AI tool.
  Future<List<AggregatedSearchBook>> searchAcrossEnabledSources(
    String keyword, {
    String? groupFilter,
    Set<String>? sourceUrls,
    bool changingSource = false,
  }) async {
    final rawItems = await searchBookResults(
      keyword,
      groupFilter: groupFilter,
      sourceUrls: sourceUrls,
      changingSource: changingSource,
    );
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

  Future<List<BookSourceCandidate>> findChangeSourceCandidates(Book current) async {
    if (current.isLocal || current.title.trim().isEmpty) return const [];
    final available = {
      for (final source in await _sourceRepo.listSources())
        if (source.enabled && _sourceMatchesMedia(source, current.mediaType))
          source.url,
    };
    if (available.isEmpty) return const [];
    final results = await searchBookResults(
      current.title,
      sourceUrls: available,
      changingSource: true,
    );
    final seen = <(String, String)>{};
    final candidates = <BookSourceCandidate>[];
    for (final item in results) {
      final candidate = BookSourceCandidate(
        title: item.title,
        author: item.author,
        bookUrl: item.bookUrl,
        sourceUrl: item.sourceUrl,
        sourceName: item.sourceName,
        coverUrl: item.coverUrl,
        latestChapter: item.latestChapter,
        intro: item.intro,
      );
      if (candidate.bookUrl.trim().isNotEmpty &&
          available.contains(candidate.sourceUrl) &&
          !candidate.isCurrentFor(current) &&
          candidate.matchFor(current) != null &&
          seen.add((candidate.sourceUrl, candidate.bookUrl))) {
        candidates.add(candidate);
      }
    }
    return candidates;
  }

  bool _sourceMatchesMedia(BookSource source, BookMediaType target) =>
      switch (source.type) {
        BookSourceType.text => target == BookMediaType.text,
        BookSourceType.manga => target == BookMediaType.manga,
        BookSourceType.video => target == BookMediaType.video,
        BookSourceType.audio => target == BookMediaType.audio,
      };

  Future<({Book book, List<BookChapter> chapters})> changeBookSource(
    Book current,
    BookSourceCandidate candidate, {
    required bool saveOnShelf,
  }) async {
    if (current.isLocal ||
        candidate.isCurrentFor(current) ||
        candidate.matchFor(current) == null) {
      throw StateError('此条目不能用于换源。');
    }
    final source = await _findSourceByUrlOrName(
      sourceUrl: candidate.sourceUrl,
      sourceName: '',
    );
    if (source == null ||
        source.url != candidate.sourceUrl ||
        !source.enabled ||
        !_sourceMatchesMedia(source, current.mediaType)) {
      throw StateError('此书源已停用或与书籍类型不符。');
    }
    final fetched = await fetchBookDetailsAndChapters(DiscoverSearchBook(
      title: candidate.title.trim().isEmpty ? current.title : candidate.title,
      author: candidate.author.trim().isEmpty ? current.author : candidate.author,
      bookUrl: candidate.bookUrl,
      sourceUrl: candidate.sourceUrl,
      sourceName: source.name,
      coverUrl: current.coverUrl,
      latestChapter: candidate.latestChapter,
      intro: candidate.intro,
    ));
    final chapters = fetched.chapters
        .map((chapter) => chapter.copyWith(bookId: current.id))
        .toList(growable: false);
    final readable = [
      for (final (index, chapter) in chapters.indexed)
        if (!chapter.isVolume && chapter.url.trim().isNotEmpty) index,
    ];
    if (readable.isEmpty) {
      throw StateError('新书源没有可读章节，当前书源未改变。');
    }

    Book latest = current;
    Future<void> refreshBase() async {
      if (!saveOnShelf) return;
      final saved = await _bookRepo.getBookById(current.id);
      if (saved == null ||
          saved.sourceUrl != current.sourceUrl ||
          saved.bookUrl != current.bookUrl ||
          saved.originUrl != current.originUrl) {
        throw StateError('当前书籍已变化，请重新打开换源。');
      }
      latest = saved;
    }

    (int, bool) positionFor(Book book) {
      final chapterTitle = BookSourceCandidate.normalize(book.currentChapterTitle);
      if (chapterTitle.isNotEmpty) {
        final matches = readable.where((i) =>
            BookSourceCandidate.normalize(chapters[i].title) == chapterTitle).toList();
        if (matches.length == 1) return (matches.single, true);
      }
      final oldIndex = book.currentChapterIndex.clamp(0, chapters.length - 1);
      var closest = readable.first;
      for (final idx in readable.skip(1)) {
        if ((idx - oldIndex).abs() < (closest - oldIndex).abs()) closest = idx;
      }
      return (closest, false);
    }

    await refreshBase();
    final (previewIndex, _) = positionFor(latest);
    if (current.mediaType == BookMediaType.text) {
      final preview = await _router.getContent(
        source,
        fetched.book,
        fetched.chapters[previewIndex],
      );
      if (preview.data.trim().isEmpty) {
        throw StateError('新书源未返回正文，当前书源未改变。');
      }
      chapters[previewIndex] = chapters[previewIndex].copyWith(content: preview.data);
      await refreshBase();
    }

    final (chapterIndex, chapterMatched) = positionFor(latest);
    // Keep shelf identity and annotations; only replace the reading source.
    final updated = latest.copyWith(
      coverUrl: fetched.book.coverUrl ?? latest.coverUrl,
      originUrl: fetched.book.originUrl,
      originName: source.name,
      bookUrl: fetched.book.bookUrl.isEmpty ? candidate.bookUrl : fetched.book.bookUrl,
      sourceUrl: source.url,
      tocUrl: fetched.book.tocUrl,
      intro: fetched.book.intro.isEmpty ? latest.intro : fetched.book.intro,
      kind: fetched.book.kind.isEmpty ? latest.kind : fetched.book.kind,
      latestChapterTitle: chapters.last.title,
      totalChapters: chapters.length,
      currentChapterIndex: chapterIndex,
      currentChapterTitle: chapters[chapterIndex].title,
      currentPageIndex: chapterMatched ? latest.currentPageIndex : 0,
    );
    if (saveOnShelf) await addOrUpdateBookOnShelf(updated, chapters);
    return (book: updated, chapters: chapters);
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
    return HostUserAgentStore.registrableDomain(lower) ?? '';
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
    Book book, {
    bool requireExistingBook = false,
  }) async {
    if (book.isLocal) {
      final existing = await _chapterRepo.listChapters(book.id);
      return (book: book, chapters: existing);
    }

    final existedBefore = await _bookRepo.getBookById(book.id) != null;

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

    List<BookChapter>? chapters;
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
      }
    }

    // Re-read the shelf row before writing so concurrent progress/group edits
    // are preserved and a removed book is never resurrected.
    final latest = await _bookRepo.getBookById(book.id);
    if (latest == null) {
      if (existedBefore || requireExistingBook) {
        return (book: updatedBook, chapters: chapters ?? const <BookChapter>[]);
      }
      return (book: updatedBook, chapters: chapters ?? const <BookChapter>[]);
    }
    if (latest.sourceUrl != book.sourceUrl ||
        latest.bookUrl != book.bookUrl ||
        latest.originUrl != book.originUrl) {
      return (book: latest, chapters: await _chapterRepo.listChapters(latest.id));
    }

    if (chapters != null && chapters.isNotEmpty) {
      await _chapterRepo.replaceChapters(
        latest.id,
        chapters,
        preserveCachedContent: true,
      );
    }

    final mergedBook = latest.copyWith(
      title: updatedBook.title.isEmpty ? latest.title : updatedBook.title,
      author: updatedBook.author.isEmpty ? latest.author : updatedBook.author,
      coverUrl: (updatedBook.coverUrl != null &&
              updatedBook.coverUrl!.trim().isNotEmpty)
          ? updatedBook.coverUrl
          : latest.coverUrl,
      intro: updatedBook.intro.isEmpty ? latest.intro : updatedBook.intro,
      kind: updatedBook.kind.isEmpty ? latest.kind : updatedBook.kind,
      tocUrl: updatedBook.tocUrl.isEmpty ? latest.tocUrl : updatedBook.tocUrl,
      totalChapters: chapters != null && chapters.isNotEmpty
          ? chapters.length
          : latest.totalChapters,
      latestChapterTitle: updatedBook.latestChapterTitle.isEmpty
          ? latest.latestChapterTitle
          : updatedBook.latestChapterTitle,
      currentChapterTitle: latest.currentChapterTitle.isNotEmpty
          ? latest.currentChapterTitle
          : (chapters != null && chapters.isNotEmpty
              ? chapters.first.title
              : latest.currentChapterTitle),
    );
    await _bookRepo.upsertBook(mergedBook);
    return (
      book: mergedBook,
      chapters: chapters ?? await _chapterRepo.listChapters(mergedBook.id),
    );
  }

  Future<({Book book, List<BookChapter> chapters})> refreshBookToc(
    Book book, {
    bool requireExistingBook = false,
    bool enabledSourceOnly = false,
    bool requireFreshDirectory = false,
    bool Function()? shouldApply,
  }) async {
    if (book.isLocal) {
      final existing = await _chapterRepo.listChapters(book.id);
      return (book: book, chapters: existing);
    }

    final source = await _findSourceByUrlOrName(
      sourceUrl: book.sourceUrl.isNotEmpty ? book.sourceUrl : book.originUrl,
      sourceName: book.originName,
    );
    final missingTocRule = source != null &&
        !source.isQysg &&
        (source.ruleToc?.chapterList?.trim().isEmpty ?? true);
    if (source == null || missingTocRule) {
      if (requireFreshDirectory) {
        throw TocRefreshIssue(
          source == null
              ? TocRefreshFailure.sourceMissing
              : TocRefreshFailure.ruleMissing,
        );
      }
      final existing = enabledSourceOnly
          ? const <BookChapter>[]
          : await _chapterRepo.listChapters(book.id);
      return (book: book, chapters: existing);
    }

    if (enabledSourceOnly && !source.enabled) {
      return (book: book, chapters: const <BookChapter>[]);
    }

    final effectiveBook = book.tocUrl.isNotEmpty
        ? book
        : book.copyWith(
            tocUrl: book.bookUrl.isNotEmpty ? book.bookUrl : book.originUrl,
          );
    final result = await _router.getChapterList(source, effectiveBook, canStart: shouldApply);
    if (shouldApply?.call() == false) {
      return (book: book, chapters: const <BookChapter>[]);
    }
    final chapters = result.data
        .map((ch) => ch.copyWith(bookId: book.id))
        .toList(growable: false);
    if (chapters.isEmpty && requireFreshDirectory) {
      throw const TocRefreshIssue(TocRefreshFailure.emptyDirectory);
    }
    var updatedBook = book;
    if (chapters.isNotEmpty) {
      final current = await _bookRepo.getBookById(book.id);
      if (shouldApply?.call() == false ||
          (current == null && requireExistingBook) ||
          (current != null &&
              (current.sourceUrl != book.sourceUrl ||
                  current.bookUrl != book.bookUrl ||
                  current.originUrl != book.originUrl))) {
        return (book: current ?? book, chapters: const <BookChapter>[]);
      }
      await _chapterRepo.replaceChapters(
        book.id,
        chapters,
        preserveCachedContent: true,
      );
      // Reading or group edits may have happened while the TOC was fetched.
      final latest = await _bookRepo.getBookById(book.id);
      if (latest == null && requireExistingBook) {
        return (book: book, chapters: const <BookChapter>[]);
      }
      final base = latest ?? book;
      final latestTitle = chapters.last.title;
      final currentTitle = base.currentChapterTitle.isEmpty
          ? chapters.first.title
          : base.currentChapterTitle;
      updatedBook = base;
      if (latest == null ||
          base.totalChapters != chapters.length ||
          base.latestChapterTitle != latestTitle ||
          base.currentChapterTitle != currentTitle) {
        updatedBook = base.copyWith(
          totalChapters: chapters.length,
          latestChapterTitle: latestTitle,
          currentChapterTitle: currentTitle,
        );
        await _bookRepo.upsertBook(updatedBook);
      }
    }
    return (book: updatedBook, chapters: chapters);
  }

  Future<TocRefreshReport>? _manualTocRefresh;
  Future<TocRefreshReport>? _automaticTocRefresh;
  static int _tocRunSerial = 0;

  bool get isManualTocRefreshActive => _manualTocRefresh != null;

  Future<TocRefreshReport> refreshAllOnlineBooksToc(
    List<Book> books, {
    bool automatic = false,
    bool Function()? keepRunning,
    Future<void> Function(String? bookId)? onActiveBook,
  }) {
    if (automatic) {
      if (isManualTocRefreshActive) return Future.value(const TocRefreshReport());
      return _automaticTocRefresh ??= _runTocRefresh(
        books,
        automatic: true,
        keepRunning: () =>
            !isManualTocRefreshActive && (keepRunning?.call() ?? true),
      ).whenComplete(() => _automaticTocRefresh = null);
    }
    return _manualTocRefresh ??= _runManualTocRefresh(
      books,
      keepRunning: keepRunning,
      onActiveBook: onActiveBook,
    ).whenComplete(() => _manualTocRefresh = null);
  }

  Future<TocRefreshReport> _runManualTocRefresh(
    List<Book> books, {
    bool Function()? keepRunning,
    Future<void> Function(String? bookId)? onActiveBook,
  }) async {
    // Don't overlap a background batch and a manual pull.
    final automatic = _automaticTocRefresh;
    if (automatic != null) {
      try {
        await automatic;
      } catch (_) {
        // A failed background run must not block the explicit refresh.
      }
    }
    try {
      return await _runTocRefresh(
        books,
        automatic: false,
        keepRunning: keepRunning,
        onActiveBook: onActiveBook,
      );
    } finally {
      await onActiveBook?.call(null);
    }
  }

  Future<TocRefreshReport> _runTocRefresh(
    List<Book> books, {
    required bool automatic,
    bool Function()? keepRunning,
    Future<void> Function(String? bookId)? onActiveBook,
  }) async {
    final scanned = <String>{};
    final online = books
        .where((book) => !book.isLocal && scanned.add(book.id))
        .toList(growable: false);
    var next = 0;
    var succeeded = 0;
    final issues = <String, TocRefreshIssue>{};
    final run = ++_tocRunSerial;
    final mode = automatic ? 'auto' : 'manual';
    Future<void> worker() async {
      while (next < online.length && (keepRunning?.call() ?? true)) {
        final index = next++;
        final book = online[index];
        final ordinal = index + 1;
        final label = '[TocRefresh] run=$run $mode book=$ordinal';
        await onActiveBook?.call(book.id);
        if (keepRunning?.call() == false) return;
        final elapsed = Stopwatch()..start();
        onTocLog?.call('$label start');
        var outcome = 'skipped';
        final transport = SourceTransportMetrics();
        try {
          final result = await transport.run(() => refreshBookToc(
            book,
            requireExistingBook: true,
            requireFreshDirectory: true,
            enabledSourceOnly: automatic,
            shouldApply: keepRunning,
          ));
          if (result.chapters.isNotEmpty) {
            succeeded++;
            outcome = 'ok';
          } else {
            issues[book.id] = const TocRefreshIssue(TocRefreshFailure.skipped);
          }
        } catch (error) {
          final issue = switch (error) {
            TocRefreshIssue issue => issue,
            TocHttpStatusException(:final statusCode) =>
              TocRefreshIssue(TocRefreshFailure.http, httpStatus: statusCode),
            AntiBotChallengeException _ =>
              const TocRefreshIssue(TocRefreshFailure.verification),
            TimeoutException _ =>
              const TocRefreshIssue(TocRefreshFailure.timeout),
            UnsupportedRuleException _ || RemoteExecutorUnavailableException _ =>
              const TocRefreshIssue(TocRefreshFailure.unsupportedRule),
            SourceRequestSupersededException _ ||
            SourceRequestDiscardedException _ =>
              const TocRefreshIssue(TocRefreshFailure.skipped),
            _ => const TocRefreshIssue(TocRefreshFailure.unexpected),
          };
          issues[book.id] = issue;
          outcome = issue.httpStatus == null
              ? issue.kind.name
              : 'http ' + issue.httpStatus.toString();
          // One failed book does not block the remaining updates.
        } finally {
          final ms = elapsed.elapsedMilliseconds;
          onTocLog?.call('$label end result=$outcome ms=$ms');
        }
        if (!automatic && next < online.length) {
          await Future<void>.delayed(Duration.zero);
        }
      }
    }

    final count = online.length.clamp(
      0,
      automatic ? sourceSettings.updateConcurrency.clamp(1, 16) : 1,
    );
    await Future.wait(List.generate(count, (_) => worker()));
    return TocRefreshReport(
      succeeded: succeeded,
      issues: Map.unmodifiable(issues),
    );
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
    final scopeUrl =
        book.sourceUrl.isNotEmpty ? book.sourceUrl : book.originUrl;

    Future<String> applyIfNeeded(String text, {String? sourceUrl}) async {
      if (!applyReplaceRules) {
        return text;
      }
      final rules = await _getEffectiveReplaceRules();
      return _replaceEngine.apply(
        text,
        rules,
        bookTitle: book.title,
        sourceUrl: sourceUrl ?? scopeUrl,
      );
    }

    if (!forceRefresh || book.isLocal) {
      final cached =
          await _chapterRepo.getChapterContent(book.id, chapter.index);
      if (cached != null && cached.trim().isNotEmpty) {
        return applyIfNeeded(cached);
      }
    }

    if (book.isLocal) {
      // The saved body was already checked above, even for a local refresh.
      final rawLocal = chapter.content ?? '本章暂无正文内容。';
      return applyIfNeeded(rawLocal);
    }

    final source = await _findSourceByUrlOrName(
      sourceUrl: scopeUrl,
      sourceName: book.originName,
    );
    if (source == null) {
      throw StateError('未找到对应书源 (${book.originName})，无法加载章节内容。');
    }

    String rawText;
    try {
      rawText = await _fetchChapterRawCoalesced(
        book,
        source,
        chapter,
        allowCoalesce: !forceRefresh,
      );
    } on SourceRequestSupersededException {
      if (forceRefresh) rethrow;
      rawText = await _fetchChapterRawCoalesced(
        book,
        source,
        chapter,
        allowCoalesce: false,
      );
    }
    if (rawText.trim().isEmpty) {
      throw StateError('书源返回空正文。');
    }
    return applyIfNeeded(rawText, sourceUrl: source.url);
  }

  /// Fetch a fresh catalog only if the detail page and cache have none.
  /// Exporting a file must not implicitly add a search result to the shelf.
  Future<List<BookChapter>> loadCatalogForDownload(
    Book book, {
    required bool Function() isCancelled,
  }) async {
    final existing = await _chapterRepo.listChapters(book.id);
    if (existing.isNotEmpty || isCancelled()) return existing;
    final scopeUrl = book.sourceUrl.isNotEmpty ? book.sourceUrl : book.originUrl;
    final source = await _findSourceByUrlOrName(
      sourceUrl: scopeUrl,
      sourceName: book.originName,
    );
    if (source == null || !source.enabled) {
      throw StateError('当前书源不可用');
    }
    final effectiveBook = book.tocUrl.isNotEmpty
        ? book
        : book.copyWith(
            tocUrl: book.bookUrl.isNotEmpty ? book.bookUrl : book.originUrl,
          );
    final result = await _router.getChapterList(
      source,
      effectiveBook,
      canStart: () => !isCancelled(),
    );
    return result.data
        .map((chapter) => chapter.copyWith(bookId: book.id))
        .toList(growable: false);
  }

  /// Lookup must match the download's catalog snapshot, not just its index.
  /// Background refresh/change-source may make a stored index point elsewhere.
  Future<String> loadChapterForDownload(
    Book book,
    BookChapter chapter, {
    required bool Function() isCancelled,
  }) async {
    final existing = await _chapterRepo.getChapter(book.id, chapter.index);
    if (existing != null &&
        existing.id == chapter.id &&
        existing.url == chapter.url &&
        existing.content?.trim().isNotEmpty == true) {
      return existing.content!;
    }
    final inline = chapter.content;
    if (inline != null && inline.trim().isNotEmpty) return inline;
    final scopeUrl = book.sourceUrl.isNotEmpty ? book.sourceUrl : book.originUrl;
    final source = await _findSourceByUrlOrName(
      sourceUrl: scopeUrl,
      sourceName: book.originName,
    );
    if (source == null || !source.enabled || chapter.url.trim().isEmpty) {
      throw StateError('本章没有可用的书源或链接');
    }
    final content = await _fetchChapterRawCoalesced(
      book,
      source,
      chapter,
      canStart: () => !isCancelled(),
      saveAsPrefetch: true,
    );
    return content;
  }

  Future<void> prefetchNextChapters(
    Book book,
    BookChapter current, {
    required int count,
  }) async {
    if (_prefetchClosed ||
        book.isLocal ||
        book.mediaType != BookMediaType.text ||
        count <= 0) {
      return;
    }
    final generation = ++_prefetchGeneration;
    _pendingPrefetch.clear();
    final source = await _findSourceByUrlOrName(
      sourceUrl: book.sourceUrl.isNotEmpty ? book.sourceUrl : book.originUrl,
      sourceName: book.originName,
    );
    if (source == null ||
        !source.enabled ||
        _prefetchClosed ||
        generation != _prefetchGeneration ||
        current.bookId != book.id) {
      return;
    }
    final lookahead = await _chapterRepo.listReadableAfter(
      current,
      count.clamp(0, 20),
    );
    if (_prefetchClosed || generation != _prefetchGeneration) return;
    _wantedPrefetch = {
      for (final chapter in lookahead) (book.id, chapter.url, chapter.index),
    };
    _pendingPrefetch = [
      for (final chapter in lookahead)
        if (!_activePrefetch.contains((book.id, chapter.url, chapter.index)))
          (book, source, chapter),
    ];
    _drainPrefetch();
  }

  void _drainPrefetch() {
    while (!_prefetchClosed && _pendingPrefetch.isNotEmpty) {
      final (book, source, chapter) = _pendingPrefetch.first;
      // QYSG shares the WebView pool with normal reading.
      final limit = source.isQysg
          ? 1
          : sourceSettings.cacheConcurrency.clamp(1, 8);
      if (_activePrefetch.length >= limit) return;
      _pendingPrefetch.removeAt(0);
      final key = (book.id, chapter.url, chapter.index);
      if (!_activePrefetch.add(key)) continue;
      unawaited(() async {
        try {
          final stored = await _chapterRepo.getChapter(book.id, chapter.index);
          if (_prefetchClosed ||
              stored == null ||
              stored.id != chapter.id ||
              stored.url != chapter.url ||
              stored.content?.trim().isNotEmpty == true) {
            return;
          }
          await _fetchChapterRawCoalesced(
            book,
            source,
            chapter,
            timeout: Duration(seconds: source.isQysg ? 45 : 20),
            canStart: () => !_prefetchClosed && _wantedPrefetch.contains(key),
            saveAsPrefetch: true,
          );
        } catch (_) {
          // Background caching must not interrupt the reading page.
        } finally {
          _activePrefetch.remove(key);
          _drainPrefetch();
        }
      }());
    }
  }

  Future<List<ExploreKind>> resolveExploreKinds(BookSource source) async {
    final local = _router.localExecutor;
    if (local is LocalRuleExecutor) {
      return _router.runSourceWork(
        source,
        Duration(seconds: source.isQysg ? 45 : 20),
        () => local.resolveExploreKinds(source),
      );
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
      return _router.runSourceWork(
        source,
        Duration(seconds: source.isQysg ? 90 : 30),
        () => local.validateSource(source, keyword: keyword),
      );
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
    BookChapter chapter, {
    bool forceRefresh = false,
  }) async {
    final raw = await loadChapterContent(
      book,
      chapter,
      applyReplaceRules: false,
      forceRefresh: forceRefresh,
    );
    final urls = <String>[];
    final seen = <String>{};

    void addUrl(String candidate) {
      final trimmed = candidate.trim();
      if (trimmed.isEmpty) {
        return;
      }
      final parsed = MediaStreamTarget.parse(trimmed);
      final url = parsed.url;
      if ((url.startsWith('http://') ||
              url.startsWith('https://') ||
              url.startsWith('data:image/') ||
              url.startsWith('/')) &&
          seen.add(url)) {
        urls.add(trimmed);
      }
    }

    for (final match in RegExp(r'\[IMG:([^\]]+)\]').allMatches(raw)) {
      addUrl(match.group(1) ?? '');
    }
    for (final match
        in RegExp(
          r'''<img\b[^>]*src\s*=\s*(?:"([^"]*,\s*\{[\s\S]*?\})"|'([^']*,\s*\{[\s\S]*?\})'|"([^"]*)"|'([^']*)')''',
          caseSensitive: false,
        ).allMatches(raw)) {
      addUrl(
        match.group(1) ??
            match.group(2) ??
            match.group(3) ??
            match.group(4) ??
            '',
      );
    }
    for (final line in LineSplitter.split(raw)) {
      final trimmed = line.trim();
      final parsed = MediaStreamTarget.parse(trimmed);
      if (parsed.url.startsWith('http://') ||
          parsed.url.startsWith('https://') ||
          parsed.url.startsWith('data:image/')) {
        addUrl(trimmed);
      }
    }
    return urls;
  }

  Future<String?> loadMediaStreamUrl(
    Book book,
    BookChapter chapter, {
    bool forceRefresh = false,
  }) async {
    final direct = chapter.url.trim();
    final directParsed = MediaStreamTarget.parse(direct, stripFragment: true);
    if (_looksLikeMediaUrl(directParsed.url)) {
      return direct;
    }
    final raw = await loadChapterContent(
      book,
      chapter,
      applyReplaceRules: false,
      forceRefresh: forceRefresh,
    );
    final srcMatch = RegExp(
      r'''<(?:video|audio|source|iframe)\b[^>]*src\s*=\s*(?:"([^"]*)"|'([^']*)')''',
      caseSensitive: false,
    ).firstMatch(raw);
    if (srcMatch != null) {
      final url = (srcMatch.group(1) ?? srcMatch.group(2) ?? '').trim();
      if (url.isNotEmpty) {
        return url;
      }
    }
    final playAttr = RegExp(
      r'''data-play\s*=\s*(?:"([^"]+)"|'([^']+)')''',
      caseSensitive: false,
    ).firstMatch(raw);
    if (playAttr != null) {
      final url = (playAttr.group(1) ?? playAttr.group(2) ?? '').trim();
      if (url.isNotEmpty) {
        return url;
      }
    }
    final trimmedRaw = raw.trim();
    if (trimmedRaw.startsWith('{')) {
      try {
        final decoded = jsonDecode(trimmedRaw);
        if (decoded is Map) {
          for (final key in const <String>['url', 'playUrl', 'src', 'audioUrl']) {
            final v = decoded[key]?.toString().trim() ?? '';
            if (v.startsWith('http://') || v.startsWith('https://')) {
              return v;
            }
          }
        }
      } catch (_) {}
    }
    final httpMatch = RegExp(
      r'https?://[^\s"\x27<>]+(?:,\s*\{[^\r\n<>]*\})?',
    ).firstMatch(raw);
    if (httpMatch != null) {
      return httpMatch.group(0)?.trim();
    }
    if (trimmedRaw.startsWith('/')) {
      final base = chapter.url.startsWith('http')
          ? chapter.url
          : (book.bookUrl.startsWith('http') ? book.bookUrl : book.sourceUrl);
      if (base.startsWith('http')) {
        return LegadoRuleAnalyzer.resolveUrl(base, trimmedRaw);
      }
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
    final q = query.trim();
    if (q.isEmpty) {
      return const <({int chapterIndex, String chapterTitle, String snippet})>[];
    }
    final matches = await _chapterRepo.searchChapters(bookId, q, limit: 60);
    return matches
        .map(
          (m) => (
            chapterIndex: m.chapterIndex,
            chapterTitle: m.chapterTitle,
            snippet: m.snippet,
          ),
        )
        .toList(growable: false);
  }

  Map<String, String> headersForBook(Book book, List<BookSource> sources) {
    final targetUrl =
        book.sourceUrl.isNotEmpty ? book.sourceUrl : book.originUrl;
    final targetHost = (Uri.tryParse(targetUrl)?.host ?? '').toLowerCase();
    BookSource? matched;
    for (final source in sources) {
      if (source.url == targetUrl) {
        matched = source;
        break;
      }
    }
    if (matched == null && targetHost.isNotEmpty) {
      for (final source in sources) {
        if (!source.enabled) continue;
        final sourceHost = (Uri.tryParse(source.url)?.host ?? '').toLowerCase();
        if (sourceHost == targetHost) {
          matched = source;
          break;
        }
      }
    }
    if (matched == null && book.originName.isNotEmpty) {
      final nameMatches = sources
          .where((s) => s.enabled && s.name == book.originName)
          .toList(growable: false);
      if (nameMatches.length == 1) {
        matched = nameMatches.first;
      }
    }
    final raw = matched?.header?.trim() ?? '';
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
    return const <String, String>{};
  }

  Future<BookSource?> _findSourceByUrlOrName({
    required String sourceUrl,
    required String sourceName,
  }) async {
    final exact = await _sourceRepo.getSourceByUrl(sourceUrl);
    if (exact != null) return exact;
    final sources = await _sourceRepo.listSources();
    final targetHost = (Uri.tryParse(sourceUrl)?.host ?? '').toLowerCase();
    if (targetHost.isNotEmpty) {
      for (final source in sources) {
        if (!source.enabled) continue;
        if ((Uri.tryParse(source.url)?.host ?? '').toLowerCase() ==
            targetHost) {
          return source;
        }
      }
    }
    if (sourceName.isNotEmpty) {
      final nameMatches = sources
          .where((s) => s.enabled && s.name == sourceName)
          .toList(growable: false);
      if (nameMatches.length == 1) {
        return nameMatches.first;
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
