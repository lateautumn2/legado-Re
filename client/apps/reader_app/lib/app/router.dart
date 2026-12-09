import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:core_domain/core_domain.dart';
import 'package:core_network/core_network.dart';
import 'package:design_system/design_system.dart';
import 'package:feature_ai/feature_ai.dart';
import 'package:feature_bookshelf/feature_bookshelf.dart';
import 'package:feature_discover/feature_discover.dart';
import 'package:feature_manga/feature_manga.dart';
import 'package:feature_reader/feature_reader.dart';
import 'package:feature_settings/feature_settings.dart';
import 'package:feature_source/feature_source.dart';
import 'package:feature_tts/feature_tts.dart';
import 'package:feature_video/feature_video.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:reader_app/app/ai_tools_factory.dart';
import 'package:reader_app/app/providers.dart';

const List<AdaptiveNavItem> _mainNavItems = <AdaptiveNavItem>[
  AdaptiveNavItem(
    label: '书架',
    icon: Icons.collections_bookmark_outlined,
    selectedIcon: Icons.collections_bookmark,
  ),
  AdaptiveNavItem(
    label: '发现',
    icon: Icons.explore_outlined,
    selectedIcon: Icons.explore,
  ),
  AdaptiveNavItem(
    label: '阅读记录',
    icon: Icons.bar_chart_outlined,
    selectedIcon: Icons.bar_chart,
  ),
  AdaptiveNavItem(
    label: '我的',
    icon: Icons.person_outline_rounded,
    selectedIcon: Icons.person_rounded,
  ),
];

class BookInfoRouteArgs {
  const BookInfoRouteArgs({
    this.initialBook,
    this.searchItem,
    this.candidates = const <BookSourceCandidate>[],
    this.autoOpenChangeSource = false,
  });

  final Book? initialBook;
  final DiscoverSearchBook? searchItem;
  final List<BookSourceCandidate> candidates;
  final bool autoOpenChangeSource;
}

final Provider<GoRouter> goRouterProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: '/bookshelf',
    routes: <RouteBase>[
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return _AdaptiveNavHost(navigationShell: navigationShell);
        },
        branches: <StatefulShellBranch>[
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/bookshelf',
                builder: (context, state) => const _BookshelfTab(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/discover',
                builder: (context, state) => const _DiscoverTab(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/read-record',
                builder: (context, state) => const _ReadRecordTab(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/my',
                builder: (context, state) => const _MyTab(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/search',
        builder: (context, state) => const _SearchRoute(),
      ),
      GoRoute(
        path: '/book-info',
        builder: (context, state) {
          final args = state.extra is BookInfoRouteArgs
              ? state.extra! as BookInfoRouteArgs
              : const BookInfoRouteArgs();
          return _BookInfoRoute(args: args);
        },
      ),
      GoRoute(
        path: '/ai',
        builder: (context, state) => const _AiRoute(),
      ),
      GoRoute(
        path: '/sources',
        builder: (context, state) => const _SourcesRoute(),
      ),
      GoRoute(
        path: '/sources/edit',
        builder: (context, state) {
          final initial = state.extra is BookSource
              ? state.extra! as BookSource
              : null;
          return _SourceEditRoute(initialSource: initial);
        },
      ),
      GoRoute(
        path: '/sources/debug',
        builder: (context, state) {
          final source = state.extra is BookSource
              ? state.extra! as BookSource
              : null;
          return _SourceDebugRoute(source: source);
        },
      ),
      GoRoute(
        path: '/replace-rules',
        builder: (context, state) => const _ReplaceRulesRoute(),
      ),
      GoRoute(
        path: '/bookmarks',
        builder: (context, state) => const _AllBookmarksRoute(),
      ),
      GoRoute(
        path: '/cache-manage',
        builder: (context, state) => const _CacheManageRoute(),
      ),
      GoRoute(
        path: '/settings/theme',
        builder: (context, state) => const _ThemeConfigRoute(),
      ),
      GoRoute(
        path: '/settings/ai',
        builder: (context, state) => const _AiConfigRoute(),
      ),
      GoRoute(
        path: '/settings/backup',
        builder: (context, state) => const _BackupConfigRoute(),
      ),
      GoRoute(
        path: '/settings/other',
        builder: (context, state) => const _OtherConfigRoute(),
      ),
      GoRoute(
        path: '/txt-toc-rules',
        builder: (context, state) => const TxtTocRulesScreen(),
      ),
      GoRoute(
        path: '/dict-rules',
        builder: (context, state) => const DictRulesScreen(),
      ),
      GoRoute(
        path: '/about',
        builder: (context, state) => const AboutScreen(),
      ),
      GoRoute(
        path: '/reader/:bookId',
        builder: (context, state) {
          final bookId = state.pathParameters['bookId'] ?? '';
          return _ReaderRoute(bookId: bookId);
        },
      ),
      GoRoute(
        path: '/audio/:bookId',
        builder: (context, state) {
          final bookId = state.pathParameters['bookId'] ?? '';
          return _AudioRoute(bookId: bookId);
        },
      ),
      GoRoute(
        path: '/manga/:bookId',
        builder: (context, state) {
          final bookId = state.pathParameters['bookId'] ?? '';
          return _MangaRoute(bookId: bookId);
        },
      ),
      GoRoute(
        path: '/video/:bookId',
        builder: (context, state) {
          final bookId = state.pathParameters['bookId'] ?? '';
          return _VideoRoute(bookId: bookId);
        },
      ),
    ],
  );
});

void _openBookReaderRoute(BuildContext context, Book book) {
  switch (book.mediaType) {
    case BookMediaType.text:
    case BookMediaType.epub:
      unawaited(context.push('/reader/${book.id}'));
    case BookMediaType.audio:
      unawaited(context.push('/audio/${book.id}'));
    case BookMediaType.manga:
      unawaited(context.push('/manga/${book.id}'));
    case BookMediaType.video:
      unawaited(context.push('/video/${book.id}'));
  }
}

class _AdaptiveNavHost extends ConsumerWidget {
  const _AdaptiveNavHost({required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    final isDark = settings.themePreset == ThemePreset.inkDark;
    final tokens = context.tokens;

    return AdaptiveShell(
      items: _mainNavItems,
      currentIndex: navigationShell.currentIndex,
      onSelect: (index) {
        navigationShell.goBranch(
          index,
          initialLocation: index == navigationShell.currentIndex,
        );
      },
      onSearchTap: () => unawaited(context.push('/search')),
      onSearchLongPress: () {
        if (settings.aiAssistantEnabled) {
          unawaited(context.push('/ai'));
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              behavior: SnackBarBehavior.floating,
              content: Text('AI 助手长按入口已在设置中关闭'),
            ),
          );
        }
      },
      railFooter: IconButton(
        tooltip: isDark ? '切换纸感浅色' : '切换暗夜深色',
        onPressed: () =>
            ref.read(appSettingsProvider.notifier).cycleLightDarkTheme(),
        icon: Icon(
          isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
          size: 19,
          color: tokens.inkSecondary,
        ),
      ),
      body: navigationShell,
    );
  }
}

