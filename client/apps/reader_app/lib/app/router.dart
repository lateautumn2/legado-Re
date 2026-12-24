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
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:reader_app/app/ai_conversation_store.dart';
import 'package:reader_app/app/ai_tools_factory.dart';
import 'package:reader_app/app/app_log_screens.dart';
import 'package:reader_app/app/app_log_store.dart';
import 'package:reader_app/app/book_cover_cache.dart';
import 'package:reader_app/app/book_directory_migration.dart';
import 'package:reader_app/app/book_download.dart';
import 'package:reader_app/app/book_download_dialogs.dart';
import 'package:reader_app/app/book_reader_page.dart';
import 'package:reader_app/app/cache_management.dart';
import 'package:reader_app/app/chapter_download_screen.dart';
import 'package:reader_app/app/custom_cover_storage.dart';
import 'package:reader_app/app/discover_kinds_cache.dart';
import 'package:reader_app/app/external_url_launcher.dart';
import 'package:reader_app/app/providers.dart';
import 'package:reader_app/app/webview/paragraph_comment_webview.dart';
import 'package:rule_engine/rule_engine.dart' show DictionaryLookup;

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
    label: '阅读统计',
    shortLabel: '统计',
    icon: Icons.bar_chart_outlined,
    selectedIcon: Icons.bar_chart,
  ),
  AdaptiveNavItem(
    label: '设置',
    icon: Icons.settings_outlined,
    selectedIcon: Icons.settings_rounded,
  ),
];

class SearchRouteArgs {
  const SearchRouteArgs({
    this.initialSelectedSources,
    this.initialQuery,
  });

  final Set<String>? initialSelectedSources;
  final String? initialQuery;
}

class BookInfoRouteArgs {
  const BookInfoRouteArgs({
    this.initialBook,
    this.initialChapters = const <BookChapter>[],
    this.searchItem,
    this.candidates = const <BookSourceCandidate>[],
    this.autoOpenChangeSource = false,
    this.openedFromReader = false,
  });

  final Book? initialBook;
  final List<BookChapter> initialChapters;
  final DiscoverSearchBook? searchItem;
  final List<BookSourceCandidate> candidates;
  final bool autoOpenChangeSource;
  final bool openedFromReader;
}

class BookInfoPopResult {
  const BookInfoPopResult({
    required this.book,
    required this.chapters,
    this.chapterIndex,
  });

  final Book book;
  final List<BookChapter> chapters;
  final int? chapterIndex;
}

class ReaderRouteArgs {
  const ReaderRouteArgs({
    this.origin,
    this.bookmark,
    this.highlight,
    this.transientBook,
    this.transientChapters = const <BookChapter>[],
  });

  final ShelfCoverOrigin? origin;
  final Bookmark? bookmark;
  final ReadingHighlight? highlight;
  final Book? transientBook;
  final List<BookChapter> transientChapters;
}

// material_ui's MaterialApp is not recognized by GoRouter's legacy app
// detection. Declare the page type rather than silently using NoTransitionPage.
MaterialPage<void> _materialPage(GoRouterState state, Widget child) =>
    MaterialPage<void>(
      key: state.pageKey,
      name: state.name ?? state.path,
      arguments: <String, String>{...state.pathParameters, ...state.uri.queryParameters},
      restorationId: state.pageKey.value,
      child: child,
    );

GoRoute _appRoute({
  required String path,
  required Widget Function(BuildContext, GoRouterState) builder,
  List<RouteBase> routes = const [],
}) => GoRoute(
  path: path,
  routes: routes,
  pageBuilder: (context, state) => _materialPage(state, builder(context, state)),
);

