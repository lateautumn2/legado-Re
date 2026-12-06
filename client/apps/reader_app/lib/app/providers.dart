import 'dart:async';

import 'package:core_domain/core_domain.dart';
import 'package:core_network/core_network.dart';
import 'package:core_storage/core_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rule_engine/rule_engine.dart';

final Provider<BookRepository> bookRepositoryProvider =
    Provider<BookRepository>((ref) => InMemoryBookRepository());

final Provider<BookSourceRepository> bookSourceRepositoryProvider =
    Provider<BookSourceRepository>((ref) => InMemoryBookSourceRepository());

final Provider<SettingsRepository> settingsRepositoryProvider =
    Provider<SettingsRepository>((ref) => InMemorySettingsRepository());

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
  AppSettings build() => const AppSettings();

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
    final repo = ref.watch(bookRepositoryProvider);
    if (repo is InMemoryBookRepository) {
      return repo.snapshot;
    }
    return InMemoryBookRepository.defaultSeedBooks;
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

class SourcesNotifier extends Notifier<List<BookSource>> {
  @override
  List<BookSource> build() {
    final repo = ref.watch(bookSourceRepositoryProvider);
    if (repo is InMemoryBookSourceRepository) {
      return repo.snapshot;
    }
    return InMemoryBookSourceRepository.defaultSeedSources;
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