class _BookshelfTab extends ConsumerWidget {
  const _BookshelfTab();

  Future<void> _handleImport(BuildContext context, WidgetRef ref) async {
    try {
      final imported = await ref.read(localBookImporterProvider).pickAndImport();
      if (imported == null || !context.mounted) {
        return;
      }
      ref.read(booksProvider.notifier).addImportedBook(imported);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('已导入《${imported.title}》 (${imported.totalChapters} 章)'),
        ),
      );
      unawaited(context.push('/reader/${imported.id}'));
    } catch (error) {
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('导入失败: $error'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final books = ref.watch(booksProvider);
    final groups = ref.watch(bookGroupsProvider);
    final settings = ref.watch(appSettingsProvider);
    final onlineService = ref.read(onlineBookServiceProvider);

    return BookshelfScreen(
      books: books,
      userGroups: groups,
      layout: settings.bookshelfLayout,
      sort: settings.bookshelfSort,
      gridColumns: settings.bookshelfGridColumns,
      onOpenBook: (book) => _openBookReaderRoute(context, book),
      onOpenBookInfo: (book) => unawaited(
        context.push(
          '/book-info',
          extra: BookInfoRouteArgs(initialBook: book),
        ),
      ),
      onToggleLayout: () =>
          ref.read(appSettingsProvider.notifier).toggleBookshelfLayout(),
      onChangeSort: (sort) => ref
          .read(appSettingsProvider.notifier)
          .updateSettings(settings.copyWith(bookshelfSort: sort)),
      onChangeGridColumns: (cols) => ref
          .read(appSettingsProvider.notifier)
          .updateSettings(settings.copyWith(bookshelfGridColumns: cols)),
      onImportLocalBook: () => unawaited(_handleImport(context, ref)),
      onRefreshAllToc: () async {
        final updated = await onlineService.refreshAllOnlineBooksToc(books);
        await ref.read(booksProvider.notifier).refresh();
        return updated;
      },
      onRefreshBookToc: (book) async {
        await onlineService.refreshBookToc(book);
        await ref.read(booksProvider.notifier).refresh();
      },
      onCreateGroup: (name) =>
          ref.read(bookGroupsProvider.notifier).createGroup(name),
      onDeleteGroup: (id) =>
          ref.read(bookGroupsProvider.notifier).removeGroup(id),
      onChangeBookGroup: (book, groupId) =>
          ref.read(booksProvider.notifier).updateBookGroup(book.id, groupId),
      onUpdateBook: (updated) =>
          ref.read(booksProvider.notifier).updateBook(updated),
      onOpenChangeSource: (book) => unawaited(
        context.push(
          '/book-info',
          extra: BookInfoRouteArgs(
            initialBook: book,
            autoOpenChangeSource: true,
          ),
        ),
      ),
      onEditBookSource: (book) {
        final sources = ref.read(sourcesProvider);
        BookSource? matched;
        for (final s in sources) {
          if (s.url == book.sourceUrl || s.url == book.originUrl) {
            matched = s;
            break;
          }
        }
        if (matched == null) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              behavior: SnackBarBehavior.floating,
              content: Text('未找到该书籍对应的书源'),
            ),
          );
          return;
        }
        unawaited(context.push('/sources/edit', extra: matched));
      },
      onClearBookCache: (book) =>
          ref.read(chapterRepositoryProvider).clearCachedChaptersForBook(book.id),
      onDeleteBook: (book) {
        unawaited(ref.read(booksProvider.notifier).removeBook(book.id));
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text('已移除《${book.title}》'),
          ),
        );
      },
      onOpenSources: () => unawaited(context.push('/sources')),
    );
  }
}

class _DiscoverTab extends ConsumerWidget {
  const _DiscoverTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sources = ref.watch(sourcesProvider);
    final service = ref.read(onlineBookServiceProvider);

    return DiscoverScreen(
      sources: sources,
      onOpenSources: () => unawaited(context.push('/sources')),
      onOpenSearch: () => unawaited(context.push('/search')),
      onResolveExploreKinds: (source) => service.resolveExploreKinds(source),
      onResolveLoginUi: (source) => service.resolveLoginUi(source),
      onResolveLoginWebUrl: (source) => service.resolveLoginWebUrl(source),
      onExecuteLoginAction: (source, action, formValues) async {
        final res = await service.executeLoginAction(
          source,
          action,
          formValues: formValues,
          onVariableChanged: (variable) {
            unawaited(
              ref
                  .read(sourcesProvider.notifier)
                  .saveSourceVariable(source, variable),
            );
          },
        );
        if (res.updatedVariable != null) {
          await ref
              .read(sourcesProvider.notifier)
              .saveSourceVariable(source, res.updatedVariable!);
        }
        return DiscoverActionFeedback(
          updatedVariable: res.updatedVariable,
          updatedUiData: res.updatedUiData,
          refreshUi: res.refreshUi,
          refreshExplore: res.refreshExplore,
          toasts: res.toasts,
          message: res.value?.toString(),
        );
      },
      onExecuteExploreAction: (source, kind, formValues) async {
        final res = await service.executeExploreAction(
          source,
          kind,
          formValues: formValues,
          onVariableChanged: (variable) {
            unawaited(
              ref
                  .read(sourcesProvider.notifier)
                  .saveSourceVariable(source, variable),
            );
          },
        );
        if (res.updatedVariable != null) {
          await ref
              .read(sourcesProvider.notifier)
              .saveSourceVariable(source, res.updatedVariable!);
        }
        return DiscoverActionFeedback(
          updatedVariable: res.updatedVariable,
          updatedUiData: res.updatedUiData,
          refreshUi: res.refreshUi,
          refreshExplore: res.refreshExplore,
          toasts: res.toasts,
          message: res.value?.toString(),
        );
      },
      onSaveSourceVariable: (source, newVar) =>
          ref.read(sourcesProvider.notifier).saveSourceVariable(source, newVar),
      onExplore: (source, url, page) =>
          service.exploreSource(source, url, page: page),
      onVerifyInWebView: (url, title, headers) async {
        final res = await ref.read(webViewBridgeProvider).openInteractiveBrowser(
              url: url,
              title: title,
              headers: headers,
            );
        return res.completed;
      },
      onOpenBookInfo: (item) => unawaited(
        context.push(
          '/book-info',
          extra: BookInfoRouteArgs(searchItem: item),
        ),
      ),
    );
  }
}