final Provider<GoRouter> goRouterProvider = Provider<GoRouter>((ref) {
  Page<void> readingPage(GoRouterState state, Widget child) =>
      ref.read(appSettingsProvider).libraryReading.openAnimation
          ? _materialPage(state, child)
          : NoTransitionPage<void>(key: state.pageKey, child: child);

  final router = GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: '/bookshelf',
    routes: <RouteBase>[
      StatefulShellRoute(
        navigatorContainerBuilder: (context, navigationShell, branches) =>
            AdaptiveBranchTransition(
          currentIndex: navigationShell.currentIndex,
          branches: branches,
        ),
        builder: (context, state, navigationShell) {
          return _AdaptiveNavHost(navigationShell: navigationShell);
        },
        branches: <StatefulShellBranch>[
          StatefulShellBranch(
            routes: <RouteBase>[
              _appRoute(
                path: '/bookshelf',
                builder: (context, state) => const _BookshelfTab(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              _appRoute(
                path: '/discover',
                builder: (context, state) => const _DiscoverTab(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              _appRoute(
                path: '/read-record',
                builder: (context, state) => const _ReadRecordTab(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              _appRoute(
                path: '/my',
                builder: (context, state) => const _MyTab(),
              ),
            ],
          ),
        ],
      ),
      _appRoute(
        path: '/search',
        builder: (context, state) {
          final args = state.extra is SearchRouteArgs
              ? state.extra! as SearchRouteArgs
              : null;
          return _SearchRoute(args: args);
        },
      ),
      _appRoute(
        path: '/book-info',
        builder: (context, state) {
          final args = state.extra is BookInfoRouteArgs
              ? state.extra! as BookInfoRouteArgs
              : const BookInfoRouteArgs();
          return _BookInfoRoute(args: args);
        },
      ),
      _appRoute(
        path: '/book-download',
        builder: (context, state) {
          final args = state.extra;
          if (args is! ChapterDownloadRouteArgs ||
              args.book.isLocal ||
              args.book.mediaType != BookMediaType.text) {
            return Scaffold(
              appBar: AppBar(title: const Text('分章下载')),
              body: const Center(child: Text('请选择一本在线小说')),
            );
          }
          return ChapterDownloadScreen(args: args);
        },
      ),
      _appRoute(
        path: '/ai',
        builder: (context, state) => const _AiRoute(),
      ),
      _appRoute(
        path: '/sources',
        builder: (context, state) => const _SourcesRoute(),
      ),
      _appRoute(
        path: '/sources/edit',
        builder: (context, state) {
          final initial = state.extra is BookSource
              ? state.extra! as BookSource
              : null;
          return _SourceEditRoute(initialSource: initial);
        },
      ),
      _appRoute(
        path: '/sources/debug',
        builder: (context, state) {
          final source = state.extra is BookSource
              ? state.extra! as BookSource
              : null;
          return _SourceDebugRoute(source: source);
        },
      ),
      _appRoute(
        path: '/replace-rules',
        builder: (context, state) => const _ReplaceRulesRoute(),
      ),
      _appRoute(
        path: '/bookmarks',
        builder: (context, state) => const _AllBookmarksRoute(),
      ),
      _appRoute(
        path: '/cache-manage',
        builder: (context, state) => const _CacheManageRoute(),
      ),
      _appRoute(
        path: '/settings/theme',
        builder: (context, state) => const _ThemeConfigRoute(),
      ),
      _appRoute(
        path: '/settings/sources',
        builder: (context, state) => const _SourceSettingsRoute(),
      ),
      _appRoute(
        path: '/settings/ai',
        builder: (context, state) => const _AiConfigRoute(),
      ),
      _appRoute(
        path: '/settings/ai/agents',
        builder: (context, state) => const _AgentManageRoute(),
      ),
      _appRoute(
        path: '/settings/ai/mcp',
        builder: (context, state) => const _McpManageRoute(),
      ),
      _appRoute(
        path: '/settings/tts',
        builder: (context, state) => const _TtsManageRoute(),
      ),
      _appRoute(
        path: '/settings/backup',
        builder: (context, state) => const _BackupConfigRoute(),
      ),
      _appRoute(
        path: '/settings/reading',
        builder: (context, state) => _LibraryReadingSettingsRoute(
          configureStorage: state.uri.queryParameters['configureStorage'] == '1',
        ),
      ),
      _appRoute(
        path: '/settings/covers',
        builder: (context, state) => const _CoverManageRoute(),
      ),
      _appRoute(
        path: '/txt-toc-rules',
        builder: (context, state) => const _TxtTocRulesRoute(),
      ),
      _appRoute(
        path: '/dict-rules',
        builder: (context, state) => const _DictRulesRoute(),
      ),
      _appRoute(
        path: '/about',
        builder: (context, state) => AboutScreen(
          onOpenAgreement: () => unawaited(context.push('/about/agreement')),
          onOpenPrivacy: () => unawaited(context.push('/about/privacy')),
          onOpenErrorLog: () => unawaited(context.push('/about/error-log')),
          onCheckUpdate: (_) async {
            final res = await ref.read(httpClientProvider).send(
              const NetworkRequest(
                url:
                    'https://api.github.com/repos/lateautumn2/legado-Re/releases/latest',
                headers: <String, String>{
                  'Accept': 'application/vnd.github+json',
                  'User-Agent': 'Reading-Re',
                },
                timeout: Duration(seconds: 12),
              ),
            );
            if (!res.isSuccessful) {
              throw StateError('检查更新失败 (HTTP ${res.statusCode})');
            }
            final decoded = jsonDecode(res.body);
            if (decoded is! Map) {
              throw const FormatException('版本信息格式无效');
            }
            return AppReleaseInfo.fromGitHubJson(
              decoded.map((k, v) => MapEntry(k.toString(), v)),
            );
          },
          onOpenReleasePage: (url) => unawaited(() async {
            final launched = await ref.read(externalUrlLauncherProvider)(url);
            if (!launched) {
              await ref.read(webViewBridgeProvider).openInteractiveBrowser(
                url: url,
                title: '版本更新',
                showVerifyAction: false,
              );
            }
          }()),
        ),
        routes: [
          _appRoute(
            path: 'agreement',
            builder: (context, state) => const UserAgreementScreen(),
          ),
          _appRoute(
            path: 'privacy',
            builder: (context, state) => const PrivacyStatementScreen(),
          ),
          _appRoute(
            path: 'error-log',
            builder: (context, state) => const ErrorLogScreen(),
          ),
        ],
      ),
      GoRoute(
        path: '/reader/:bookId',
        pageBuilder: (context, state) {
          final bookId = state.pathParameters['bookId'] ?? '';
          final target = state.extra;
          final args = target is ReaderRouteArgs ? target : null;
          final origin =
              args?.origin ?? (target is ShelfCoverOrigin ? target : null);
          final reader = _ReaderRoute(
            bookId: bookId,
            bookmark: args?.bookmark ?? (target is Bookmark ? target : null),
            highlight: args?.highlight ??
                (target is ReadingHighlight ? target : null),
            transientBook: args?.transientBook,
            transientChapters: args?.transientChapters ?? const <BookChapter>[],
          );
          final settings = ref.read(appSettingsProvider);
          if (!settings.libraryReading.openAnimation ||
              AppMotion.reduced(context)) {
            return NoTransitionPage<void>(key: state.pageKey, child: reader);
          }
          for (final book in ref.read(booksProvider)) {
            if (book.id == bookId) {
              return BookReaderPage(
                key: state.pageKey,
                name: state.name ?? state.path,
                restorationId: state.pageKey.value,
                book: book,
                origin: origin,
                child: reader,
              );
            }
          }
          return _materialPage(state, reader);
        },
      ),
      GoRoute(
        path: '/audio/:bookId',
        pageBuilder: (context, state) {
          final bookId = state.pathParameters['bookId'] ?? '';
          final args =
              state.extra is ReaderRouteArgs ? state.extra! as ReaderRouteArgs : null;
          return readingPage(
            state,
            _AudioRoute(
              bookId: bookId,
              transientBook: args?.transientBook,
              transientChapters:
                  args?.transientChapters ?? const <BookChapter>[],
            ),
          );
        },
      ),
      GoRoute(
        path: '/manga/:bookId',
        pageBuilder: (context, state) {
          final bookId = state.pathParameters['bookId'] ?? '';
          final args =
              state.extra is ReaderRouteArgs ? state.extra! as ReaderRouteArgs : null;
          return readingPage(
            state,
            _MangaRoute(
              bookId: bookId,
              transientBook: args?.transientBook,
              transientChapters:
                  args?.transientChapters ?? const <BookChapter>[],
            ),
          );
        },
      ),
      GoRoute(
        path: '/video/:bookId',
        pageBuilder: (context, state) {
          final bookId = state.pathParameters['bookId'] ?? '';
          final args =
              state.extra is ReaderRouteArgs ? state.extra! as ReaderRouteArgs : null;
          return readingPage(
            state,
            _VideoRoute(
              bookId: bookId,
              transientBook: args?.transientBook,
              transientChapters:
                  args?.transientChapters ?? const <BookChapter>[],
            ),
          );
        },
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});

void _openBookReaderRoute(
  BuildContext context,
  Book book, [
  ShelfCoverOrigin? origin,
  List<BookChapter>? transientChapters,
]) {
  final Object? extra = transientChapters != null
      ? ReaderRouteArgs(
          origin: origin,
          transientBook: book,
          transientChapters: transientChapters,
        )
      : origin;
  AppLogStore.instance.event('打开书籍《${book.title}》');
  final Future<Object?> routeFuture = switch (book.mediaType) {
    BookMediaType.text ||
    BookMediaType.epub => context.push('/reader/${book.id}', extra: extra),
    BookMediaType.audio => context.push('/audio/${book.id}', extra: extra),
    BookMediaType.manga => context.push('/manga/${book.id}', extra: extra),
    BookMediaType.video => context.push('/video/${book.id}', extra: extra),
  };
  unawaited(
    routeFuture.whenComplete(
      () => AppLogStore.instance.event('关闭书籍《${book.title}》'),
    ),
  );
}

class _AdaptiveNavHost extends ConsumerStatefulWidget {
  const _AdaptiveNavHost({required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  ConsumerState<_AdaptiveNavHost> createState() => _AdaptiveNavHostState();
}

class _AdaptiveNavHostState extends ConsumerState<_AdaptiveNavHost> {
  @override
  void initState() {
    super.initState();
    if (!ref.read(initialSettingsProvider).libraryReading.resumeOnLaunch) {
      return;
    }

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || !_isOnBookshelf()) return;
      await ref
          .read(startupWebDavSyncProvider.future)
          .timeout(const Duration(seconds: 4), onTimeout: () {});
      if (!mounted || !_isOnBookshelf()) return;
      final reading = ref.read(appSettingsProvider).libraryReading;
      if (!reading.resumeOnLaunch) return;
      Book? latest;
      for (final book in ref.read(booksProvider)) {
        if (reading.showsBook(book.mediaType) &&
            book.lastReadAtEpochMs > (latest?.lastReadAtEpochMs ?? 0)) {
          latest = book;
        }
      }
      if (latest != null) _openBookReaderRoute(context, latest);
    });
  }

  bool _isOnBookshelf() =>
      GoRouter.of(context).routeInformationProvider.value.uri.path ==
      '/bookshelf';

  @override
  Widget build(BuildContext context) {
    final navigationShell = widget.navigationShell;
    final aiAssistantEnabled = ref.watch(
      appSettingsProvider.select((s) => s.aiAssistantEnabled),
    );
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
        if (aiAssistantEnabled) {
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
        tooltip: '应用风格',
        onPressed: () => unawaited(context.push('/settings/theme')),
        icon: Icon(
          Icons.palette_outlined,
          size: 19,
          color: tokens.inkSecondary,
        ),
      ),
      body: navigationShell,
    );
  }
}

final Provider<void> _onlineAutoUpdateProvider = Provider<void>((ref) {
  final enabled = ref.watch(appSettingsProvider.select(
    (settings) => settings.sourceSettings.autoUpdate,
  ));
  if (!enabled) return;

  var running = false;
  var disposed = false;
  final router = ref.read(goRouterProvider);
  bool canUpdate() {
    final state = WidgetsBinding.instance.lifecycleState;
    final path = router.routeInformationProvider.value.uri.path;
    const readingPaths = ['/reader/', '/manga/', '/audio/', '/video/'];
    return (state == null || state == AppLifecycleState.resumed) &&
        !readingPaths.any(path.startsWith);
  }

  Future<void> check() async {
    if (running || disposed || !canUpdate()) return;
    final settings = ref.read(appSettingsProvider);
    final schedule = settings.sourceSettings;
    final now = DateTime.now().millisecondsSinceEpoch;
    final elapsed = now - schedule.lastAutoUpdateAtEpochMs;
    if (elapsed >= 0 &&
        elapsed < Duration(minutes: schedule.updateIntervalMinutes).inMilliseconds) {
      return;
    }
    final books = ref.read(booksProvider);
    if (!books.any((book) => !book.isLocal)) return;
    running = true;
    try {
      final service = ref.read(onlineBookServiceProvider);
      if (service.isManualTocRefreshActive) return;
      // Record the attempt before network I/O. A crash or force-stop mid-run
      // must not replay the same automatic batch on the next app launch.
      final latest = ref.read(appSettingsProvider);
      ref.read(appSettingsProvider.notifier).updateSettings(latest.copyWith(
        sourceSettings: latest.sourceSettings.copyWith(
          lastAutoUpdateAtEpochMs: now,
        ),
      ));
      await service.refreshAllOnlineBooksToc(
        books,
        automatic: true,
        keepRunning: () => !disposed && canUpdate(),
      );
      if (!disposed) await ref.read(booksProvider.notifier).refresh();
    } catch (_) {
      // Do not block app startup or reading for a failed background update.
    } finally {
      running = false;
    }
  }

  final listener = AppLifecycleListener(onResume: () => unawaited(check()));
  final timer = Timer.periodic(const Duration(minutes: 1), (_) {
    unawaited(check());
  });
  void routeChanged() {
    // Navigation notifications can happen during the router's build.
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(check()));
  }
  router.routerDelegate.addListener(routeChanged);
  routeChanged();
  ref.onDispose(() {
    disposed = true;
    router.routerDelegate.removeListener(routeChanged);
    listener.dispose();
    timer.cancel();
  });
});

class _BookshelfTab extends ConsumerStatefulWidget {
  const _BookshelfTab();

  @override
  ConsumerState<_BookshelfTab> createState() => _BookshelfTabState();
}

class _BookshelfTabState extends ConsumerState<_BookshelfTab> {
  bool _importing = false;
  bool _showImportLoading = false;
  bool _wholeDownloadActive = false;

  Future<void> _handleWholeBookDownload(BuildContext context, Book book) async {
    if (_wholeDownloadActive) return;
    _wholeDownloadActive = true;
    try {
      if (!await confirmBookDownloadDirectory(context, ref) ||
          !context.mounted) {
        return;
      }
      AppLogStore.instance.event('开始整本下载《${book.title}》');
      final online = ref.read(onlineBookServiceProvider);
      final service = ref.read(bookDownloadServiceProvider);
      final storage = ref.read(bookFileStorageProvider);
      final coordinator = ref.read(bookDirectoryMigrationProvider);
      await showWholeBookDownload(
        context,
        download: (onProgress, isCancelled) => coordinator.withFiles(
          () => service.download(
            book: book,
            storage: storage,
            loadChapters: () => online.loadCatalogForDownload(
              book, isCancelled: isCancelled,
            ),
            loadContent: (chapter) => online.loadChapterForDownload(
              book, chapter, isCancelled: isCancelled,
            ),
            onProgress: onProgress,
            isCancelled: isCancelled,
          ),
        ),
      );
    } finally {
      _wholeDownloadActive = false;
    }
  }

  Future<void> _handleImport(BuildContext context) async {
    if (_importing) return;
    _importing = true;
    try {
      final result = await ref.read(bookDirectoryMigrationProvider).withFiles(
        () => ref.read(localBookImporterProvider).pickAndImportMultiple(
          onSelected: (_) async {
            if (!context.mounted) return;
            setState(() => _showImportLoading = true);
            // Paint the feedback before a large book starts decoding.
            await WidgetsBinding.instance.endOfFrame;
          },
        ),
      );
      if ((result.imported.isEmpty && result.errors.isEmpty) ||
          !context.mounted) {
        return;
      }
      for (final book in result.imported) {
        ref.read(booksProvider.notifier).addImportedBook(book);
        AppLogStore.instance.event('导入本地书籍《${book.title}》');
      }
      final message = result.imported.length == 1 && result.errors.isEmpty
          ? '已导入《${result.imported.first.title}》 (${result.imported.first.totalChapters} 章)'
          : result.errors.isEmpty
              ? '已批量导入 ${result.imported.length} 本书籍'
              : '已导入 ${result.imported.length} 本，失败 ${result.errors.length} 本';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(message),
        ),
      );
      if (result.imported.length == 1 &&
          result.errors.isEmpty &&
          ref.read(goRouterProvider).routeInformationProvider.value.uri.path ==
              '/bookshelf') {
        unawaited(context.push('/reader/${result.imported.first.id}'));
      }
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
    } finally {
      _importing = false;
      if (mounted && _showImportLoading) {
        setState(() => _showImportLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final books = ref.watch(booksProvider);
    final groups = ref.watch(bookGroupsProvider);
    final settings = ref.watch(appSettingsProvider);
    final onlineService = ref.read(onlineBookServiceProvider);
    final uploadedCovers = ref
        .watch(customCoversProvider)
        .asData
        ?.value
        .map(
          (entry) => BookCoverAsset(
            path: entry.path,
            fileName: entry.fileName,
            sizeBytes: entry.sizeBytes,
          ),
        )
        .toList(growable: false) ??
        const <BookCoverAsset>[];

    ref.watch(_onlineAutoUpdateProvider);
    final shelf = BookshelfScreen(
      books: books,
      userGroups: groups,
      layout: settings.bookshelfLayout,
      sort: settings.bookshelfSort,
      gridColumns: settings.bookshelfGridColumns,
      libraryReading: settings.libraryReading,
      recentRecords: settings.libraryReading.showContinueReading
          ? ref.watch(readRecordsProvider.select((value) => value.bookRecords))
          : const [],
      onOpenBook: (book) => _openBookReaderRoute(context, book),
      onOpenFromCover: (book, origin) => _openBookReaderRoute(context, book, origin),
      onOpenBookInfo: (book) => unawaited(
        context.push(
          '/book-info',
          extra: BookInfoRouteArgs(initialBook: book),
        ),
      ),
      onOpenLogs: () => unawaited(showAppRuntimeLogSheet(context)),
      onToggleLayout: () =>
          ref.read(appSettingsProvider.notifier).toggleBookshelfLayout(),
      onSelectLayout: (layout) =>
          ref.read(appSettingsProvider.notifier).setBookshelfLayout(layout),
      onChangeSort: (sort) => ref
          .read(appSettingsProvider.notifier)
          .updateSettings(
            ref.read(appSettingsProvider).copyWith(bookshelfSort: sort),
          ),
      onChangeGridColumns: (cols) => ref
          .read(appSettingsProvider.notifier)
          .updateSettings(
            ref.read(appSettingsProvider).copyWith(bookshelfGridColumns: cols),
          ),
      onImportLocalBook: () => unawaited(_handleImport(context)),
      onRefreshAllToc: (orderedBooks, onActiveBook) async {
        AppLogStore.instance.event('开始批量刷新目录（${orderedBooks.length} 本）');
        final updated = await onlineService.refreshAllOnlineBooksToc(
          orderedBooks,
          onActiveBook: onActiveBook,
        );
        if (context.mounted) {
          await ref.read(booksProvider.notifier).refresh();
        }
        AppLogStore.instance.event('批量刷新目录完成（成功 ${updated.succeeded} 本）');
        return updated;
      },
      onRefreshBookCover: (book) =>
          ref.read(bookCoverCacheProvider).refresh(book.coverUrl ?? ''),
      uploadedCovers: uploadedCovers,
      onUploadCover: () async {
        final added =
            await ref.read(customCoversProvider.notifier).uploadFromPicker();
        if (added == null) return null;
        AppLogStore.instance.event('上传自定义封面：${added.fileName}');
        return BookCoverAsset(
          path: added.path,
          fileName: added.fileName,
          sizeBytes: added.sizeBytes,
        );
      },
      onSetBookCustomCover: (book, customCoverPath) async {
        final latest = _findBook(ref.read(booksProvider), book.id) ?? book;
        final updated = customCoverPath == null
            ? latest.copyWith(clearCustomCover: true)
            : latest.copyWith(customCoverUrl: customCoverPath);
        if (context.mounted) {
          await ref.read(booksProvider.notifier).updateBook(updated);
        }
        AppLogStore.instance.event(
          customCoverPath == null
              ? '清除自定义封面《${latest.title}》'
              : '设置自定义封面《${latest.title}》',
        );
      },
      onRefreshBookToc: (book) async {
        final updated = await onlineService.refreshAllOnlineBooksToc([book]);
        if (updated.succeeded > 0 && context.mounted) {
          await ref.read(booksProvider.notifier).refresh();
        }
        AppLogStore.instance.event(
          '刷新目录《${book.title}》（${updated.succeeded > 0 ? '成功' : '未更新'}）',
        );
        return updated;
      },
      onCreateGroup: (name) async {
        final created =
            await ref.read(bookGroupsProvider.notifier).createGroup(name);
        AppLogStore.instance.event('新建分组「$name」');
        return created;
      },
      onDeleteGroup: (id) async {
        await ref.read(bookGroupsProvider.notifier).removeGroup(id);
        AppLogStore.instance.event('删除分组');
      },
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
      onLoginBookSource: (book) {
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
        unawaited(_openSourceLogin(context, ref, matched));
      },
      onDownloadWholeBook: (book) =>
          unawaited(_handleWholeBookDownload(context, book)),
      onClearBookCache: (book) async {
        final count = await ref
            .read(chapterRepositoryProvider)
            .clearCachedChaptersForBook(book.id);
        AppLogStore.instance.event('清除书籍缓存《${book.title}》（$count 章）');
        return count;
      },
      onDeleteBook: (book) {
        unawaited(
          ref.read(booksProvider.notifier).removeBook(book.id).then((_) {
            AppLogStore.instance.event('移出书架《${book.title}》');
          }),
        );
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text('已移除《${book.title}》'),
          ),
        );
      },
      onOpenSources: () => unawaited(context.push('/sources')),
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        shelf,
        if (_showImportLoading)
          Positioned.fill(
            child: Stack(
              fit: StackFit.expand,
              children: [
                ModalBarrier(
                  color: Theme.of(context).colorScheme.scrim.withValues(
                    alpha: .28,
                  ),
                  dismissible: false,
                ),
                Center(
                  child: Semantics(
                    liveRegion: true,
                    child: FloatingCard(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 22,
                        vertical: 17,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const SizedBox.square(
                            dimension: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                          const SizedBox(width: 12),
                          Flexible(
                            child: Text(
                              '正在导入书籍…',
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

final _discoverKindsCacheProvider = Provider<DiscoverKindsCache>(
  (ref) => DiscoverKindsCache(ref.watch(databaseProvider)),
);

String _fallbackOnlineBookId(String sourceUrl, String bookUrl) {
  final input = '$sourceUrl|$bookUrl';
  var hash = 0x811C9DC5;
  for (final unit in input.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x01000193) & 0x7FFFFFFF;
  }
  return 'net-${hash.toRadixString(16)}';
}

Book _buildFallbackBookFromItem(DiscoverSearchBook item) => Book(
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

class _DiscoverTab extends ConsumerWidget {
  const _DiscoverTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sources = ref.watch(sourcesProvider);
    final service = ref.read(onlineBookServiceProvider);

    final kindsCache = ref.watch(_discoverKindsCacheProvider);
    final selectedSourceUrl = ref.watch(discoverSelectedSourceUrlProvider);
    final isGridView = ref.watch(discoverGridViewProvider);
    final recentSourceUrls = ref.watch(discoverRecentSourcesProvider);
    return DiscoverScreen(
      sources: sources,
      initialSelectedSourceUrl: selectedSourceUrl,
      initialGridView: isGridView,
      recentSourceUrls: recentSourceUrls,
      onGridViewChanged: (isGrid) =>
          ref.read(discoverGridViewProvider.notifier).setGridView(isGrid),
      onSelectedSourceChanged: (url) {
        ref.read(discoverSelectedSourceUrlProvider.notifier).select(url);
        ref.read(discoverRecentSourcesProvider.notifier).record(url);
      },
      onAddToBookshelf: (item) => unawaited(() async {
        final existing = ref.read(booksProvider).where(
          (b) =>
              !b.isLocal &&
              b.sourceUrl == item.sourceUrl &&
              b.bookUrl == item.bookUrl,
        );
        if (existing.isNotEmpty) {
          if (context.mounted) {
            ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(
                SnackBar(
                  behavior: SnackBarBehavior.floating,
                  content: Text('《${item.title}》已在书架中'),
                ),
              );
          }
          return;
        }
        final fallback = _buildFallbackBookFromItem(item);
        try {
          await service.addOrUpdateBookOnShelf(fallback, const <BookChapter>[]);
          ref.read(booksProvider.notifier).addImportedBook(fallback);
          AppLogStore.instance.event('加入书架《${fallback.title}》');
          if (context.mounted) {
            ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(
                SnackBar(
                  behavior: SnackBarBehavior.floating,
                  content: Text('已加入书架《${item.title}》'),
                ),
              );
          }
        } catch (error) {
          if (context.mounted) {
            ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(
                SnackBar(
                  behavior: SnackBarBehavior.floating,
                  content: Text('加入书架失败: $error'),
                ),
              );
          }
        }
      }()),
      onSearchSameTitle: (item) => unawaited(
        context.push(
          '/search',
          extra: SearchRouteArgs(initialQuery: item.title),
        ),
      ),
      onOpenSources: () => unawaited(context.push('/sources')),
      onOpenSearch: () => unawaited(context.push('/search')),
      onResolveExploreKinds: (source) =>
          kindsCache.get(source, () => service.resolveExploreKinds(source)),
      onRefreshExploreKinds: (source) => kindsCache.get(
        source,
        () => service.resolveExploreKinds(source),
        refresh: true,
      ),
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
          message: _formatActionFeedbackMessage(res.value),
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
          message: _formatActionFeedbackMessage(res.value),
        );
      },
      onSaveSourceVariable: (source, newVar) =>
          ref.read(sourcesProvider.notifier).saveSourceVariable(source, newVar),
      onExploreGuarded: (source, url, page, isCurrent) =>
          service.exploreSource(source, url, page: page, keepRunning: isCurrent),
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
      chapterTitles: {
        for (final book in books) book.id: book.currentChapterTitle,
      },
      heatmapFirst: settings.libraryReading.heatmapFirst,
      onHeatmapFirstChanged: (first) => ref
          .read(appSettingsProvider.notifier)
          .updateSettings(
            settings.copyWith(
              libraryReading: settings.libraryReading.copyWith(
                heatmapFirst: first,
              ),
            ),
          ),
      localBookIds: {for (final book in books) if (book.isLocal) book.id},
      dailyRecords: records.dailyRecords,
      dailyGoalMinutes: settings.dailyReadGoalMinutes,
      onChangeDailyGoal: (mins) => ref
          .read(appSettingsProvider.notifier)
          .updateSettings(settings.copyWith(dailyReadGoalMinutes: mins)),
      onClearRecords: () => ref.read(readRecordsProvider.notifier).clearAll(),
      onLoadBookSessions: (bookId) =>
          ref.read(readRecordRepositoryProvider).listBookSessions(bookId),
      onDeleteBookRecord: (bookId) =>
          ref.read(readRecordsProvider.notifier).deleteBookRecord(bookId),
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
    return MyScreen(
      onOpenSources: () => unawaited(context.push('/sources')),
      onOpenTxtTocRules: () => unawaited(context.push('/txt-toc-rules')),
      onOpenReplaceRules: () => unawaited(context.push('/replace-rules')),
      onOpenDictRules: () => unawaited(context.push('/dict-rules')),
      onOpenThemeSettings: () => unawaited(context.push('/settings/theme')),
      onOpenReadingSettings: () => unawaited(context.push('/settings/reading')),
      onOpenSourceSettings: () => unawaited(context.push('/settings/sources')),
      onOpenAiSettings: () => unawaited(context.push('/settings/ai')),
      onOpenTtsSettings: () => unawaited(context.push('/settings/tts')),
      onOpenBackupRestore: () => unawaited(context.push('/settings/backup')),
      onOpenCacheManage: () => unawaited(context.push('/cache-manage')),
      onOpenBookmarks: () => unawaited(context.push('/bookmarks')),
      onOpenAbout: () => unawaited(context.push('/about')),
    );
  }
}

class _SearchRoute extends ConsumerWidget {
  const _SearchRoute({this.args});

  final SearchRouteArgs? args;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shelfBooks = ref.watch(booksProvider);
    final keywords = ref.watch(searchKeywordsProvider);
    final sources = ref.watch(sourcesProvider);
    final onlineService = ref.read(onlineBookServiceProvider);

    return SearchScreen(
      bookshelfBooks: shelfBooks,
      historyKeywords: keywords,
      availableSources: sources,
      initialSelectedSources: args?.initialSelectedSources,
      initialQuery: args?.initialQuery,
      onSearchWithGuard: (keyword, {sourceUrls, required keepRunning}) =>
          onlineService.searchBookResults(
        keyword,
        sourceUrls: sourceUrls,
        keepRunning: keepRunning,
      ),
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
      onOpenResult: (item) => unawaited(
        context.push('/book-info', extra: BookInfoRouteArgs(searchItem: item)),
      ),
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

  Book _fallbackBookFromItem(DiscoverSearchBook item) =>
      _buildFallbackBookFromItem(item);

  Future<void> _prepare() async {
    final shelfBooks = ref.read(booksProvider);
    final onlineService = ref.read(onlineBookServiceProvider);
    final chapterRepo = ref.read(chapterRepositoryProvider);

    var book = widget.args.initialBook;
    if (book != null) {
      AppLogStore.instance.event('查看书籍《${book.title}》');
    } else if (widget.args.searchItem != null) {
      AppLogStore.instance.event('查看书籍《${widget.args.searchItem!.title}》');
    }
    if (book == null && widget.args.searchItem != null) {
      final item = widget.args.searchItem!;
      for (final existing in shelfBooks) {
        if (!existing.isLocal &&
            existing.sourceUrl == item.sourceUrl &&
            existing.bookUrl == item.bookUrl) {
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

    final repoChapters = await chapterRepo.listChapters(book.id);
    final chapters = repoChapters.isNotEmpty
        ? repoChapters
        : widget.args.initialChapters;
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
        body: const CenteredLoading(),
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

    final savedBook = ref.watch(
      booksProvider.select((books) => _findBook(books, book.id)),
    );
    final userGroups = ref.watch(bookGroupsProvider);
    final onlineService = ref.read(onlineBookServiceProvider);

    return BookInfoScreen(
      initialBook: book,
      initialChapters: _initialChapters,
      isInBookshelf: savedBook != null,
      savedBook: savedBook,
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
        final wasOnShelf =
            ref.read(booksProvider).any((b) => b.id == current.id);
        final refreshed = await onlineService.refreshBookDetailAndToc(
          current,
          requireExistingBook: wasOnShelf,
        );
        if (context.mounted &&
            ref.read(booksProvider).any((b) => b.id == refreshed.book.id)) {
          ref.read(booksProvider.notifier).addImportedBook(refreshed.book);
        }
        return refreshed;
      },
      onLoadCandidates: onlineService.findChangeSourceCandidates,
      onSwitchSource: (currentBook, candidate) async {
        final saveOnShelf =
            ref.read(booksProvider).any((b) => b.id == currentBook.id);
        final switched = await onlineService.changeBookSource(
          currentBook,
          candidate,
          saveOnShelf: saveOnShelf,
        );
        AppLogStore.instance.event(
          '换源《${currentBook.title}》 -> ${candidate.sourceName}',
        );
        if (context.mounted && saveOnShelf) {
          ref.read(booksProvider.notifier).addImportedBook(switched.book);
        }
        return switched;
      },
      onLoadAnnotations: (targetBook) async {
        final id = targetBook.id;
        await Future.wait([
          ref.read(bookmarksMapProvider.notifier).loadForBook(id),
          ref.read(highlightsMapProvider.notifier).loadForBook(id),
        ]);
        if (!context.mounted) {
          return (bookmarks: const <Bookmark>[], highlights: const <ReadingHighlight>[]);
        }
        return (
          bookmarks: ref.read(bookmarksMapProvider)[id] ?? const <Bookmark>[],
          highlights: ref.read(highlightsMapProvider)[id] ?? const <ReadingHighlight>[],
        );
      },
      onSelectBookmark: (bookmark) {
        unawaited(context.push('/reader/${bookmark.bookId}', extra: bookmark));
      },
      onDeleteBookmark: (book, id) =>
          ref.read(bookmarksMapProvider.notifier).removeBookmark(book.id, id),
      onSelectHighlight: (highlight) {
        unawaited(context.push('/reader/${highlight.bookId}', extra: highlight));
      },
      onEditHighlight: (highlight) => showReaderHighlightEditorSheet(
        context: context,
        selectedText: highlight.selectedText,
        initialNote: highlight.note,
        initialColorIndex: highlight.colorIndex,
        onSave: (colorIndex, note) async {
          await ref.read(highlightsMapProvider.notifier).upsertHighlight(
            highlight.copyWith(
              colorIndex: colorIndex,
              note: note,
              updatedAtEpochMs: DateTime.now().millisecondsSinceEpoch,
            ),
          );
        },
      ),
      onDeleteHighlight: (book, id) =>
          unawaited(ref.read(highlightsMapProvider.notifier).removeHighlight(book.id, id)),
      onAddToBookshelf: (targetBook, chapters) async {
        await onlineService.addOrUpdateBookOnShelf(targetBook, chapters);
        ref.read(booksProvider.notifier).addImportedBook(targetBook);
        AppLogStore.instance.event('加入书架《${targetBook.title}》');
      },
      onRemoveFromBookshelf: (targetBook) async {
        await ref.read(booksProvider.notifier).removeBook(targetBook.id);
        AppLogStore.instance.event('移出书架《${targetBook.title}》');
      },
      onUpdateBook: (updated) async {
        final isOnShelf = ref.read(booksProvider).any((b) => b.id == updated.id);
        if (!isOnShelf) {
          return;
        }
        await ref.read(booksProvider.notifier).updateBook(updated);
      },
      onLoadBookReadRecords: (targetBook) async {
        final repo = ref.read(readRecordRepositoryProvider);
        final records = await repo.listBookRecords();
        ReadRecord? matched;
        for (final r in records) {
          if (r.bookId == targetBook.id) {
            matched = r;
            break;
          }
        }
        final sessions = await repo.listBookSessions(targetBook.id);
        return (record: matched, sessions: sessions);
      },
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
        final isOnShelf = ref.read(booksProvider).any((b) => b.id == toOpen.id);
        if (isOnShelf) {
          await onlineService.addOrUpdateBookOnShelf(toOpen, chapters);
          ref.read(booksProvider.notifier).addImportedBook(toOpen);
        }
        if (!context.mounted) {
          return;
        }
        if (widget.args.openedFromReader) {
          context.pop(
            BookInfoPopResult(
              book: toOpen,
              chapters: chapters,
              chapterIndex: chapterIndex,
            ),
          );
          return;
        }
        if (isOnShelf) {
          _openBookReaderRoute(context, toOpen);
        } else {
          _openBookReaderRoute(context, toOpen, null, chapters);
        }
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

class _TxtTocRulesRoute extends ConsumerWidget {
  const _TxtTocRulesRoute();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return TxtTocRulesScreen(
      rules: ref.watch(appSettingsProvider.select((s) => s.effectiveTxtTocRules)),
      onChanged: (rules) {
        final notifier = ref.read(appSettingsProvider.notifier);
        notifier.updateSettings(
          ref.read(appSettingsProvider).copyWith(txtTocRules: rules),
        );
      },
      onPickImportFile: () async {
        final picked = await FilePicker.platform.pickFiles(
          type: FileType.custom,
          allowedExtensions: const ['json'],
        );
        if (picked == null || picked.files.isEmpty) return null;
        final file = picked.files.single;
        if (file.size > 1024 * 1024) {
          throw const FormatException('目录规则 JSON 超过 1 MiB');
        }
        final path = file.path;
        if (path != null) return File(path).readAsString();
        final bytes = file.bytes;
        if (bytes != null) return utf8.decode(bytes);
        throw const FormatException('无法读取选中的 JSON 文件');
      },
    );
  }
}

class _DictRulesRoute extends ConsumerWidget {
  const _DictRulesRoute();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DictRulesScreen(
      rules: ref.watch(appSettingsProvider.select((s) => s.effectiveDictionaryRules)),
      onChanged: (rules) {
        ref.read(appSettingsProvider.notifier).updateSettings(
          ref.read(appSettingsProvider).copyWith(dictionaryRules: rules),
        );
      },
      onPickImportFile: () async {
        final picked = await FilePicker.platform.pickFiles(
          type: FileType.custom,
          allowedExtensions: const ['json'],
        );
        if (picked == null || picked.files.isEmpty) return null;
        final file = picked.files.single;
        if (file.size > DictionaryRule.maxJsonBytes) {
          throw const FormatException('字典规则 JSON 超过 1 MiB');
        }
        final path = file.path;
        if (path != null) {
          final input = File(path);
          if (await input.length() > DictionaryRule.maxJsonBytes) {
            throw const FormatException('字典规则 JSON 超过 1 MiB');
          }
          return input.readAsString();
        }
        final bytes = file.bytes;
        if (bytes != null) return utf8.decode(bytes);
        throw const FormatException('无法读取选中的 JSON 文件');
      },
    );
  }
}

void _selectAiModel(WidgetRef ref, String nextModel) {
  final current = ref.read(appSettingsProvider);
  if (current.aiModel == nextModel) {
    return;
  }
  ref
      .read(appSettingsProvider.notifier)
      .updateSettings(current.copyWith(aiModel: nextModel));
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
      resolveTools: () =>
          _resolveAppAiTools(ref, ref.read(appSettingsProvider)),
      history: ref.watch(aiConversationHistoryProvider),
      onSelectModel: (nextModel) => _selectAiModel(ref, nextModel),
      onOpenAgentManage: () => context.push('/settings/ai/agents'),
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
          if (book.mediaType == BookMediaType.text ||
              book.mediaType == BookMediaType.epub) {
            unawaited(
              context.push(
                '/reader/${Uri.encodeComponent(bm.bookId)}',
                extra: bm,
              ),
            );
          } else {
            _openBookReaderRoute(context, book);
          }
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
    final cache = AppCacheManagement(
      bookCovers: ref.read(bookCoverCacheProvider),
      chapters: ref.read(chapterRepositoryProvider),
      discoverKinds: ref.read(_discoverKindsCacheProvider),
    );
    return CacheManageScreen(
      categories: cache.categories,
      protectedHints: AppCacheManagement.protectedHints,
    );
  }
}

class _SourceSettingsRoute extends ConsumerWidget {
  const _SourceSettingsRoute();

  @override
  Widget build(BuildContext context, WidgetRef ref) => SourceSettingsScreen(
    settings: ref.watch(appSettingsProvider),
    onUpdateSettings: (next) {
      final current = ref.read(appSettingsProvider);
      ref.read(appSettingsProvider.notifier).updateSettings(current.copyWith(
        preloadChapterCount: next.preloadChapterCount,
        remoteParserEndpoint: next.remoteParserEndpoint,
        sourceSettings: next.sourceSettings.copyWith(
          lastAutoUpdateAtEpochMs: current.sourceSettings.lastAutoUpdateAtEpochMs,
        ),
      ));
    },
  );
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
      onOpenAgentManage: () => context.push('/settings/ai/agents'),
      onOpenMcpManage: () => context.push('/settings/ai/mcp'),
    );
  }
}

class _McpManageRoute extends ConsumerWidget {
  const _McpManageRoute();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    return McpServersScreen(
      settings: settings,
      onUpdateSettings: (next) =>
          ref.read(appSettingsProvider.notifier).updateSettings(next),
      onTestMcpServer: (server) async {
        final tools = await ref.read(aiMcpClientProvider).listTools(server);
        return tools.length;
      },
    );
  }
}

class _AgentManageRoute extends ConsumerWidget {
  const _AgentManageRoute();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    return AgentManageScreen(
      settings: settings,
      onUpdateSettings: (next) =>
          ref.read(appSettingsProvider.notifier).updateSettings(next),
      onImportRemoteAgentMd: (url) async {
        final response = await ref
            .read(httpClientProvider)
            .send(NetworkRequest(url: url, timeout: const Duration(seconds: 20)));
        if (!response.isSuccessful) {
          throw StateError('Agent.md 下载失败 (状态码 ${response.statusCode})');
        }
        return response.body;
      },
      onPickLocalAgentMd: () async {
        final result = await FilePicker.platform.pickFiles(
          type: FileType.custom,
          allowedExtensions: const <String>['md', 'markdown', 'txt'],
        );
        if (result == null || result.files.isEmpty) {
          return null;
        }
        final picked = result.files.first;
        String? content;
        if (picked.path != null && picked.path!.isNotEmpty) {
          content = await File(picked.path!).readAsString();
        } else if (picked.bytes != null) {
          content = utf8.decode(picked.bytes!, allowMalformed: true);
        }
        if (content == null) {
          return null;
        }
        return (name: picked.name, content: content);
      },
    );
  }
}

class _TtsManageRoute extends ConsumerStatefulWidget {
  const _TtsManageRoute();

  @override
  ConsumerState<_TtsManageRoute> createState() => _TtsManageRouteState();
}

class _TtsManageRouteState extends ConsumerState<_TtsManageRoute> {
  TtsEnginePort? _previewEngine;

  Future<void> _stopPreview() async {
    final prev = _previewEngine;
    _previewEngine = null;
    if (prev != null) {
      await prev.dispose();
    }
  }

  @override
  void dispose() {
    unawaited(_stopPreview());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(appSettingsProvider);
    return TtsManageScreen(
      settings: settings.tts,
      onUpdateTtsSettings: (nextTts) => ref
          .read(appSettingsProvider.notifier)
          .updateSettings(
            ref.read(appSettingsProvider).copyWith(tts: nextTts),
          ),
      onLoadSystemVoices: () async {
        final voices = await SystemTtsEngine.listSystemVoices();
        return voices
            .map((v) => (name: v.name, locale: v.locale))
            .toList(growable: false);
      },
      onTestSpeak: (preview, sampleText) async {
        await _stopPreview();
        final engine = createTtsEngine(
          preview,
          httpClient: ref.read(httpClientProvider),
        );
        _previewEngine = engine;
        String? capturedError;
        engine.setErrorHandler((msg) => capturedError = msg);
        await engine.speak(sampleText, rate: preview.speechRate);
        if (capturedError != null) {
          throw StateError(capturedError!);
        }
      },
      onStopTestSpeak: _stopPreview,
      onFetchOnlineTtsUrl: (url) async {
        final response = await ref
            .read(httpClientProvider)
            .send(NetworkRequest(url: url, timeout: const Duration(seconds: 20)));
        if (!response.isSuccessful) {
          throw StateError('规则下载失败 (状态码 ${response.statusCode})');
        }
        return response.body;
      },
      onPickOnlineTtsFile: () async {
        final result = await FilePicker.platform.pickFiles(
          type: FileType.custom,
          allowedExtensions: const <String>['json', 'txt'],
        );
        if (result == null || result.files.isEmpty) {
          return null;
        }
        final picked = result.files.first;
        if (picked.path != null && picked.path!.isNotEmpty) {
          return File(picked.path!).readAsString();
        }
        if (picked.bytes != null) {
          return utf8.decode(picked.bytes!, allowMalformed: true);
        }
        return null;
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
    AppLogStore.instance.event('导出本地备份 JSON');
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
    AppLogStore.instance.event(
      '导入本地备份（${summary.bookCount} 本书 / ${summary.sourceCount} 条书源）',
    );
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
      onTestWebDav: () async {
        final ok = await syncRepo.testConnection();
        AppLogStore.instance.event('WebDAV 测试连接（${ok ? '成功' : '失败'}）');
        return ok;
      },
      onPushWebDav: () async {
        final summary = await syncRepo.pushToRemote();
        if (summary == null) return '请先选择要同步的内容';
        AppLogStore.instance.event(
          'WebDAV 上传成功（${summary.bookCount} 本书 / ${summary.sourceCount} 条书源）',
        );
        return 'WebDAV 上传成功 (${summary.bookCount} 本书 / ${summary.sourceCount} 条书源)';
      },
      onPullWebDav: () async {
        final summary = await syncRepo.pullFromRemote();
        if (summary == null) {
          if (!ref.read(appSettingsProvider).webDavSync.hasSelectedContent) {
            return '请先勾选要恢复的同步内容';
          }
          return '该目录没有阅读 Re 的备份（legado_flutter_backup.json），请核对目录';
        }
        AppLogStore.instance.event(
          'WebDAV 恢复成功（${summary.bookCount} 本书 / ${summary.sourceCount} 条书源）',
        );
        return 'WebDAV 恢复成功 (${summary.bookCount} 本书 / ${summary.sourceCount} 条书源)';
      },
      onExportLocalJson: () => _exportLocalJson(ref),
      onImportLocalJson: () => _importLocalJson(ref),
    );
  }
}

enum _BookDirectoryAction { choose, open, copy }

class _LibraryReadingSettingsRoute extends ConsumerStatefulWidget {
  const _LibraryReadingSettingsRoute({required this.configureStorage});

  final bool configureStorage;

  @override
  ConsumerState<_LibraryReadingSettingsRoute> createState() =>
      _LibraryReadingSettingsRouteState();
}

class _LibraryReadingSettingsRouteState
    extends ConsumerState<_LibraryReadingSettingsRoute> {
  bool _working = false;
  bool _movingFiles = false;

  Future<void> _chooseBookStorage() async {
    final selected = await FilePicker.platform.getDirectoryPath(
      dialogTitle: '选择书籍存储目录',
    );
    if (!mounted || selected == null) return;
    setState(() => _movingFiles = true);
    try {
      final result = await ref.read(bookFileDirectoryProvider.notifier).moveTo(selected);
      if (!mounted) return;
      if (widget.configureStorage) {
        context.pop(true);
      } else {
        final detail = result.oldCopiesKept == 0
            ? ''
            : '，有 ${result.oldCopiesKept} 个旧副本未删除';
        _message('已更新书籍目录，迁移 ${result.moved} 个文件$detail。');
      }
    } finally {
      if (mounted) setState(() => _movingFiles = false);
    }
  }

  void _useDefaultDirectory() {
    if (_working || ref.read(bookFileStorageProvider).customPath != null) return;
    try {
      ref.read(bookFileDirectoryProvider.notifier).useDefaultDirectory();
      context.pop(true);
    } catch (_) {
      if (mounted) _message('无法保存书籍存储目录，请重试。');
    }
  }

  Future<void> _editBookStorage(GlobalKey anchor) async {
    if (_working) return;
    setState(() => _working = true);
    try {
      if (widget.configureStorage) {
        await _chooseBookStorage();
        return;
      }
      final storage = ref.read(bookFileStorageProvider);
      final path = ref.read(bookFileStoragePathProvider).asData?.value;
      final action = await showFloatingMenu<_BookDirectoryAction>(
        context: context,
        anchorKey: anchor,
        items: [
          const FloatingMenuItem(
            value: _BookDirectoryAction.choose,
            label: '选择存储目录',
          ),
          if (path != null && Platform.isWindows)
            const FloatingMenuItem(
              value: _BookDirectoryAction.open,
              label: '打开当前目录',
            ),
          if (path != null)
            const FloatingMenuItem(
              value: _BookDirectoryAction.copy,
              label: '复制当前路径',
            ),
        ],
      );
      if (!mounted || action == null) return;
      switch (action) {
        case _BookDirectoryAction.choose:
          await _chooseBookStorage();
        case _BookDirectoryAction.open:
          final dir = await storage.directory();
          if (storage.customPath == null) await dir.create(recursive: true);
          if (!await dir.exists()) {
            throw const FileSystemException('书籍目录不存在');
          }
          await Process.start('explorer.exe', [dir.path]);
        case _BookDirectoryAction.copy:
          await Clipboard.setData(ClipboardData(text: path!));
          if (mounted) _message('已复制当前路径');
      }
    } on BookDirectoryMigrationException catch (error) {
      if (mounted) _message(error.message);
    } catch (_) {
      if (mounted) _message('迁移未完成，原目录不变。请检查目录权限或可用空间。');
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  void _message(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_movingFiles,
      child: LibraryReadingSettingsScreen(
        settings: ref.watch(appSettingsProvider),
        onChanged: ref.read(appSettingsProvider.notifier).updateSettings,
        bookStoragePath: _movingFiles
            ? '正在迁移书籍，请稍候…'
            : ref.watch(bookFileStoragePathProvider).asData?.value,
        onBookStorageTap: _editBookStorage,
        configuringBookStorage: widget.configureStorage &&
            ref.watch(bookFileStorageProvider).customPath == null,
        onUseDefaultBookStorage: _working ? null : _useDefaultDirectory,
        uploadedCoverCount:
            ref.watch(customCoversProvider).asData?.value.length ?? 0,
        onOpenCoverManage: () => unawaited(context.push('/settings/covers')),
      ),
    );
  }
}

class _CoverManageRoute extends ConsumerWidget {
  const _CoverManageRoute();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    final covers = ref
        .watch(customCoversProvider)
        .asData
        ?.value
        .map(
          (entry) => BookCoverAsset(
            path: entry.path,
            fileName: entry.fileName,
            sizeBytes: entry.sizeBytes,
          ),
        )
        .toList(growable: false) ??
        const <BookCoverAsset>[];

    return CoverManageScreen(
      settings: settings,
      covers: covers,
      autoSelectFirstUploaded: false,
      onUpdateSettings: ref.read(appSettingsProvider.notifier).updateSettings,
      onUploadCover: () async {
        final added =
            await ref.read(customCoversProvider.notifier).uploadFromPicker();
        if (added == null) return null;
        AppLogStore.instance.event('上传自定义封面：${added.fileName}');
        final latest = ref.read(appSettingsProvider);
        if (latest.unifiedCoverPath == null ||
            latest.unifiedCoverPath!.trim().isEmpty) {
          ref
              .read(appSettingsProvider.notifier)
              .updateSettings(latest.copyWith(unifiedCoverPath: added.path));
        }
        return BookCoverAsset(
          path: added.path,
          fileName: added.fileName,
          sizeBytes: added.sizeBytes,
        );
      },
      onDeleteCover: (path) async {
        final deleted =
            await ref.read(customCoversProvider.notifier).delete(path);
        if (deleted) {
          AppLogStore.instance.event('删除自定义封面');
        }
        return deleted;
      },
    );
  }
}

class _ReaderRoute extends ConsumerStatefulWidget {
  const _ReaderRoute({
    required this.bookId,
    this.bookmark,
    this.highlight,
    this.transientBook,
    this.transientChapters = const <BookChapter>[],
  });

  final Bookmark? bookmark;
  final ReadingHighlight? highlight;
  final Book? transientBook;
  final List<BookChapter> transientChapters;

  final String bookId;

  @override
  ConsumerState<_ReaderRoute> createState() => _ReaderRouteState();
}

class _ReaderRouteState extends ConsumerState<_ReaderRoute> {
  List<BookChapter> _chapters = const <BookChapter>[];
  Book? _transientBook;
  bool _loadedChapters = false;
  bool _choosingSource = false;
  bool _verifyingChallenge = false;
  int _externalJumpToken = 0;
  ({int token, int chapterIndex})? _externalJump;
  String? _loadError;
  String? _challengeUrl;
  Map<String, String> _challengeHeaders = const <String, String>{};
  late final ReadRecordsNotifier _readRecordsNotifier;
  late final AppLifecycleListener _lifecycle;
  Book? _activeBook;
  int _sessionStartMs = 0;
  int _chapterLoadToken = 0;

  void _flushReadingSession() {
    final book = _activeBook;
    if (book != null && _sessionStartMs > 0) {
      final startedAt = _sessionStartMs;
      _sessionStartMs = 0;
      final endedAt = DateTime.now().millisecondsSinceEpoch;
      final delta = endedAt - startedAt;
      if (delta > 0) {
        unawaited(_readRecordsNotifier.recordDuration(
          book: book,
          deltaMs: delta,
          startedAtEpochMs: startedAt,
          endedAtEpochMs: endedAt,
        ));
      }
    }
  }

  @override
  void initState() {
    super.initState();
    _readRecordsNotifier = ref.read(readRecordsProvider.notifier);
    _transientBook = widget.transientBook;
    _chapters = widget.transientChapters;
    _sessionStartMs = DateTime.now().millisecondsSinceEpoch;
    _lifecycle = AppLifecycleListener(
      onPause: _flushReadingSession,
      onInactive: _flushReadingSession,
      onHide: _flushReadingSession,
      onResume: () {
        if (_sessionStartMs == 0) {
          _sessionStartMs = DateTime.now().millisecondsSinceEpoch;
        }
      },
    );
    unawaited(_loadMetadata());
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _flushReadingSession();
    super.dispose();
  }

  Future<void> _loadMetadata({bool allowAutoVerify = true}) async {
    final books = ref.read(booksProvider);
    final shelfBook = _findBook(books, widget.bookId);
    final book = shelfBook ?? _transientBook;
    if (book == null) {
      if (mounted) {
        setState(() => _loadedChapters = true);
      }
      return;
    }
    _activeBook = book;
    if (shelfBook == null && _chapters.isNotEmpty) {
      if (mounted) {
        setState(() {
          _loadError = null;
          _challengeUrl = null;
          _challengeHeaders = const <String, String>{};
          _loadedChapters = true;
        });
      }
      return;
    }
    if (mounted && (_loadedChapters || _loadError != null)) {
      setState(() {
        _loadedChapters = false;
        _loadError = null;
      });
    }
    final onlineService = ref.read(onlineBookServiceProvider);
    try {
      final chapters = shelfBook != null
          ? await onlineService.ensureChaptersLoaded(book)
          : await onlineService.loadCatalogForDownload(
              book,
              isCancelled: () => !mounted,
            );
      if (shelfBook != null) {
        await ref.read(bookmarksMapProvider.notifier).loadForBook(book.id);
        await ref.read(highlightsMapProvider.notifier).loadForBook(book.id);
      }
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

  Future<void> _openChangeSourceSheet(
    BuildContext context,
    Book currentBook,
  ) async {
    if (_choosingSource) return;
    _choosingSource = true;
    final service = ref.read(onlineBookServiceProvider);
    try {
      final candidate = await showChangeSourceSheet(
        context: context,
        book: currentBook,
        findCandidates: () => service.findChangeSourceCandidates(currentBook),
      );
      if (!mounted || candidate == null) return;
      final saveOnShelf = _findBook(ref.read(booksProvider), currentBook.id) != null;
      final switched = await service.changeBookSource(
        currentBook,
        candidate,
        saveOnShelf: saveOnShelf,
      );
      AppLogStore.instance.event(
        '换源《${currentBook.title}》 -> ${candidate.sourceName}',
      );
      if (!mounted) return;
      if (saveOnShelf) {
        ref.read(booksProvider.notifier).addImportedBook(switched.book);
      } else {
        _transientBook = switched.book;
      }
      setState(() => _chapters = switched.chapters);
    } catch (error) {
      if (!mounted || !context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('换源失败: $error'),
        ),
      );
    } finally {
      _choosingSource = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final shelfBook = ref.watch(
      booksProvider.select((books) => _findBook(books, widget.bookId)),
    );
    final book = shelfBook ?? _transientBook;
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
    final bookmarks = ref.watch(
          bookmarksMapProvider.select((m) => m[book.id]),
        ) ??
        const <Bookmark>[];
    final highlights = ref.watch(
          highlightsMapProvider.select((m) => m[book.id]),
        ) ??
        const <ReadingHighlight>[];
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

    final bookmark = widget.bookmark;
    final highlight = widget.highlight;
    final reader = ReaderScreen(
      hasAppStyle: settings.appStyle != AppStyle.classic,
      book: book,
      chapters: _chapters,
      initialChapterIndex: bookmark?.bookId == book.id ? bookmark?.chapterIndex : null,
      initialHighlight: highlight?.bookId == book.id ? highlight : null,
      externalChapterJump: _externalJump,
      matchedSource: matchedSource,
      sourceHeaders: sourceHeaders,
      loadChapterContent: (chapter, {forceRefresh = false}) async {
        final loadToken = ++_chapterLoadToken;
        final content = await onlineService.loadChapterContent(
          book,
          chapter,
          applyReplaceRules: settings.enableReplaceRules,
          forceRefresh: forceRefresh,
        );
        if (mounted &&
            loadToken == _chapterLoadToken &&
            settings.preloadChapterCount > 0 &&
            !book.isLocal) {
          unawaited(onlineService.prefetchNextChapters(
            book,
            chapter,
            count: settings.preloadChapterCount,
          ).then<void>((_) {}, onError: (Object _) {}));
        }
        return content;
      },
      readerSettings: settings.reader,
      themePreset: settings.themePreset,
      accentPreset: settings.accentPreset,
      customAccentRgb: settings.activeAccentRgb,
      bookmarks: bookmarks,
      highlights: highlights,
      onAddBookmark: (bm) {
        if (_findBook(ref.read(booksProvider), book.id) == null) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                behavior: SnackBarBehavior.floating,
                content: Text('请先将书籍放入书架后再添加书签'),
              ),
            );
          }
          return;
        }
        ref.read(bookmarksMapProvider.notifier).addBookmark(bm);
      },
      onRemoveBookmark: (id) =>
          ref.read(bookmarksMapProvider.notifier).removeBookmark(book.id, id),
      onUpsertHighlight: (hl) async {
        if (_findBook(ref.read(booksProvider), book.id) == null) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                behavior: SnackBarBehavior.floating,
                content: Text('请先将书籍放入书架后再保存笔记'),
              ),
            );
          }
          return;
        }
        await ref.read(highlightsMapProvider.notifier).upsertHighlight(hl);
      },
      onRemoveHighlight: (id) =>
          ref.read(highlightsMapProvider.notifier).removeHighlight(book.id, id),
      onSearchInBook: (query) =>
          onlineService.searchInBook(book.id, query),
      onOpenChangeSource: book.isLocal
          ? null
          : () => _openChangeSourceSheet(context, book),
      onOpenBookInfo: () async {
        final result = await context.push<Object?>(
          '/book-info',
          extra: BookInfoRouteArgs(
            initialBook: book,
            initialChapters: _chapters,
            openedFromReader: true,
          ),
        );
        if (!mounted) {
          return;
        }
        final isOnShelf = _findBook(ref.read(booksProvider), book.id) != null;
        if (result is BookInfoPopResult) {
          final nextChapters = result.chapters.isNotEmpty
              ? result.chapters
              : isOnShelf
                  ? await ref
                      .read(chapterRepositoryProvider)
                      .listChapters(book.id)
                  : _chapters;
          if (!mounted) {
            return;
          }
          setState(() {
            if (!isOnShelf) {
              _transientBook = result.book;
            }
            if (nextChapters.isNotEmpty) {
              _chapters = nextChapters;
            }
            if (result.chapterIndex != null) {
              _externalJumpToken++;
              _externalJump = (
                token: _externalJumpToken,
                chapterIndex: result.chapterIndex!,
              );
            }
          });
          return;
        }
        if (isOnShelf) {
          final refreshedChapters =
              await ref.read(chapterRepositoryProvider).listChapters(book.id);
          if (mounted && refreshedChapters.isNotEmpty) {
            setState(() => _chapters = refreshedChapters);
          }
        }
      },
      onOpenChapterDownload: book.isLocal || book.mediaType != BookMediaType.text
          ? null
          : () => unawaited(
                context.push(
                  '/book-download',
                  extra: ChapterDownloadRouteArgs(book, initialChapters: _chapters),
                ),
              ),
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
          message: _formatActionFeedbackMessage(res.value),
        );
      },
      paragraphCommentWebViewBuilder:
          (context, url, title, headers, reloadSignal) {
        return ParagraphCommentWebView(
          url: url,
          title: title,
          headers: headers,
          reloadSignal: reloadSignal,
          cookieStore: ref.read(cookieStoreProvider),
        );
      },
      onRunParagraphCommentAction: (source, marker) async {
        final cmt = ParagraphCommentMarker.parseShowCmt(marker.action);
        String js = marker.action.trim();
        if (js.startsWith('{')) {
          try {
            final decoded = jsonDecode(js);
            if (decoded is Map) {
              final script = decoded['js'] ?? decoded['click'];
              if (script != null) {
                js = script.toString().trim();
              }
            }
          } catch (_) {}
        }
        if (source.isQysg && js.isNotEmpty) {
          await onlineService.executeLoginAction(source, js);
          return;
        }
        final resolvedUrl = resolveParagraphCommentUrl(source.url, cmt?.url);
        if (resolvedUrl != null) {
          await ref.read(webViewBridgeProvider).openInteractiveBrowser(
                url: resolvedUrl,
                title: cmt?.title ?? '段评',
              );
          return;
        }
        if (js.isNotEmpty) {
          await onlineService.executeLoginAction(source, js);
        }
      },
      dictRules: ref.watch(appSettingsProvider.select((s) => s.effectiveDictionaryRules)),
      onLookupDictionary: (rule, word) =>
          DictionaryLookup(ref.read(httpClientProvider)).lookup(rule, word),
      onManageDictionaries: () => unawaited(context.push('/dict-rules')),
      onProgressChanged: ({
        required int chapterIndex,
        required String chapterTitle,
        required int pageIndex,
        required double progress,
      }) {
        if (_findBook(ref.read(booksProvider), book.id) == null) {
          return;
        }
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
      aiSheetBuilder: (_, aiCtx) {
        final latestSettings = ref.read(appSettingsProvider);
        return AiFloatingPanel(
          modelName: latestSettings.aiModel,
          compact: true,
          readerPresentation: true,
          bookTitle: aiCtx.bookTitle,
          chapterTitle: aiCtx.chapterTitle,
          readingContext: aiCtx.chapterContent,
          settings: latestSettings,
          chatService: ref.read(aiChatServiceProvider),
          resolveTools: () =>
              _resolveAppAiTools(ref, ref.read(appSettingsProvider)),
          onSelectModel: (nextModel) => _selectAiModel(ref, nextModel),
        );
      },
      ttsSettings: settings.tts,
      onUpdateTtsSettings: (nextTts) {
        final latest = ref.read(appSettingsProvider);
        ref.read(appSettingsProvider.notifier).updateSettings(
          latest.copyWith(tts: nextTts),
        );
      },
      ttsOverlayBuilder: (
        _,
        onClose,
        chapterTitle,
        chapterText,
        onNextChapter,
        initialStartText,
        initialCharOffset,
        onPlayingChanged,
        pageBreaks,
        onSpeechOffset,
      ) =>
          Consumer(
        builder: (context, innerRef, _) {
          final currentSettings = innerRef.watch(appSettingsProvider);
          final engine = innerRef.watch(ttsEngineProvider);
          return FloatingTtsBar(
            bookTitle: book.title,
            chapterTitle: chapterTitle,
            chapterText: chapterText,
            initialStartText: initialStartText,
            initialCharOffset: initialCharOffset,
            initialRate: currentSettings.tts.speechRate,
            cacheSegments: currentSettings.tts.cacheSegments,
            backgroundPlay: currentSettings.tts.backgroundPlay,
            allowSimultaneousPlay: currentSettings.tts.allowSimultaneousPlay,
            onRateChanged: (nextRate) {
              final latest = innerRef.read(appSettingsProvider);
              innerRef.read(appSettingsProvider.notifier).updateSettings(
                    latest.copyWith(
                      tts: latest.tts.copyWith(speechRate: nextRate),
                    ),
                  );
            },
            onOpenTtsSettings: () => unawaited(context.push('/settings/tts')),
            onPlayingChanged: onPlayingChanged,
            pageBreaks: pageBreaks,
            onSpeechOffset: onSpeechOffset,
            engine: engine,
            onChapterFinished: onNextChapter,
            onClose: onClose,
          );
        },
      ),
    );
    // Keep the same reader state when switching between app and custom paper,
    // using AppTheme.build on both branches so AnimatedTheme interpolates cleanly.
    final reduceMotion = AppMotion.reduced(context);
    final resolvedReaderTheme = AppTheme.build(
      settings.themePreset,
      settings.accentPreset,
      customAccentRgb: settings.activeAccentRgb,
      appStyle: settings.reader.followAppStyle
          ? settings.appStyle
          : AppStyle.classic,
      platformBrightness: MediaQuery.platformBrightnessOf(context),
    );
    return AnimatedTheme(
      duration: reduceMotion ? Duration.zero : AppMotion.theme,
      curve: AppMotion.settle,
      data: reduceMotion
          ? resolvedReaderTheme.copyWith(
              pageTransitionsTheme: AppTheme.reducedMotionTransitions,
              splashFactory: NoSplash.splashFactory,
            )
          : resolvedReaderTheme,
      child: reader,
    );
  }
}

class _MediaBookChapterHost extends ConsumerStatefulWidget {
  const _MediaBookChapterHost({
    required this.bookId,
    required this.fallbackTitle,
    required this.builder,
    this.transientBook,
    this.transientChapters = const <BookChapter>[],
    this.keepSnapshotWhenRemovedFromShelf = false,
  });

  final String bookId;
  final String fallbackTitle;
  final Book? transientBook;
  final List<BookChapter> transientChapters;
  final bool keepSnapshotWhenRemovedFromShelf;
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
  Book? _cachedBook;
  List<BookChapter> _chapters = const <BookChapter>[];
  bool _loaded = false;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _cachedBook = widget.transientBook;
    _chapters = widget.transientChapters;
    unawaited(_load());
  }

  Future<void> _load() async {
    final books = ref.read(booksProvider);
    final shelfBook = _findBook(books, widget.bookId);
    final book = shelfBook ?? _cachedBook;
    if (book == null) {
      if (mounted) {
        setState(() {
          _loaded = true;
          _loadError = null;
        });
      }
      return;
    }
    _cachedBook = book;
    if (shelfBook == null && _chapters.isNotEmpty) {
      if (mounted) {
        setState(() {
          _loaded = true;
          _loadError = null;
        });
      }
      return;
    }
    if (mounted && _loadError != null) {
      setState(() {
        _loaded = false;
        _loadError = null;
      });
    }
    try {
      final chapters = shelfBook != null
          ? await ref.read(onlineBookServiceProvider).ensureChaptersLoaded(book)
          : await ref.read(onlineBookServiceProvider).loadCatalogForDownload(
                book,
                isCancelled: () => !mounted,
              );
      if (!mounted) {
        return;
      }
      setState(() {
        _chapters = chapters;
        _loaded = true;
        _loadError = null;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _loaded = true;
        _loadError = '目录加载失败：$error';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final shelfBook = ref.watch(
      booksProvider.select((books) => _findBook(books, widget.bookId)),
    );
    if (shelfBook != null) {
      _cachedBook = shelfBook;
    }
    final book = shelfBook ??
        ((widget.keepSnapshotWhenRemovedFromShelf ||
                widget.transientBook != null)
            ? _cachedBook
            : null);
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
        body: const CenteredLoading(),
      );
    }
    if (_loadError != null) {
      return Scaffold(
        backgroundColor: context.tokens.canvasBg,
        appBar: AppBar(title: Text(book.title)),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  _loadError!,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: context.tokens.inkSecondary),
                ),
                const SizedBox(height: 16),
                MinimalPill(
                  label: '重试',
                  selected: true,
                  onTap: () => unawaited(_load()),
                ),
              ],
            ),
          ),
        ),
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
        void commitProgress() {
          if (!mounted) return;
          final total = _chapters.isEmpty ? 1 : _chapters.length;
          final title = chapterIdx >= 0 && chapterIdx < _chapters.length
              ? _chapters[chapterIdx].title
              : book.currentChapterTitle;
          final progress = ((chapterIdx + 1) / total).clamp(0.0, 1.0);
          _cachedBook = book.copyWith(
            currentChapterIndex: chapterIdx,
            currentChapterTitle: title,
            currentPageIndex: 0,
            progress: progress,
          );
          if (_findBook(ref.read(booksProvider), book.id) == null) {
            return;
          }
          ref.read(booksProvider.notifier).updateReadingProgress(
                bookId: book.id,
                chapterIndex: chapterIdx,
                chapterTitle: title,
                pageIndex: 0,
                progress: progress,
              );
        }

        if (SchedulerBinding.instance.schedulerPhase ==
            SchedulerPhase.persistentCallbacks) {
          WidgetsBinding.instance.addPostFrameCallback((_) => commitProgress());
        } else {
          commitProgress();
        }
      },
    );
  }
}

Future<bool> _verifyMediaChallenge(
  WidgetRef ref,
  String url,
  String title,
  Map<String, String> headers,
) async {
  final res = await ref.read(webViewBridgeProvider).openInteractiveBrowser(
        url: url,
        title: title,
        headers: headers,
      );
  return res.completed;
}

class _AudioRoute extends StatelessWidget {
  const _AudioRoute({
    required this.bookId,
    this.transientBook,
    this.transientChapters = const <BookChapter>[],
  });

  final String bookId;
  final Book? transientBook;
  final List<BookChapter> transientChapters;

  @override
  Widget build(BuildContext context) {
    return _MediaBookChapterHost(
      bookId: bookId,
      transientBook: transientBook,
      transientChapters: transientChapters,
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
          onRefreshEpisode: (chapter) => ref
              .read(onlineBookServiceProvider)
              .loadMediaStreamUrl(book, chapter, forceRefresh: true),
          onChapterChanged: onChapterChanged,
          onVerifyChallenge: (url, title, challengeHeaders) =>
              _verifyMediaChallenge(ref, url, title, challengeHeaders),
          onOpenBookInfo: () => unawaited(
            ctx.push('/book-info', extra: BookInfoRouteArgs(initialBook: book)),
          ),
        );
      },
    );
  }
}

