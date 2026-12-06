import 'dart:async';
import 'dart:io';

import 'package:core_domain/core_domain.dart';
import 'package:core_network/core_network.dart';
import 'package:core_storage/core_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reader_app/app/local_book_importer.dart';
import 'package:rule_engine/rule_engine.dart';

final Provider<BookRepository> bookRepositoryProvider =
    Provider<BookRepository>((ref) => InMemoryBookRepository());

final Provider<ChapterRepository> chapterRepositoryProvider =
    Provider<ChapterRepository>((ref) => InMemoryChapterRepository());

final Provider<BookmarkRepository> bookmarkRepositoryProvider =
    Provider<BookmarkRepository>((ref) => InMemoryBookmarkRepository());

final Provider<BookSourceRepository> bookSourceRepositoryProvider =
    Provider<BookSourceRepository>((ref) => InMemoryBookSourceRepository());

final Provider<SettingsRepository> settingsRepositoryProvider =
    Provider<SettingsRepository>((ref) => InMemorySettingsRepository());

final Provider<AppSettings> initialSettingsProvider =
    Provider<AppSettings>((ref) => const AppSettings());

final Provider<List<Book>> initialBooksProvider =
    Provider<List<Book>>((ref) => InMemoryBookRepository.defaultSeedBooks);

final Provider<List<BookSource>> initialSourcesProvider =
    Provider<List<BookSource>>(
  (ref) => InMemoryBookSourceRepository.defaultSeedSources,
);

final Provider<LocalBookImporter> localBookImporterProvider =
    Provider<LocalBookImporter>((ref) {
  return LocalBookImporter(
    bookRepository: ref.watch(bookRepositoryProvider),
    chapterRepository: ref.watch(chapterRepositoryProvider),
  );
});

class _UnimplementedHttpClientPort implements HttpClientPort {
  const _UnimplementedHttpClientPort();

  @override
  Future<NetworkResponse> send(NetworkRequest request) {
    throw UnimplementedError('Dio adapter will be connected in M3');
  }
}

final Provider<SourceExecutorRouter> sourceExecutorRouterProvider =
    Provider<SourceExecutorRouter>((ref) {
  final settings = ref.watch(appSettingsProvider);
  final endpoint = settings.remoteParserEndpoint.trim();
  const httpClient = _UnimplementedHttpClientPort();

  return SourceExecutorRouter(
    localExecutor: const LocalRuleExecutor(httpClient: httpClient),
    remoteExecutor: endpoint.isEmpty
        ? null
        : RemoteProxyExecutor(endpoint: endpoint, httpClient: httpClient),
    isRemoteAvailable: endpoint.isNotEmpty,
  );
});

class AppSettingsNotifier extends Notifier<AppSettings> {
  @override
  AppSettings build() => ref.watch(initialSettingsProvider);

  void updateSettings(AppSettings next) {
    state = next;
    unawaited(ref.read(settingsRepositoryProvider).save(next));
  }

  void updateReaderSettings(ReaderSettings next) {
    updateSettings(state.copyWith(reader: next));
  }

  void setThemePreset(ThemePreset preset) {
    updateSettings(state.copyWith(themePreset: preset));
  }

  void toggleBookshelfLayout() {
    final nextLayout = state.bookshelfLayout == BookshelfLayout.grid
        ? BookshelfLayout.list
        : BookshelfLayout.grid;
    updateSettings(state.copyWith(bookshelfLayout: nextLayout));
  }

  void cycleLightDarkTheme() {
    final nextPreset = state.themePreset == ThemePreset.inkDark
        ? ThemePreset.paperLight
        : ThemePreset.inkDark;
    setThemePreset(nextPreset);
  }
}

final NotifierProvider<AppSettingsNotifier, AppSettings> appSettingsProvider =
    NotifierProvider<AppSettingsNotifier, AppSettings>(
  AppSettingsNotifier.new,
);

class BooksNotifier extends Notifier<List<Book>> {
  @override
  List<Book> build() {
    final initial = ref.watch(initialBooksProvider);
    final repo = ref.watch(bookRepositoryProvider);
    if (repo is InMemoryBookRepository) {
      return repo.snapshot;
    }
    return initial;
  }

  Future<void> refresh() async {
    final books = await ref.read(bookRepositoryProvider).listBooks();
    state = books;
  }