class _ReadRecordTab extends ConsumerWidget {
  const _ReadRecordTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final records = ref.watch(readRecordsProvider);
    final settings = ref.watch(appSettingsProvider);
    final books = ref.watch(booksProvider);

    return ReadRecordScreen(
      bookRecords: records.bookRecords,
      dailyRecords: records.dailyRecords,
      dailyGoalMinutes: settings.dailyReadGoalMinutes,
      onChangeDailyGoal: (mins) => ref
          .read(appSettingsProvider.notifier)
          .updateSettings(settings.copyWith(dailyReadGoalMinutes: mins)),
      onClearRecords: () => ref.read(readRecordsProvider.notifier).clearAll(),
      onOpenBook: (bookId) {
        for (final book in books) {
          if (book.id == bookId) {
            _openBookReaderRoute(context, book);
            return;
          }
        }
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text('该书籍已不在当前书架中'),
          ),
        );
      },
    );
  }
}

class _MyTab extends ConsumerWidget {
  const _MyTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    final sources = ref.watch(sourcesProvider);
    final replaceRules = ref.watch(replaceRulesProvider);
    final bookmarks = ref.watch(allBookmarksProvider);

    return MyScreen(
      settings: settings,
      sourceCount: sources.length,
      replaceRuleCount: replaceRules.length,
      bookmarkCount: bookmarks.length,
      onUpdateSettings: (next) =>
          ref.read(appSettingsProvider.notifier).updateSettings(next),
      onOpenSources: () => unawaited(context.push('/sources')),
      onOpenTxtTocRules: () => unawaited(context.push('/txt-toc-rules')),
      onOpenReplaceRules: () => unawaited(context.push('/replace-rules')),
      onOpenDictRules: () => unawaited(context.push('/dict-rules')),
      onOpenThemeSettings: () => unawaited(context.push('/settings/theme')),
      onOpenAiSettings: () => unawaited(context.push('/settings/ai')),
      onOpenBackupRestore: () => unawaited(context.push('/settings/backup')),
      onOpenCacheManage: () => unawaited(context.push('/cache-manage')),
      onOpenOtherSettings: () => unawaited(context.push('/settings/other')),
      onOpenBookmarks: () => unawaited(context.push('/bookmarks')),
      onOpenReadRecord: () => context.go('/read-record'),
      onOpenAbout: () => unawaited(context.push('/about')),
    );
  }
}

class _SearchRoute extends ConsumerWidget {
  const _SearchRoute();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shelfBooks = ref.watch(booksProvider);
    final keywords = ref.watch(searchKeywordsProvider);
    final sources = ref.watch(sourcesProvider);
    final onlineService = ref.read(onlineBookServiceProvider);

    final groups = sources
        .where((s) => s.enabled && s.group.trim().isNotEmpty)
        .map((s) => s.group.trim())
        .toSet()
        .toList()
      ..sort();

    return SearchScreen(
      bookshelfBooks: shelfBooks,
      historyKeywords: keywords,
      availableSourceGroups: groups,
      onSearch: (keyword, {groupFilter}) => onlineService
          .searchAcrossEnabledSources(keyword, groupFilter: groupFilter),
      onRecordKeyword: (word) =>
          ref.read(searchKeywordsProvider.notifier).recordKeyword(word),
      onRemoveKeyword: (word) =>
          ref.read(searchKeywordsProvider.notifier).removeKeyword(word),
      onClearKeywords: () =>
          ref.read(searchKeywordsProvider.notifier).clearAll(),
      onOpenBookshelfBook: (book) => unawaited(
        context.push(
          '/book-info',
          extra: BookInfoRouteArgs(initialBook: book),
        ),
      ),
      onOpenAggregatedResult: (agg) {
        final candidates = agg.candidates
            .map(
              (c) => BookSourceCandidate(
                bookUrl: c.bookUrl,
                sourceUrl: c.sourceUrl,
                sourceName: c.sourceName,
                latestChapter: c.latestChapter,
                intro: c.intro,
              ),
            )
            .toList(growable: false);
        unawaited(
          context.push(
            '/book-info',
            extra: BookInfoRouteArgs(
              searchItem: agg.primary,
              candidates: candidates,
            ),
          ),
        );
      },
    );
  }
}

class _BookInfoRoute extends ConsumerStatefulWidget {
  const _BookInfoRoute({required this.args});

  final BookInfoRouteArgs args;

  @override
  ConsumerState<_BookInfoRoute> createState() => _BookInfoRouteState();
}