class _MangaRoute extends StatelessWidget {
  const _MangaRoute({
    required this.bookId,
    this.transientBook,
    this.transientChapters = const <BookChapter>[],
  });

  final String bookId;
  final Book? transientBook;
  final List<BookChapter> transientChapters;

  @override
  Widget build(BuildContext context) {
    return _MediaBookChapterHost(
      bookId: bookId,
      transientBook: transientBook,
      transientChapters: transientChapters,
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
          onRefreshChapter: (chapter) => ref
              .read(onlineBookServiceProvider)
              .loadMangaChapterImages(book, chapter, forceRefresh: true),
          onChapterChanged: onChapterChanged,
          onVerifyChallenge: (url, title, challengeHeaders) =>
              _verifyMediaChallenge(ref, url, title, challengeHeaders),
        );
      },
    );
  }
}

class _VideoRoute extends ConsumerWidget {
  const _VideoRoute({
    required this.bookId,
    this.transientBook,
    this.transientChapters = const <BookChapter>[],
  });

  final String bookId;
  final Book? transientBook;
  final List<BookChapter> transientChapters;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final inShelf = ref.watch(
      booksProvider.select((books) => books.any((b) => b.id == bookId)),
    );
    return _MediaBookChapterHost(
      bookId: bookId,
      transientBook: transientBook,
      transientChapters: transientChapters,
      fallbackTitle: '视频播放',
      keepSnapshotWhenRemovedFromShelf: true,
      builder: (_, innerRef, book, chapters, headers, onChapterChanged) {
        return VideoPlayerScreen(
          book: book,
          chapters: chapters,
          initialChapterIndex: book.currentChapterIndex,
          httpHeaders: headers,
          inBookshelf: inShelf,
          onToggleShelf: () async {
            final currentlyInShelf =
                innerRef.read(booksProvider).any((b) => b.id == book.id);
            if (currentlyInShelf) {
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
          onRefreshEpisode: (chapter) => innerRef
              .read(onlineBookServiceProvider)
              .loadMediaStreamUrl(book, chapter, forceRefresh: true),
          onChapterChanged: onChapterChanged,
          onVerifyChallenge: (url, title, challengeHeaders) =>
              _verifyMediaChallenge(innerRef, url, title, challengeHeaders),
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

Future<void> _openSourceLogin(
  BuildContext context,
  WidgetRef ref,
  BookSource source,
) async {
  final onlineService = ref.read(onlineBookServiceProvider);
  if (source.hasWebLoginUrl) {
    final rawUrl = source.loginUrl?.trim() ?? '';
    await ref.read(webViewBridgeProvider).openInteractiveBrowser(
      url: rawUrl,
      title: '${source.name} - 登录',
    );
    return;
  }

  String? webLoginUrl;
  if (source.isQysg || source.hasJsLoginUi || source.loginJs != null) {
    try {
      webLoginUrl = await onlineService.resolveLoginWebUrl(source);
    } catch (_) {}
  }

  List<RowUiItem> fields = BookSource.parseLoginUi(source.loginUi);
  if (fields.isEmpty && (source.hasJsLoginUi || source.isQysg)) {
    try {
      fields = await onlineService.resolveLoginUi(source);
    } catch (_) {}
  }

  if (!context.mounted) return;
  if (fields.isEmpty &&
      webLoginUrl != null &&
      (webLoginUrl.startsWith('http://') ||
          webLoginUrl.startsWith('https://'))) {
    await ref.read(webViewBridgeProvider).openInteractiveBrowser(
      url: webLoginUrl,
      title: '${source.name} - 登录',
    );
    return;
  }

  if (fields.isEmpty &&
      !source.isQysg &&
      source.loginJs == null &&
      !source.hasJsLoginUi) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      const SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text('该书源未配置登录功能'),
      ),
    );
    return;
  }

  await showReaderSourceLoginUiSheet(
    context: context,
    source: source,
    fields: fields,
    webLoginUrl: webLoginUrl,
    onSaveVariables: (variableJson) => ref
        .read(sourcesProvider.notifier)
        .saveSourceVariable(source, variableJson),
    onOpenWebUrl: (url, title, headers) async {
      final res = await ref.read(webViewBridgeProvider).openInteractiveBrowser(
        url: url,
        title: title,
        headers: headers,
      );
      return res.completed;
    },
    onExecuteAction: (action, formValues) async {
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
        message: _formatActionFeedbackMessage(res.value),
      );
    },
    onRefreshFields: () => onlineService.resolveLoginUi(source),
  );
}

String? _formatActionFeedbackMessage(dynamic value) {
  if (value == null || value is bool || value is Map || value is List) {
    return null;
  }
  final text = value.toString().trim();
  if (text.isEmpty) {
    return null;
  }
  final lower = text.toLowerCase();
  if (lower == 'object' ||
      lower == '[object object]' ||
      lower == 'undefined' ||
      lower == 'null' ||
      lower == 'true' ||
      lower == 'false' ||
      lower == 'nan' ||
      lower == '{}' ||
      lower == '[]' ||
      lower.startsWith('instance of ')) {
    return null;
  }
  return text;
}

class _SourcesRoute extends ConsumerWidget {
  const _SourcesRoute();

  Future<void> _openSourceVariable(
    BuildContext context,
    WidgetRef ref,
    BookSource source,
  ) async {
    final db = ref.read(databaseProvider);
    final repo = ref.read(bookSourceRepositoryProvider);
    final onlineService = ref.read(onlineBookServiceProvider);

    await showSourceVariableSheet(
      context: context,
      source: source,
      onLoadSnapshot: (src) async {
        final savedVar = await repo.getSourceVariable(src.url);
        final cacheEntries = <String, String>{};
        if (db != null) {
          try {
            final rows = db.raw.select(
              'SELECT value FROM app_kv WHERE key = ? LIMIT 1;',
              <Object?>['qysg_cache:${src.url}'],
            );
            if (rows.isNotEmpty) {
              final raw = (rows.first['value'] as String?) ?? '';
              if (raw.trim().startsWith('{')) {
                final decoded = jsonDecode(raw);
                if (decoded is Map) {
                  for (final entry in decoded.entries) {
                    if (entry.key != null && entry.value != null) {
                      cacheEntries[entry.key.toString()] =
                          entry.value.toString();
                    }
                  }
                }
              }
            }
          } catch (_) {}
        }
        var items = BookSource.parseLoginUi(src.loginUi);
        if (src.hasJsLoginUi || src.isQysg) {
          try {
            final resolved = await onlineService.resolveLoginUi(src);
            if (resolved.isNotEmpty) {
              items = resolved;
            }
          } catch (_) {}
        }
        return SourceVariableSnapshot(
          savedVariable: savedVar.isNotEmpty ? savedVar : src.variable,
          loginUiItems: items,
          cacheEntries: cacheEntries,
        );
      },
      onSaveVariable: (newVar, {updatedCacheEntries}) async {
        await ref
            .read(sourcesProvider.notifier)
            .saveSourceVariable(source, newVar);
        if (updatedCacheEntries != null && db != null) {
          try {
            final cacheMap = <String, String>{...updatedCacheEntries};
            if (newVar.isNotEmpty) {
              cacheMap['LoginInfo'] = newVar;
            } else {
              cacheMap.remove('LoginInfo');
            }
            final stmt = db.raw.prepare('''
              INSERT INTO app_kv (key, value) VALUES (?, ?)
              ON CONFLICT(key) DO UPDATE SET value = excluded.value;
            ''');
            try {
              stmt.execute(<Object?>[
                'qysg_cache:${source.url}',
                jsonEncode(cacheMap),
              ]);
            } finally {
              stmt.close();
            }
          } catch (_) {}
        }
      },
    );
  }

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
      onImportJsonText: (rawJson) async {
        final count = await ref
            .read(sourcesProvider.notifier)
            .importFromJson(rawJson);
        if (count > 0) {
          AppLogStore.instance.event('导入书源（$count 条）');
        }
        return count;
      },
      onImportJsonFile: () async {
        final count = await _pickAndImportSourceFile(ref);
        if (count > 0) {
          AppLogStore.instance.event('从文件导入书源（$count 条）');
        }
        return count;
      },
      onDeleteSource: (url) {
        ref.read(sourcesProvider.notifier).removeSource(url);
        AppLogStore.instance.event('删除书源');
      },
      onCreateSource: () => unawaited(context.push('/sources/edit')),
      onEditSource: (source) =>
          unawaited(context.push('/sources/edit', extra: source)),
      onDebugSource: (source) =>
          unawaited(context.push('/sources/debug', extra: source)),
      onLoginSource: (source) => _openSourceLogin(context, ref, source),
      onSearchSource: (source) => unawaited(
        context.push(
          '/search',
          extra: SearchRouteArgs(initialSelectedSources: <String>{source.url}),
        ),
      ),
      onEditSourceVariable: (source) => _openSourceVariable(context, ref, source),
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
  return null;
}
