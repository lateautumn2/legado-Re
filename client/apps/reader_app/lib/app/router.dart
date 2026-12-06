import 'dart:async';

import 'package:core_domain/core_domain.dart';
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
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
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
    label: 'AI',
    icon: Icons.auto_awesome_outlined,
    selectedIcon: Icons.auto_awesome,
  ),
  AdaptiveNavItem(
    label: '设置',
    icon: Icons.tune_outlined,
    selectedIcon: Icons.tune,
  ),
];

final Provider<GoRouter> goRouterProvider = Provider<GoRouter>((ref) {
  return GoRouter(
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
                path: '/ai',
                builder: (context, state) => const _AiTab(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/settings',
                builder: (context, state) => const _SettingsTab(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/reader/:bookId',
        builder: (context, state) {
          final bookId = state.pathParameters['bookId'] ?? '';
          return _ReaderRoute(bookId: bookId);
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
      GoRoute(
        path: '/sources',
        builder: (context, state) => const _SourcesRoute(),
      ),
    ],
  );
});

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
    final settings = ref.watch(appSettingsProvider);

    return BookshelfScreen(
      books: books,
      layout: settings.bookshelfLayout,
      onToggleLayout: () =>
          ref.read(appSettingsProvider.notifier).toggleBookshelfLayout(),
      onOpenSearch: () => context.go('/discover'),
      onImportLocalBook: () => unawaited(_handleImport(context, ref)),
      onDeleteBook: (book) {
        unawaited(ref.read(booksProvider.notifier).removeBook(book.id));
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text('已移除《${book.title}》'),
          ),
        );
      },
      onOpenBook: (book) {
        switch (book.mediaType) {
          case BookMediaType.text:
          case BookMediaType.epub:
          case BookMediaType.audio:
            context.push('/reader/${book.id}');
          case BookMediaType.manga:
            context.push('/manga/${book.id}');
          case BookMediaType.video:
            context.push('/video/${book.id}');
        }
      },
    );
  }
}

class _DiscoverTab extends ConsumerWidget {
  const _DiscoverTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sources = ref.watch(sourcesProvider);
    return DiscoverScreen(
      sources: sources,
      onOpenSources: () => context.push('/sources'),
    );
  }
}

class _AiTab extends ConsumerWidget {
  const _AiTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    return AiAssistantScreen(modelName: settings.aiModel);
  }
}

class _SettingsTab extends ConsumerWidget {
  const _SettingsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    return SettingsScreen(
      settings: settings,
      onUpdateSettings: (next) =>
          ref.read(appSettingsProvider.notifier).updateSettings(next),
      onOpenSources: () => context.push('/sources'),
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

  @override
  void initState() {
    super.initState();
    unawaited(_loadMetadata());
  }

  Future<void> _loadMetadata() async {
    final chapterRepo = ref.read(chapterRepositoryProvider);
    final chapters = await chapterRepo.listChapters(widget.bookId);
    await ref.read(bookmarksMapProvider.notifier).loadForBook(widget.bookId);
    if (!mounted) {
      return;
    }
    setState(() {
      _chapters = chapters;
      _loadedChapters = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final books = ref.watch(booksProvider);
    final book = _findBook(books, widget.bookId);
    final settings = ref.watch(appSettingsProvider);
    final bookmarks =
        ref.watch(bookmarksMapProvider)[book.id] ?? const <Bookmark>[];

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

    return ReaderScreen(
      book: book,
      chapters: _chapters,
      loadChapterContent: (chapter) async {
        final content = await ref
            .read(chapterRepositoryProvider)
            .getChapterContent(book.id, chapter.index);
        return content ?? chapter.content ?? '本章暂无正文内容。';
      },
      readerSettings: settings.reader,
      themePreset: settings.themePreset,
      bookmarks: bookmarks,
      onAddBookmark: (bm) =>
          ref.read(bookmarksMapProvider.notifier).addBookmark(bm),
      onRemoveBookmark: (id) =>
          ref.read(bookmarksMapProvider.notifier).removeBookmark(book.id, id),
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
      aiSheetBuilder: (_) => AiFloatingPanel(
        modelName: settings.aiModel,
        bookTitle: book.title,
      ),
      ttsOverlayBuilder: (_, onClose) => FloatingTtsBar(
        bookTitle: book.title,
        onClose: onClose,
      ),
    );
  }
}

class _MangaRoute extends ConsumerWidget {
  const _MangaRoute({required this.bookId});

  final String bookId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final books = ref.watch(booksProvider);
    return MangaReaderScreen(book: _findBook(books, bookId));
  }
}

class _VideoRoute extends ConsumerWidget {
  const _VideoRoute({required this.bookId});

  final String bookId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final books = ref.watch(booksProvider);
    return VideoPlayerScreen(book: _findBook(books, bookId));
  }
}

class _SourcesRoute extends ConsumerWidget {
  const _SourcesRoute();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sources = ref.watch(sourcesProvider);
    return SourceManageScreen(
      sources: sources,
      onToggleSource: (url, enabled) => ref
          .read(sourcesProvider.notifier)
          .toggleEnabled(url, enabled: enabled),
    );
  }
}

Book _findBook(List<Book> books, String bookId) {
  for (final book in books) {
    if (book.id == bookId) {
      return book;
    }
  }
  return books.first;
}