class _BookInfoRouteState extends ConsumerState<_BookInfoRoute> {
  Book? _initialBook;
  List<BookChapter> _initialChapters = const <BookChapter>[];
  String? _initialError;
  String? _initialChallengeUrl;
  Map<String, String> _initialChallengeHeaders = const <String, String>{};
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    unawaited(_prepare());
  }

  String _fallbackOnlineBookId(String sourceUrl, String bookUrl) {
    final input = '$sourceUrl|$bookUrl';
    var hash = 0x811C9DC5;
    for (final unit in input.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0x7FFFFFFF;
    }
    return 'net-${hash.toRadixString(16)}';
  }

  Book _fallbackBookFromItem(DiscoverSearchBook item) => Book(
        id: _fallbackOnlineBookId(item.sourceUrl, item.bookUrl),
        title: item.title,
        author: item.author,
        mediaType: BookMediaType.text,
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

  Future<void> _prepare() async {
    final shelfBooks = ref.read(booksProvider);
    final onlineService = ref.read(onlineBookServiceProvider);
    final chapterRepo = ref.read(chapterRepositoryProvider);

    var book = widget.args.initialBook;
    if (book == null && widget.args.searchItem != null) {
      final item = widget.args.searchItem!;
      for (final existing in shelfBooks) {
        if (existing.bookUrl == item.bookUrl ||
            (existing.title == item.title && existing.author == item.author)) {
          book = existing;
          break;
        }
      }
      if (book == null) {
        try {
          final fetched = await onlineService.fetchBookDetailsAndChapters(item);
          if (!mounted) {
            return;
          }
          setState(() {
            _initialBook = fetched.book;
            _initialChapters = fetched.chapters;
            _initialError = null;
            _initialChallengeUrl = null;
            _initialChallengeHeaders = const <String, String>{};
            _ready = true;
          });
        } on AntiBotChallengeException catch (error) {
          if (!mounted) {
            return;
          }
          setState(() {
            _initialBook = _fallbackBookFromItem(item);
            _initialChapters = const <BookChapter>[];
            _initialError = error.message;
            _initialChallengeUrl = error.challengeUrl;
            _initialChallengeHeaders = error.headers;
            _ready = true;
          });
        } catch (error) {
          if (!mounted) {
            return;
          }
          setState(() {
            _initialBook = _fallbackBookFromItem(item);
            _initialChapters = const <BookChapter>[];
            _initialError = '详情或目录加载失败: $error';
            _ready = true;
          });
        }
        return;
      }
    }

    if (book == null) {
      if (mounted) {
        setState(() => _ready = true);
      }
      return;
    }

    final chapters = await chapterRepo.listChapters(book.id);
    if (!mounted) {
      return;
    }
    setState(() {
      _initialBook = book;
      _initialChapters = chapters;
      _ready = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    if (!_ready) {
      return Scaffold(
        backgroundColor: tokens.canvasBg,
        appBar: AppBar(title: const Text('书籍详情')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    final book = _initialBook;
    if (book == null) {
      return Scaffold(
        backgroundColor: tokens.canvasBg,
        appBar: AppBar(title: const Text('书籍详情')),
        body: const Center(child: Text('未提供有效书籍信息')),
      );
    }

    final shelfBooks = ref.watch(booksProvider);
    final userGroups = ref.watch(bookGroupsProvider);
    final onlineService = ref.read(onlineBookServiceProvider);
    final isInShelf = shelfBooks.any((b) => b.id == book.id);

    return BookInfoScreen(
      initialBook: book,
      initialChapters: _initialChapters,
      isInBookshelf: isInShelf,
      userGroups: userGroups,
      initialCandidates: widget.args.candidates,
      autoOpenChangeSource: widget.args.autoOpenChangeSource,
      initialError: _initialError,
      initialChallengeUrl: _initialChallengeUrl,
      initialChallengeHeaders: _initialChallengeHeaders,
      onVerifyInWebView: (url, title, headers) async {
        final res = await ref.read(webViewBridgeProvider).openInteractiveBrowser(
              url: url,
              title: title,
              headers: headers,
            );
        return res.completed;
      },
      onRefreshDetail: (current) async {
        final refreshed = await onlineService.refreshBookDetailAndToc(current);
        if (shelfBooks.any((b) => b.id == refreshed.book.id)) {
          ref.read(booksProvider.notifier).addImportedBook(refreshed.book);
        }
        return refreshed;
      },
      onLoadCandidates: (current) async {
        final matched = await onlineService.searchAcrossEnabledSources(
          current.title,
        );
        final flat = <BookSourceCandidate>[];
        for (final agg in matched) {
          for (final item in agg.candidates) {
            flat.add(
              BookSourceCandidate(
                bookUrl: item.bookUrl,
                sourceUrl: item.sourceUrl,
                sourceName: item.sourceName,
                latestChapter: item.latestChapter,
                intro: item.intro,
              ),
            );
          }
        }
        return flat;
      },
      onSwitchSource: (currentBook, candidate) async {
        final item = DiscoverSearchBook(
          title: currentBook.title,
          author: currentBook.author,
          bookUrl: candidate.bookUrl,
          sourceUrl: candidate.sourceUrl,
          sourceName: candidate.sourceName,
          coverUrl: currentBook.coverUrl,
          latestChapter: candidate.latestChapter,
          intro: candidate.intro,
        );
        final fetched = await onlineService.fetchBookDetailsAndChapters(item);
        final updated = currentBook.copyWith(
          coverUrl: fetched.book.coverUrl ?? currentBook.coverUrl,
          originUrl: fetched.book.originUrl,
          originName: candidate.sourceName,
          bookUrl: candidate.bookUrl,
          sourceUrl: candidate.sourceUrl,
          tocUrl: fetched.book.tocUrl,
          intro: fetched.book.intro.isEmpty
              ? currentBook.intro
              : fetched.book.intro,
          kind: fetched.book.kind.isEmpty ? currentBook.kind : fetched.book.kind,
          latestChapterTitle: fetched.book.latestChapterTitle,
          totalChapters: fetched.chapters.isEmpty
              ? currentBook.totalChapters
              : fetched.chapters.length,
        );
        final reindexed = fetched.chapters
            .map((c) => c.copyWith(bookId: updated.id))
            .toList(growable: false);
        if (shelfBooks.any((b) => b.id == updated.id)) {
          await onlineService.addOrUpdateBookOnShelf(updated, reindexed);
          ref.read(booksProvider.notifier).addImportedBook(updated);
        }
        return (book: updated, chapters: reindexed);
      },
      onChangeGroup: (targetBook, groupId) =>
          ref.read(booksProvider.notifier).updateBookGroup(targetBook.id, groupId),
      onAddToBookshelf: (targetBook, chapters) async {
        await onlineService.addOrUpdateBookOnShelf(targetBook, chapters);
        ref.read(booksProvider.notifier).addImportedBook(targetBook);
      },
      onRemoveFromBookshelf: (targetBook) =>
          ref.read(booksProvider.notifier).removeBook(targetBook.id),
      onStartReading: (targetBook, chapters, {chapterIndex}) async {
        final toOpen = chapterIndex != null
            ? targetBook.copyWith(
                currentChapterIndex: chapterIndex,
                currentChapterTitle:
                    chapterIndex >= 0 && chapterIndex < chapters.length
                        ? chapters[chapterIndex].title
                        : targetBook.currentChapterTitle,
                currentPageIndex: 0,
              )
            : targetBook;
        await onlineService.addOrUpdateBookOnShelf(toOpen, chapters);
        ref.read(booksProvider.notifier).addImportedBook(toOpen);
        if (!context.mounted) {
          return;
        }
        _openBookReaderRoute(context, toOpen);
      },
    );
  }
}

Future<List<AiToolDefinition>> _resolveAppAiTools(
  WidgetRef ref,
  AppSettings settings,
) {
  return buildAppAiTools(
    bookRepo: ref.read(bookRepositoryProvider),
    readRecordRepo: ref.read(readRecordRepositoryProvider),
    sourceRepo: ref.read(bookSourceRepositoryProvider),
    onlineService: ref.read(onlineBookServiceProvider),
    mcpClient: ref.read(aiMcpClientProvider),
    settings: settings,
  );
}

class _AiRoute extends ConsumerWidget {
  const _AiRoute();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    return AiAssistantScreen(
      modelName: settings.aiModel,
      settings: settings,
      chatService: ref.read(aiChatServiceProvider),
      resolveTools: () => _resolveAppAiTools(ref, settings),
      onOpenSettings: () => unawaited(context.push('/settings/ai')),
    );
  }
}

class _ReplaceRulesRoute extends ConsumerWidget {
  const _ReplaceRulesRoute();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rules = ref.watch(replaceRulesProvider);
    return ReplaceRuleManageScreen(
      rules: rules,
      onUpsertRule: (rule) =>
          ref.read(replaceRulesProvider.notifier).upsertRule(rule),
      onToggleRule: (id, enabled) =>
          ref.read(replaceRulesProvider.notifier).toggleEnabled(id, enabled),
      onDeleteRule: (id) =>
          ref.read(replaceRulesProvider.notifier).removeRule(id),
    );
  }
}

class _AllBookmarksRoute extends ConsumerWidget {
  const _AllBookmarksRoute();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bookmarks = ref.watch(allBookmarksProvider);
    final books = ref.watch(booksProvider);
    final map = <String, Book>{for (final b in books) b.id: b};

    return AllBookmarksScreen(
      bookmarks: bookmarks,
      booksById: map,
      onOpenBookmark: (bm) {
        final book = map[bm.bookId];
        if (book != null) {
          _openBookReaderRoute(context, book);
        }
      },
      onDeleteBookmark: (bm) =>
          ref.read(allBookmarksProvider.notifier).removeBookmark(bm),
    );
  }
}

class _CacheManageRoute extends ConsumerWidget {
  const _CacheManageRoute();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final chapterRepo = ref.read(chapterRepositoryProvider);
    return CacheManageScreen(
      onCountCachedChapters: chapterRepo.countCachedOnlineChapters,
      onClearCachedChapters: chapterRepo.clearCachedOnlineChapters,
    );
  }
}

class _ThemeConfigRoute extends ConsumerWidget {
  const _ThemeConfigRoute();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    return ThemeConfigScreen(
      settings: settings,
      onUpdateSettings: (next) =>
          ref.read(appSettingsProvider.notifier).updateSettings(next),
    );
  }
}