  void addImportedBook(Book book) {
    final withoutOld =
        state.where((item) => item.id != book.id).toList(growable: false);
    state = <Book>[book, ...withoutOld];
  }

  Future<void> removeBook(String bookId) async {
    Book? target;
    for (final book in state) {
      if (book.id == bookId) {
        target = book;
        break;
      }
    }
    state = state.where((item) => item.id != bookId).toList(growable: false);
    await ref.read(bookRepositoryProvider).removeBook(bookId);

    final filePath = target?.filePath;
    if (filePath != null && filePath.isNotEmpty) {
      try {
        final file = File(filePath);
        if (file.existsSync()) {
          await file.delete();
        }
      } catch (_) {
        // Ignore cleanup failure for local file cache.
      }
    }
  }

  void updateReadingProgress({
    required String bookId,
    required int chapterIndex,
    required String chapterTitle,
    required int pageIndex,
    required double progress,
  }) {
    final now = DateTime.now().millisecondsSinceEpoch;
    state = state
        .map(
          (book) => book.id == bookId
              ? book.copyWith(
                  currentChapterIndex: chapterIndex,
                  currentChapterTitle: chapterTitle,
                  currentPageIndex: pageIndex,
                  progress: progress,
                  lastReadAtEpochMs: now,
                )
              : book,
        )
        .toList(growable: false);

    unawaited(
      ref.read(bookRepositoryProvider).updateReadingPosition(
            bookId: bookId,
            chapterIndex: chapterIndex,
            chapterTitle: chapterTitle,
            pageIndex: pageIndex,
            progress: progress,
            lastReadAtEpochMs: now,
          ),
    );
  }

  Book? findById(String id) {
    for (final book in state) {
      if (book.id == id) {
        return book;
      }
    }
    return null;
  }
}

final NotifierProvider<BooksNotifier, List<Book>> booksProvider =
    NotifierProvider<BooksNotifier, List<Book>>(BooksNotifier.new);

class BookmarksMapNotifier extends Notifier<Map<String, List<Bookmark>>> {
  @override
  Map<String, List<Bookmark>> build() => const <String, List<Bookmark>>{};

  Future<void> loadForBook(String bookId) async {
    final items = await ref.read(bookmarkRepositoryProvider).listBookmarks(bookId);
    state = <String, List<Bookmark>>{
      ...state,
      bookId: items,
    };
  }

  void addBookmark(Bookmark bookmark) {
    final existing = state[bookmark.bookId] ?? const <Bookmark>[];
    final next = <Bookmark>[
      bookmark,
      ...existing.where((item) => item.id != bookmark.id),
    ];
    state = <String, List<Bookmark>>{
      ...state,
      bookmark.bookId: next,
    };
    unawaited(ref.read(bookmarkRepositoryProvider).addBookmark(bookmark));
  }

  void removeBookmark(String bookId, String bookmarkId) {
    final existing = state[bookId] ?? const <Bookmark>[];
    final next =
        existing.where((item) => item.id != bookmarkId).toList(growable: false);
    state = <String, List<Bookmark>>{
      ...state,
      bookId: next,
    };
    unawaited(ref.read(bookmarkRepositoryProvider).removeBookmark(bookmarkId));
  }
}

final NotifierProvider<BookmarksMapNotifier, Map<String, List<Bookmark>>>
    bookmarksMapProvider =
    NotifierProvider<BookmarksMapNotifier, Map<String, List<Bookmark>>>(
  BookmarksMapNotifier.new,
);

class SourcesNotifier extends Notifier<List<BookSource>> {
  @override
  List<BookSource> build() {
    final initial = ref.watch(initialSourcesProvider);
    final repo = ref.watch(bookSourceRepositoryProvider);
    if (repo is InMemoryBookSourceRepository) {
      return repo.snapshot;
    }
    return initial;
  }

  void toggleEnabled(String url, {required bool enabled}) {
    unawaited(
      ref.read(bookSourceRepositoryProvider).setEnabled(url, enabled: enabled),
    );
    state = state
        .map(
          (source) =>
              source.url == url ? source.copyWith(enabled: enabled) : source,
        )
        .toList(growable: false);
  }
}

final NotifierProvider<SourcesNotifier, List<BookSource>> sourcesProvider =
    NotifierProvider<SourcesNotifier, List<BookSource>>(SourcesNotifier.new);