class _AiConfigRoute extends ConsumerWidget {
  const _AiConfigRoute();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    return AiConfigScreen(
      settings: settings,
      onUpdateSettings: (next) =>
          ref.read(appSettingsProvider.notifier).updateSettings(next),
      onFetchModels: (baseUrl, apiKey) => ref
          .read(aiChatServiceProvider)
          .fetchModels(baseUrl: baseUrl, apiKey: apiKey),
      onTestMcpServer: (server) async {
        final tools = await ref.read(aiMcpClientProvider).listTools(server);
        return tools.length;
      },
    );
  }
}

class _BackupConfigRoute extends ConsumerWidget {
  const _BackupConfigRoute();

  Future<String> _exportLocalJson(WidgetRef ref) async {
    final json =
        await ref.read(webDavSyncRepositoryProvider).exportLocalBackupJson();
    Directory baseDir;
    try {
      baseDir = await getApplicationDocumentsDirectory();
    } catch (_) {
      baseDir = Directory.systemTemp;
    }
    final backupsDir = Directory(p.join(baseDir.path, 'backups'));
    if (!backupsDir.existsSync()) {
      await backupsDir.create(recursive: true);
    }
    final ts = DateTime.now().millisecondsSinceEpoch;
    final outFile = File(p.join(backupsDir.path, 'legado_backup_$ts.json'));
    await outFile.writeAsString(json, flush: true);
    return '已导出备份至: ${outFile.path}';
  }

  Future<String> _importLocalJson(WidgetRef ref) async {
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const <String>['json'],
    );
    if (picked == null || picked.files.isEmpty) {
      return '已取消导入';
    }
    final file = picked.files.first;
    final String raw;
    if (file.path != null && file.path!.isNotEmpty) {
      raw = await File(file.path!).readAsString();
    } else if (file.bytes != null) {
      raw = utf8.decode(file.bytes!, allowMalformed: true);
    } else {
      throw StateError('无法读取所选备份文件');
    }
    final summary = await ref
        .read(webDavSyncRepositoryProvider)
        .importLocalBackupJson(raw);
    return '已从本地导入 (${summary.bookCount} 本书 / ${summary.sourceCount} 条书源)';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    final syncRepo = ref.read(webDavSyncRepositoryProvider);
    return BackupConfigScreen(
      settings: settings,
      onUpdateSettings: (next) =>
          ref.read(appSettingsProvider.notifier).updateSettings(next),
      onTestWebDav: syncRepo.testConnection,
      onPushWebDav: () async {
        final summary = await syncRepo.pushToRemote();
        return 'WebDAV 上传成功 (${summary?.bookCount ?? 0} 本书 / ${summary?.sourceCount ?? 0} 条书源)';
      },
      onPullWebDav: () async {
        final summary = await syncRepo.pullFromRemote();
        return 'WebDAV 恢复成功 (${summary?.bookCount ?? 0} 本书 / ${summary?.sourceCount ?? 0} 条书源)';
      },
      onExportLocalJson: () => _exportLocalJson(ref),
      onImportLocalJson: () => _importLocalJson(ref),
    );
  }
}

class _OtherConfigRoute extends ConsumerWidget {
  const _OtherConfigRoute();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    return OtherConfigScreen(
      settings: settings,
      onUpdateSettings: (next) =>
          ref.read(appSettingsProvider.notifier).updateSettings(next),
    );
  }
}

class _ReaderRoute extends ConsumerStatefulWidget {
  const _ReaderRoute({required this.bookId});

  final String bookId;

  @override
  ConsumerState<_ReaderRoute> createState() => _ReaderRouteState();
}

class _ReaderRouteState extends ConsumerState<_ReaderRoute> {
  List<BookChapter> _chapters = const <BookChapter>[];
  bool _loadedChapters = false;
  bool _verifyingChallenge = false;
  String? _loadError;
  String? _challengeUrl;
  Map<String, String> _challengeHeaders = const <String, String>{};
  late final ReadRecordsNotifier _readRecordsNotifier;
  Book? _activeBook;
  int _sessionStartMs = 0;

  @override
  void initState() {
    super.initState();
    _readRecordsNotifier = ref.read(readRecordsProvider.notifier);
    _sessionStartMs = DateTime.now().millisecondsSinceEpoch;
    unawaited(_loadMetadata());
  }

  @override
  void dispose() {
    final book = _activeBook;
    if (book != null && _sessionStartMs > 0) {
      final delta = DateTime.now().millisecondsSinceEpoch - _sessionStartMs;
      if (delta > 0) {
        unawaited(_readRecordsNotifier.recordDuration(book: book, deltaMs: delta));
      }
    }
    super.dispose();
  }

  Future<void> _loadMetadata({bool allowAutoVerify = true}) async {
    final books = ref.read(booksProvider);
    final book = _findBook(books, widget.bookId);
    if (book == null) {
      if (mounted) {
        setState(() => _loadedChapters = true);
      }
      return;
    }
    _activeBook = book;
    if (mounted) {
      setState(() {
        _loadedChapters = false;
        _loadError = null;
      });
    }
    final onlineService = ref.read(onlineBookServiceProvider);
    try {
      final chapters = await onlineService.ensureChaptersLoaded(book);
      await ref.read(bookmarksMapProvider.notifier).loadForBook(book.id);
      await ref.read(highlightsMapProvider.notifier).loadForBook(book.id);
      if (!mounted) {
        return;
      }
      setState(() {
        _chapters = chapters;
        _loadError = null;
        _challengeUrl = null;
        _challengeHeaders = const <String, String>{};
        _loadedChapters = true;
      });
    } on AntiBotChallengeException catch (error) {
      if (!mounted) {
        return;
      }
      if (allowAutoVerify && !_verifyingChallenge) {
        _verifyingChallenge = true;
        try {
          final res =
              await ref.read(webViewBridgeProvider).openInteractiveBrowser(
                    url: error.challengeUrl,
                    title: '${book.title} - 人机验证',
                    headers: error.headers,
                  );
          if (res.completed && mounted) {
            await _loadMetadata(allowAutoVerify: false);
            return;
          }
        } finally {
          _verifyingChallenge = false;
        }
      }
      if (!mounted) {
        return;
      }
      setState(() {
        _loadError = error.message;
        _challengeUrl = error.challengeUrl;
        _challengeHeaders = error.headers;
        _loadedChapters = true;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _loadError = '加载书籍目录失败: $error';
        _loadedChapters = true;
      });
    }
  }

  void _openChangeSourceSheet(BuildContext context, Book currentBook) {
    final onlineService = ref.read(onlineBookServiceProvider);
    unawaited(
      showFloatingSheet<void>(
        context: context,
        title: '更换书源',
        builder: (sheetContext) => SizedBox(
          height: 360,
          child: FutureBuilder<List<AggregatedSearchBook>>(
            future: onlineService.searchAcrossEnabledSources(currentBook.title),
            builder: (ctx, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              final groups = snapshot.data ?? const <AggregatedSearchBook>[];
              final candidates = <DiscoverSearchBook>[
                for (final agg in groups) ...agg.candidates,
              ];
              if (candidates.isEmpty) {
                return Center(
                  child: Text(
                    '未在其他已启用书源找到「${currentBook.title}」',
                    style: Theme.of(ctx).textTheme.bodySmall,
                  ),
                );
              }
              return ListView.separated(
                itemCount: candidates.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (itemCtx, idx) {
                  final candidate = candidates[idx];
                  final isCurrent = candidate.sourceUrl == currentBook.sourceUrl;
                  return FloatingCard(
                    padding: const EdgeInsets.all(12),
                    borderColor: isCurrent ? itemCtx.tokens.accent : null,
                    onTap: () async {
                      Navigator.of(sheetContext).pop();
                      final fetched =
                          await onlineService.fetchBookDetailsAndChapters(
                        candidate,
                      );
                      final updated = currentBook.copyWith(
                        originUrl: fetched.book.originUrl,
                        originName: candidate.sourceName,
                        bookUrl: candidate.bookUrl,
                        sourceUrl: candidate.sourceUrl,
                        tocUrl: fetched.book.tocUrl,
                        latestChapterTitle: fetched.book.latestChapterTitle,
                        totalChapters: fetched.chapters.isEmpty
                            ? currentBook.totalChapters
                            : fetched.chapters.length,
                      );
                      final reindexed = fetched.chapters
                          .map((c) => c.copyWith(bookId: updated.id))
                          .toList(growable: false);
                      await onlineService.addOrUpdateBookOnShelf(
                        updated,
                        reindexed,
                      );
                      ref.read(booksProvider.notifier).addImportedBook(updated);
                      if (mounted) {
                        setState(() => _chapters = reindexed);
                      }
                    },
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          candidate.sourceName,
                          style: Theme.of(itemCtx).textTheme.titleSmall,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          candidate.latestChapter.isEmpty
                              ? candidate.bookUrl
                              : candidate.latestChapter,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(itemCtx).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final books = ref.watch(booksProvider);
    final book = _findBook(books, widget.bookId);
    if (book == null) {
      return Scaffold(
        backgroundColor: context.tokens.canvasBg,
        appBar: AppBar(title: const Text('阅读器')),
        body: const Center(child: Text('未找到对应书籍')),
      );
    }
    _activeBook = book;

    final settings = ref.watch(appSettingsProvider);
    final sources = ref.watch(sourcesProvider);
    final bookmarks =
        ref.watch(bookmarksMapProvider)[book.id] ?? const <Bookmark>[];
    final highlights =
        ref.watch(highlightsMapProvider)[book.id] ?? const <ReadingHighlight>[];
    final onlineService = ref.read(onlineBookServiceProvider);
    final sourceHeaders = onlineService.headersForBook(book, sources);

    BookSource? matchedSource;
    final targetSourceUrl =
        book.sourceUrl.isNotEmpty ? book.sourceUrl : book.originUrl;
    for (final s in sources) {
      if (s.url == targetSourceUrl || s.name == book.originName) {
        matchedSource = s;
        break;
      }
    }

    if (!_loadedChapters) {
      return Scaffold(
        backgroundColor: context.tokens.canvasBg,
        body: Center(
          child: Text(
            '正在打开《${book.title}》...',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ),
      );
    }

    if (_loadError != null && _chapters.isEmpty) {
      return Scaffold(
        backgroundColor: context.tokens.canvasBg,
        appBar: AppBar(title: Text(book.title)),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: FloatingCard(
              padding: const EdgeInsets.all(18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    _loadError!,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: <Widget>[
                      if (_challengeUrl != null)
                        MinimalPill(
                          label: '打开 WebView 验证',
                          icon: Icons.verified_user_outlined,
                          selected: true,
                          onTap: () async {
                            final url = _challengeUrl!;
                            final res = await ref
                                .read(webViewBridgeProvider)
                                .openInteractiveBrowser(
                                  url: url,
                                  title: '${book.title} - 人机验证',
                                  headers: _challengeHeaders,
                                );
                            if (res.completed && mounted) {
                              await _loadMetadata(allowAutoVerify: false);
                            }
                          },
                        ),
                      MinimalPill(
                        label: '重试加载目录',
                        selected: _challengeUrl == null,
                        onTap: () => unawaited(_loadMetadata()),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return ReaderScreen(
      book: book,
      chapters: _chapters,
      matchedSource: matchedSource,
      sourceHeaders: sourceHeaders,
      loadChapterContent: (chapter, {forceRefresh = false}) =>
          onlineService.loadChapterContent(
        book,
        chapter,
        applyReplaceRules: settings.enableReplaceRules,
        forceRefresh: forceRefresh,
      ),
      readerSettings: settings.reader,
      themePreset: settings.themePreset,
      accentPreset: settings.accentPreset,
      bookmarks: bookmarks,
      highlights: highlights,
      onAddBookmark: (bm) =>
          ref.read(bookmarksMapProvider.notifier).addBookmark(bm),
      onRemoveBookmark: (id) =>
          ref.read(bookmarksMapProvider.notifier).removeBookmark(book.id, id),
      onUpsertHighlight: (hl) =>
          ref.read(highlightsMapProvider.notifier).upsertHighlight(hl),
      onRemoveHighlight: (id) =>
          ref.read(highlightsMapProvider.notifier).removeHighlight(book.id, id),
      onSearchInBook: (query) =>
          onlineService.searchInBook(book.id, query),
      onOpenChangeSource: book.isLocal
          ? null
          : () => _openChangeSourceSheet(context, book),
      onOpenBookInfo: () async {
        await context.push(
          '/book-info',
          extra: BookInfoRouteArgs(initialBook: book),
        );
        final refreshedChapters =
            await ref.read(chapterRepositoryProvider).listChapters(book.id);
        if (mounted && refreshedChapters.isNotEmpty) {
          setState(() => _chapters = refreshedChapters);
        }
      },
      onOpenReplaceRules: () => context.push('/replace-rules'),
      onAddReplaceRule: (rule) =>
          ref.read(replaceRulesProvider.notifier).upsertRule(rule),
      onSaveSourceVariable: (sourceUrl, variableJson) async {
        await ref
            .read(bookSourceRepositoryProvider)
            .setSourceVariable(sourceUrl, variableJson);
        await ref.read(sourcesProvider.notifier).refresh();
      },
      onOpenBrowserUrl: (url, {title = '浏览器', headers = const <String, String>{}}) async {
        await ref.read(webViewBridgeProvider).openInteractiveBrowser(
              url: url,
              title: title,
              headers: headers,
            );
      },
      onVerifyInWebView: (url, title, headers) async {
        final res = await ref.read(webViewBridgeProvider).openInteractiveBrowser(
              url: url,
              title: title,
              headers: headers,
            );
        return res.completed;
      },
      onResolveLoginUi: (source) => onlineService.resolveLoginUi(source),
      onResolveLoginWebUrl: (source) => onlineService.resolveLoginWebUrl(source),
      onExecuteLoginAction: (source, action, formValues) async {
        final res = await onlineService.executeLoginAction(
          source,
          action,
          formValues: formValues,
          onVariableChanged: (variable) {
            unawaited(
              ref
                  .read(sourcesProvider.notifier)
                  .saveSourceVariable(source, variable),
            );
          },
        );
        if (res.updatedVariable != null) {
          await ref
              .read(sourcesProvider.notifier)
              .saveSourceVariable(source, res.updatedVariable!);
        }
        return ReaderLoginActionFeedback(
          updatedVariable: res.updatedVariable,
          updatedUiData: res.updatedUiData,
          refreshUi: res.refreshUi,
          toasts: res.toasts,
          message: res.value?.toString(),
        );
      },
      dictRules: DictRulesScreen.builtinDicts,
      onProgressChanged: ({
        required int chapterIndex,
        required String chapterTitle,
        required int pageIndex,
        required double progress,
      }) {
        ref.read(booksProvider.notifier).updateReadingProgress(
              bookId: book.id,
              chapterIndex: chapterIndex,
              chapterTitle: chapterTitle,
              pageIndex: pageIndex,
              progress: progress,
            );
      },
      onUpdateReaderSettings: (next) =>
          ref.read(appSettingsProvider.notifier).updateReaderSettings(next),
      onSelectThemePreset: (preset) =>
          ref.read(appSettingsProvider.notifier).setThemePreset(preset),
      aiSheetBuilder: (_, aiCtx) => AiFloatingPanel(
        modelName: settings.aiModel,
        compact: true,
        bookTitle: aiCtx.bookTitle,
        chapterTitle: aiCtx.chapterTitle,
        readingContext: aiCtx.chapterContent,
        settings: settings,
        chatService: ref.read(aiChatServiceProvider),
        resolveTools: () => _resolveAppAiTools(ref, settings),
        onOpenAiConfig: () => unawaited(context.push('/settings/ai')),
      ),
      ttsOverlayBuilder: (
        _,
        onClose,
        chapterTitle,
        chapterText,
        onNextChapter,
        initialStartText,
        initialCharOffset,
        onPlayingChanged,
      ) =>
          FloatingTtsBar(
        bookTitle: book.title,
        chapterTitle: chapterTitle,
        chapterText: chapterText,
        initialStartText: initialStartText,
        initialCharOffset: initialCharOffset,
        onPlayingChanged: onPlayingChanged,
        engine: ref.read(ttsEngineProvider),
        onChapterFinished: onNextChapter,
        onClose: onClose,
      ),
    );
  }
}

class _MediaBookChapterHost extends ConsumerStatefulWidget {
  const _MediaBookChapterHost({
    required this.bookId,
    required this.fallbackTitle,
    required this.builder,
  });

  final String bookId;
  final String fallbackTitle;
  final Widget Function(
    BuildContext context,
    WidgetRef ref,
    Book book,
    List<BookChapter> chapters,
    Map<String, String> headers,
    ValueChanged<int> onChapterChanged,
  ) builder;

  @override
  ConsumerState<_MediaBookChapterHost> createState() =>
      _MediaBookChapterHostState();
}

class _MediaBookChapterHostState extends ConsumerState<_MediaBookChapterHost> {
  List<BookChapter> _chapters = const <BookChapter>[];
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final books = ref.read(booksProvider);
    final book = _findBook(books, widget.bookId);
    if (book == null) {
      if (mounted) {
        setState(() => _loaded = true);
      }
      return;
    }
    final chapters =
        await ref.read(onlineBookServiceProvider).ensureChaptersLoaded(book);
    if (!mounted) {
      return;
    }
    setState(() {
      _chapters = chapters;
      _loaded = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final books = ref.watch(booksProvider);
    final book = _findBook(books, widget.bookId);
    if (book == null) {
      return Scaffold(
        appBar: AppBar(title: Text(widget.fallbackTitle)),
        body: const Center(child: Text('未找到对应书籍')),
      );
    }
    if (!_loaded) {
      return Scaffold(
        backgroundColor: context.tokens.canvasBg,
        appBar: AppBar(title: Text(book.title)),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    final sources = ref.watch(sourcesProvider);
    final headers =
        ref.read(onlineBookServiceProvider).headersForBook(book, sources);

    return widget.builder(
      context,
      ref,
      book,
      _chapters,
      headers,
      (chapterIdx) {
        final total = _chapters.isEmpty ? 1 : _chapters.length;
        final title = chapterIdx >= 0 && chapterIdx < _chapters.length
            ? _chapters[chapterIdx].title
            : book.currentChapterTitle;
        ref.read(booksProvider.notifier).updateReadingProgress(
              bookId: book.id,
              chapterIndex: chapterIdx,
              chapterTitle: title,
              pageIndex: 0,
              progress: ((chapterIdx + 1) / total).clamp(0.0, 1.0),
            );
      },
    );
  }
}

class _AudioRoute extends StatelessWidget {
  const _AudioRoute({required this.bookId});

  final String bookId;

  @override
  Widget build(BuildContext context) {
    return _MediaBookChapterHost(
      bookId: bookId,
      fallbackTitle: '有声听书',
      builder: (ctx, ref, book, chapters, headers, onChapterChanged) {
        return AudioPlayScreen(
          book: book,
          chapters: chapters,
          initialChapterIndex: book.currentChapterIndex,
          requestHeaders: headers,
          loadAudioUrl: (chapter) => ref
              .read(onlineBookServiceProvider)
              .loadMediaStreamUrl(book, chapter),
          onChapterChanged: onChapterChanged,
          onOpenBookInfo: () => unawaited(
            ctx.push('/book-info', extra: BookInfoRouteArgs(initialBook: book)),
          ),
        );
      },
    );
  }
}

class _MangaRoute extends StatelessWidget {
  const _MangaRoute({required this.bookId});

  final String bookId;

  @override
  Widget build(BuildContext context) {
    return _MediaBookChapterHost(
      bookId: bookId,
      fallbackTitle: '漫画阅读',
      builder: (_, ref, book, chapters, headers, onChapterChanged) {
        return MangaReaderScreen(
          book: book,
          chapters: chapters,
          initialChapterIndex: book.currentChapterIndex,
          imageHeaders: headers,
          loadChapterImages: (chapter) => ref
              .read(onlineBookServiceProvider)
              .loadMangaChapterImages(book, chapter),
          onChapterChanged: onChapterChanged,
        );
      },
    );
  }
}

class _VideoRoute extends ConsumerWidget {
  const _VideoRoute({required this.bookId});

  final String bookId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shelfBooks = ref.watch(booksProvider);
    return _MediaBookChapterHost(
      bookId: bookId,
      fallbackTitle: '视频播放',
      builder: (_, innerRef, book, chapters, headers, onChapterChanged) {
        final inShelf = shelfBooks.any((b) => b.id == book.id);
        return VideoPlayerScreen(
          book: book,
          chapters: chapters,
          initialChapterIndex: book.currentChapterIndex,
          httpHeaders: headers,
          inBookshelf: inShelf,
          onToggleShelf: () async {
            if (inShelf) {
              await innerRef.read(booksProvider.notifier).removeBook(book.id);
            } else {
              await innerRef
                  .read(onlineBookServiceProvider)
                  .addOrUpdateBookOnShelf(book, chapters);
              innerRef.read(booksProvider.notifier).addImportedBook(book);
            }
          },
          loadVideoUrl: (chapter) => innerRef
              .read(onlineBookServiceProvider)
              .loadMediaStreamUrl(book, chapter),
          onChapterChanged: onChapterChanged,
        );
      },
    );
  }
}

class _SourceEditRoute extends ConsumerWidget {
  const _SourceEditRoute({this.initialSource});

  final BookSource? initialSource;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return BookSourceEditScreen(
      initialSource: initialSource,
      onSave: (source) => ref.read(sourcesProvider.notifier).saveSource(source),
      onOpenDebug: (source) =>
          unawaited(context.push('/sources/debug', extra: source)),
    );
  }
}

class _SourceDebugRoute extends ConsumerWidget {
  const _SourceDebugRoute({this.source});

  final BookSource? source;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (source == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('书源调试')),
        body: const Center(child: Text('未提供需要调试的书源')),
      );
    }
    return BookSourceDebugScreen(
      source: source!,
      onDebug: (src, queryOrUrl, onEvent) => ref
          .read(onlineBookServiceProvider)
          .debugBookSource(src, queryOrUrl, onEvent),
    );
  }
}

class _SourcesRoute extends ConsumerWidget {
  const _SourcesRoute();

  Future<int> _pickAndImportSourceFile(WidgetRef ref) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const <String>['json', 'html', 'htm', 'txt'],
    );
    if (result == null || result.files.isEmpty) {
      return 0;
    }
    final picked = result.files.first;
    final String raw;
    if (picked.path != null && picked.path!.isNotEmpty) {
      raw = await File(picked.path!).readAsString();
    } else if (picked.bytes != null) {
      raw = utf8.decode(picked.bytes!, allowMalformed: true);
    } else {
      return 0;
    }
    return ref
        .read(sourcesProvider.notifier)
        .importFromJson(raw, sourceUrlHint: picked.name);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sources = ref.watch(sourcesProvider);
    return SourceManageScreen(
      sources: sources,
      onToggleSource: (url, enabled) => ref
          .read(sourcesProvider.notifier)
          .toggleEnabled(url, enabled: enabled),
      onImportJsonText: (rawJson) =>
          ref.read(sourcesProvider.notifier).importFromJson(rawJson),
      onImportJsonFile: () => _pickAndImportSourceFile(ref),
      onDeleteSource: (url) =>
          ref.read(sourcesProvider.notifier).removeSource(url),
      onCreateSource: () => unawaited(context.push('/sources/edit')),
      onEditSource: (source) =>
          unawaited(context.push('/sources/edit', extra: source)),
      onDebugSource: (source) =>
          unawaited(context.push('/sources/debug', extra: source)),
      onValidateSource: (source) =>
          ref.read(onlineBookServiceProvider).validateBookSource(source),
    );
  }
}

Book? _findBook(List<Book> books, String bookId) {
  for (final book in books) {
    if (book.id == bookId) {
      return book;
    }
  }
  return books.isEmpty ? null : books.first;
}
