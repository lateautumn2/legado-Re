import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:book_parser/book_parser.dart';
import 'package:core_domain/core_domain.dart';
import 'package:core_network/core_network.dart';
import 'package:core_storage/core_storage.dart';
import 'package:feature_ai/feature_ai.dart';
import 'package:feature_tts/feature_tts.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:reader_app/app/app_log_store.dart';
import 'package:reader_app/app/book_cover_cache.dart';
import 'package:reader_app/app/book_directory_migration.dart';
import 'package:reader_app/app/book_file_storage.dart';
import 'package:reader_app/app/local_book_importer.dart';
import 'package:reader_app/app/online_book_service.dart';
import 'package:reader_app/app/webview/flutter_inappwebview_bridge.dart';
import 'package:reader_app/app/webview/qysg_webview_executor.dart';
import 'package:rule_engine/rule_engine.dart';

final GlobalKey<NavigatorState> rootNavigatorKey = GlobalKey<NavigatorState>();

final Provider<LegadoDatabase?> databaseProvider =
    Provider<LegadoDatabase?>((ref) => null);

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

final Provider<CookieStorePort> cookieStoreProvider =
    Provider<CookieStorePort>((ref) => InMemoryCookieStore());

final Provider<Map<String, Object?>> initialHostUserAgentsProvider =
    Provider<Map<String, Object?>>((ref) => const <String, Object?>{});

final Provider<HostUserAgentStore> hostUserAgentStoreProvider =
    Provider<HostUserAgentStore>((ref) {
  final db = ref.watch(databaseProvider);
  final initialData = ref.watch(initialHostUserAgentsProvider);
  final store = HostUserAgentStore(
    onChanged: db == null
        ? null
        : (Map<String, Object?> data) {
            try {
              final stmt = db.raw.prepare('''
                INSERT INTO app_kv (key, value) VALUES (?, ?)
                ON CONFLICT(key) DO UPDATE SET value = excluded.value;
              ''');
              try {
                stmt.execute(<Object?>['host_user_agents', jsonEncode(data)]);
              } finally {
                stmt.close();
              }
            } catch (_) {}
          },
  );
  if (initialData.isNotEmpty) {
    store.loadFromJson(initialData);
  }
  return store;
});

final Provider<WebViewBridgePort> webViewBridgeProvider =
    Provider<WebViewBridgePort>((ref) {
  return FlutterInAppWebViewBridge(
    navigatorKey: rootNavigatorKey,
    cookieStore: ref.watch(cookieStoreProvider),
    userAgentStore: ref.watch(hostUserAgentStoreProvider),
  );
});

final Provider<BookGroupRepository> bookGroupRepositoryProvider =
    Provider<BookGroupRepository>((ref) => InMemoryBookGroupRepository());

final Provider<SearchKeywordRepository> searchKeywordRepositoryProvider =
    Provider<SearchKeywordRepository>(
  (ref) => InMemorySearchKeywordRepository(),
);

final Provider<ReadRecordRepository> readRecordRepositoryProvider =
    Provider<ReadRecordRepository>((ref) => InMemoryReadRecordRepository());

final Provider<ReplaceRuleRepository> replaceRuleRepositoryProvider =
    Provider<ReplaceRuleRepository>((ref) => InMemoryReplaceRuleRepository());

final Provider<ReadingHighlightRepository> readingHighlightRepositoryProvider =
    Provider<ReadingHighlightRepository>(
  (ref) => InMemoryReadingHighlightRepository(),
);

final Provider<HttpClientPort> httpClientProvider = Provider<HttpClientPort>(
  (ref) {
    final client = DioHttpClient(
      cookieStore: ref.watch(cookieStoreProvider),
      userAgentStore: ref.watch(hostUserAgentStoreProvider),
    );
    ref.onDispose(client.close);
    return client;
  },
);

final Provider<QysgSourceExecutorPort> qysgExecutorProvider =
    Provider<QysgSourceExecutorPort>((ref) {
  final db = ref.watch(databaseProvider);
  late final QysgWebViewExecutor executor;
  executor = QysgWebViewExecutor(
    httpClient: ref.watch(httpClientProvider),
    cookieStore: ref.watch(cookieStoreProvider),
    webViewBridge: ref.watch(webViewBridgeProvider),
    userAgentStore: ref.watch(hostUserAgentStoreProvider),
    navigatorKey: rootNavigatorKey,
    onCoverHint: (source, hint) {
      ref.read(bookCoverCacheProvider).registerRemoteOptions(
            hint.resolvedUrl,
            RemoteCoverRequestOptions(
              headers: hint.headers,
              decrypt: hint.imageDecode
                  ? (url, bytes) =>
                      executor.decryptImage(source, hint.rawUrl, bytes)
                  : null,
            ),
          );
    },
    onAddBookUrl: (bookUrl) async {
      final added = await ref.read(onlineBookServiceProvider).addBookByUrl(
            bookUrl,
          );
      ref.read(booksProvider.notifier).addImportedBook(added);
    },
    onSaveSourceVariable: (sourceUrl, variable) async {
      final repo = ref.read(bookSourceRepositoryProvider);
      await repo.setSourceVariable(sourceUrl, variable);
      await ref.read(sourcesProvider.notifier).refresh();
    },
    onLoadSourceCache: db == null
        ? null
        : (sourceUrl) {
            try {
              final rows = db.raw.select(
                'SELECT value FROM app_kv WHERE key = ? LIMIT 1;',
                <Object?>['qysg_cache:$sourceUrl'],
              );
              if (rows.isNotEmpty) {
                return rows.first['value'] as String?;
              }
            } catch (_) {}
            return null;
          },
    onSaveSourceCache: db == null
        ? null
        : (sourceUrl, serialized) async {
            try {
              final stmt = db.raw.prepare('''
                INSERT INTO app_kv (key, value) VALUES (?, ?)
                ON CONFLICT(key) DO UPDATE SET value = excluded.value;
              ''');
              try {
                stmt.execute(<Object?>['qysg_cache:$sourceUrl', serialized]);
              } finally {
                stmt.close();
              }
            } catch (_) {}
          },
  );
  ref.onDispose(() => unawaited(executor.dispose()));
  return executor;
});

final Provider<AppSettings> initialSettingsProvider =
    Provider<AppSettings>((ref) => const AppSettings());

final Provider<List<Book>> initialBooksProvider =
    Provider<List<Book>>((ref) => const <Book>[]);

final Provider<List<BookSource>> initialSourcesProvider =
    Provider<List<BookSource>>((ref) => const <BookSource>[]);

final Provider<List<BookGroup>> initialBookGroupsProvider =
    Provider<List<BookGroup>>((ref) => const <BookGroup>[]);

final Provider<List<SearchKeyword>> initialSearchKeywordsProvider =
    Provider<List<SearchKeyword>>((ref) => const <SearchKeyword>[]);

final Provider<List<ReadRecord>> initialReadBookRecordsProvider =
    Provider<List<ReadRecord>>((ref) => const <ReadRecord>[]);

final Provider<List<ReadRecordDaily>> initialReadDailyRecordsProvider =
    Provider<List<ReadRecordDaily>>((ref) => const <ReadRecordDaily>[]);

final Provider<List<ReplaceRule>> initialReplaceRulesProvider =
    Provider<List<ReplaceRule>>((ref) => const <ReplaceRule>[]);

final Provider<List<Bookmark>> initialAllBookmarksProvider =
    Provider<List<Bookmark>>((ref) => const <Bookmark>[]);

final bookDirectoryMigrationProvider = Provider<BookDirectoryMigration>(
  (ref) => BookDirectoryMigration(),
);

final bookFileDirectoryProvider =
    NotifierProvider<BookFileDirectoryNotifier, String?>(
      BookFileDirectoryNotifier.new,
    );

class BookFileDirectoryNotifier extends Notifier<String?> {
  static const _key = 'book_file_directory';

  @override
  String? build() {
    final db = ref.watch(databaseProvider);
    final rows = db?.raw.select(
      'SELECT value FROM app_kv WHERE key = ?;',
      [_key],
    );
    return rows == null || rows.isEmpty ? null : rows.first['value'] as String;
  }

  /// Empty string means that the default was explicitly confirmed; null
  /// means that the user has not selected any destination yet.
  void useDefaultDirectory() => selectValidatedDirectory('');

  void selectValidatedDirectory(String? path) {
    _savePath(ref.read(databaseProvider), path);
    state = path;
  }

  Future<BookDirectoryMove> moveTo(String selectedPath) async {
    final db = ref.read(databaseProvider);
    final migration = ref.read(bookDirectoryMigrationProvider);
    late String committedPath;
    late Map<String, String> relocated;
    final result = await migration.move(
      previous: BookFileStorage(customPath: state == '' ? null : state),
      selectedPath: selectedPath,
      localBookPaths: () => db == null
          ? ref.read(booksProvider).where((book) => book.isLocal)
                .map((book) => book.filePath).whereType<String>()
          : db.raw.select(
              'SELECT file_path FROM books WHERE is_local = 1 AND file_path IS NOT NULL;',
            ).map((row) => row['file_path'] as String),
      commit: (newPath, paths) {
        if (db != null) {
          final sql = db.raw;
          sql.execute('BEGIN IMMEDIATE;');
          try {
            for (final entry in paths.entries) {
              sql.execute(
                'UPDATE books SET file_path = ?, '
                'origin_url = CASE WHEN origin_url = ? THEN ? ELSE origin_url END '
                'WHERE is_local = 1 AND file_path = ?;',
                [entry.value, entry.key, entry.value, entry.key],
              );
            }
            _savePath(db, newPath);
            sql.execute('COMMIT;');
          } catch (_) {
            sql.execute('ROLLBACK;');
            rethrow;
          }
        }
        committedPath = newPath;
        relocated = paths;
      },
    );
    // Notifications must not throw into the file rollback after SQLite commits.
    if (ref.mounted) {
      state = committedPath;
      ref.read(booksProvider.notifier).relocateFiles(relocated);
    }
    return result;
  }

  void _savePath(LegadoDatabase? db, String? path) {
    if (path == null) {
      db?.raw.execute('DELETE FROM app_kv WHERE key = ?;', [_key]);
    } else {
      db?.raw.execute(
        'INSERT INTO app_kv (key, value) VALUES (?, ?) '
        'ON CONFLICT(key) DO UPDATE SET value = excluded.value;',
        [_key, path],
      );
    }
  }
}

final bookFileStorageProvider = Provider<BookFileStorage>(
  (ref) {
    final path = ref.watch(bookFileDirectoryProvider);
    return BookFileStorage(customPath: path == '' ? null : path);
  },
);

final discoverSelectedSourceUrlProvider =
    NotifierProvider<DiscoverSelectedSourceNotifier, String?>(
      DiscoverSelectedSourceNotifier.new,
    );

class DiscoverSelectedSourceNotifier extends Notifier<String?> {
  static const String _key = 'discover_selected_source_url';

  @override
  String? build() {
    final db = ref.watch(databaseProvider);
    if (db == null) {
      return null;
    }
    try {
      final rows = db.raw.select(
        'SELECT value FROM app_kv WHERE key = ? LIMIT 1;',
        [_key],
      );
      if (rows.isEmpty) {
        return null;
      }
      final val = rows.first['value'] as String?;
      return (val == null || val.isEmpty) ? null : val;
    } catch (_) {
      return null;
    }
  }

  void select(String sourceUrl) {
    final clean = sourceUrl.trim();
    if (clean.isEmpty || state == clean) {
      return;
    }
    try {
      ref.read(databaseProvider)?.raw.execute(
        'INSERT INTO app_kv (key, value) VALUES (?, ?) '
        'ON CONFLICT(key) DO UPDATE SET value = excluded.value;',
        [_key, clean],
      );
    } catch (_) {}
    state = clean;
  }
}

final discoverGridViewProvider =
    NotifierProvider<DiscoverGridViewNotifier, bool>(
      DiscoverGridViewNotifier.new,
    );

class DiscoverGridViewNotifier extends Notifier<bool> {
  static const String _key = 'discover_grid_view';

  @override
  bool build() {
    final db = ref.watch(databaseProvider);
    if (db == null) return false;
    try {
      final rows = db.raw.select(
        'SELECT value FROM app_kv WHERE key = ? LIMIT 1;',
        [_key],
      );
      if (rows.isEmpty) return false;
      return (rows.first['value'] as String?) == '1';
    } catch (_) {
      return false;
    }
  }

  void setGridView(bool isGrid) {
    if (state == isGrid) return;
    try {
      ref.read(databaseProvider)?.raw.execute(
        'INSERT INTO app_kv (key, value) VALUES (?, ?) '
        'ON CONFLICT(key) DO UPDATE SET value = excluded.value;',
        [_key, isGrid ? '1' : '0'],
      );
    } catch (_) {}
    state = isGrid;
  }
}

final discoverRecentSourcesProvider =
    NotifierProvider<DiscoverRecentSourcesNotifier, List<String>>(
      DiscoverRecentSourcesNotifier.new,
    );

class DiscoverRecentSourcesNotifier extends Notifier<List<String>> {
  static const String _key = 'discover_recent_sources';
  static const int _maxRecent = 6;

  @override
  List<String> build() {
    final db = ref.watch(databaseProvider);
    if (db == null) return const <String>[];
    try {
      final rows = db.raw.select(
        'SELECT value FROM app_kv WHERE key = ? LIMIT 1;',
        [_key],
      );
      if (rows.isEmpty) return const <String>[];
      final raw = rows.first['value'] as String?;
      if (raw == null || raw.isEmpty) return const <String>[];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const <String>[];
      return decoded
          .whereType<String>()
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .take(_maxRecent)
          .toList(growable: false);
    } catch (_) {
      return const <String>[];
    }
  }

  void record(String sourceUrl) {
    final clean = sourceUrl.trim();
    if (clean.isEmpty) return;
    final next = <String>[
      clean,
      ...state.where((u) => u != clean),
    ].take(_maxRecent).toList(growable: false);
    if (next.length == state.length &&
        next.isNotEmpty &&
        state.isNotEmpty &&
        next.first == state.first) {
      return;
    }
    try {
      ref.read(databaseProvider)?.raw.execute(
        'INSERT INTO app_kv (key, value) VALUES (?, ?) '
        'ON CONFLICT(key) DO UPDATE SET value = excluded.value;',
        [_key, jsonEncode(next)],
      );
    } catch (_) {}
    state = next;
  }
}

final bookFileStoragePathProvider = FutureProvider<String>(
  (ref) async => (await ref.watch(bookFileStorageProvider).directory()).path,
);

final Provider<LocalBookImporter> localBookImporterProvider =
    Provider<LocalBookImporter>((ref) {
  final rules = ref.watch(appSettingsProvider.select((s) => s.effectiveTxtTocRules));
  return LocalBookImporter(
    storage: ref.watch(bookFileStorageProvider),
    bookRepository: ref.watch(bookRepositoryProvider),
    chapterRepository: ref.watch(chapterRepositoryProvider),
    parserFacade: LocalBookParserFacade(txtParser: TxtBookParser(rules: rules)),
  );
});

// Keep in-flight limits across parser configuration and service rebuilds.
final Provider<SourceRequestScheduler> sourceRequestSchedulerProvider =
    Provider<SourceRequestScheduler>((ref) => SourceRequestScheduler());

Map<String, String> _loadKvStringMap(LegadoDatabase? db, String key) {
  if (db == null) {
    return const <String, String>{};
  }
  try {
    final rows = db.raw.select(
      'SELECT value FROM app_kv WHERE key = ? LIMIT 1;',
      <Object?>[key],
    );
    if (rows.isEmpty) {
      return const <String, String>{};
    }
    final raw = rows.first['value'] as String?;
    if (raw == null || raw.trim().isEmpty) {
      return const <String, String>{};
    }
    final decoded = jsonDecode(raw);
    if (decoded is Map) {
      return <String, String>{
        for (final entry in decoded.entries)
          if (entry.key != null && entry.value != null)
            entry.key.toString(): entry.value.toString(),
      };
    }
  } catch (_) {}
  return const <String, String>{};
}

void _saveKvStringMap(
  LegadoDatabase? db,
  String key,
  Map<String, String> data,
) {
  if (db == null) {
    return;
  }
  try {
    final stmt = db.raw.prepare('''
      INSERT INTO app_kv (key, value) VALUES (?, ?)
      ON CONFLICT(key) DO UPDATE SET value = excluded.value;
    ''');
    try {
      stmt.execute(<Object?>[key, jsonEncode(data)]);
    } finally {
      stmt.close();
    }
  } catch (_) {}
}

final Provider<LegadoJsRuntime> legadoJsRuntimeProvider =
    Provider<LegadoJsRuntime>((ref) {
  final db = ref.watch(databaseProvider);
  Timer? cacheSaveTimer;
  Timer? loginSaveTimer;
  Map<String, String>? pendingCache;
  Map<String, String>? pendingLogin;

  void flushPending() {
    cacheSaveTimer?.cancel();
    cacheSaveTimer = null;
    loginSaveTimer?.cancel();
    loginSaveTimer = null;
    if (pendingCache != null) {
      final next = pendingCache!;
      pendingCache = null;
      _saveKvStringMap(db, 'legado_js_cache_v1', next);
    }
    if (pendingLogin != null) {
      final next = pendingLogin!;
      pendingLogin = null;
      _saveKvStringMap(db, 'legado_js_login_info_v1', next);
    }
  }

  ref.onDispose(flushPending);

  return LegadoJsRuntime(
    httpClient: ref.watch(httpClientProvider),
    cookieStore: ref.watch(cookieStoreProvider),
    webViewBridge: ref.watch(webViewBridgeProvider),
    compilationCache: SourceJsCompilationCache(),
    initialCacheStore: _loadKvStringMap(db, 'legado_js_cache_v1'),
    initialLoginInfoStore: _loadKvStringMap(db, 'legado_js_login_info_v1'),
    onCacheChanged: db == null
        ? null
        : (cache) {
            pendingCache = cache;
            cacheSaveTimer?.cancel();
            cacheSaveTimer = Timer(const Duration(milliseconds: 250), () {
              final next = pendingCache;
              pendingCache = null;
              if (next != null) {
                _saveKvStringMap(db, 'legado_js_cache_v1', next);
              }
            });
          },
    onLoginInfoChanged: db == null
        ? null
        : (loginInfo) {
            pendingLogin = loginInfo;
            loginSaveTimer?.cancel();
            loginSaveTimer = Timer(const Duration(milliseconds: 120), () {
              final next = pendingLogin;
              pendingLogin = null;
              if (next != null) {
                _saveKvStringMap(db, 'legado_js_login_info_v1', next);
              }
            });
          },
  );
});

final Provider<SourceExecutorRouter> sourceExecutorRouterProvider =
    Provider<SourceExecutorRouter>((ref) {
  final endpoint = ref.watch(appSettingsProvider.select((settings) =>
      settings.sourceSettings.remoteParsingEnabled
          ? settings.remoteParserEndpoint.trim()
          : '',
  ));
  final httpClient = ref.watch(httpClientProvider);
  final cookieStore = ref.watch(cookieStoreProvider);
  final webViewBridge = ref.watch(webViewBridgeProvider);
  final qysgExecutor = ref.watch(qysgExecutorProvider);
  final userAgentStore = ref.watch(hostUserAgentStoreProvider);
  final jsRuntime = ref.watch(legadoJsRuntimeProvider);

  return SourceExecutorRouter(
    scheduler: ref.watch(sourceRequestSchedulerProvider),
    localExecutor: LocalRuleExecutor(
      backgroundToc: true,
      httpClient: httpClient,
      cookieStore: cookieStore,
      webViewBridge: webViewBridge,
      qysgExecutor: qysgExecutor,
      userAgentStore: userAgentStore,
      jsRuntime: jsRuntime,
      onCoverHint: (source, hint) {
        ref.read(bookCoverCacheProvider).registerRemoteOptions(
              hint.resolvedUrl,
              RemoteCoverRequestOptions(
                headers: hint.headers,
                decrypt: hint.imageDecode
                    ? (url, bytes) =>
                        jsRuntime.decryptCoverBytes(source, hint.rawUrl, bytes)
                    : null,
              ),
            );
      },
    ),
    remoteExecutor: endpoint.isEmpty
        ? null
        : RemoteProxyExecutor(endpoint: endpoint, httpClient: httpClient),
    isRemoteAvailable: endpoint.isNotEmpty,
  );
});

final Provider<OnlineBookService> onlineBookServiceProvider =
    Provider<OnlineBookService>((ref) {
  final sourceSettings = ref.watch(appSettingsProvider.select(
    (settings) => settings.sourceSettings.copyWith(lastAutoUpdateAtEpochMs: 0),
  ));
  final service = OnlineBookService(
    onTocLog: debugPrint,
    sourceSettings: sourceSettings,
    bookRepo: ref.watch(bookRepositoryProvider),
    chapterRepo: ref.watch(chapterRepositoryProvider),
    sourceRepo: ref.watch(bookSourceRepositoryProvider),
    replaceRuleRepo: ref.watch(replaceRuleRepositoryProvider),
    router: ref.watch(sourceExecutorRouterProvider),
    httpClient: ref.watch(httpClientProvider),
    cookieStore: ref.watch(cookieStoreProvider),
    webViewBridge: ref.watch(webViewBridgeProvider),
    qysgExecutor: ref.watch(qysgExecutorProvider),
    userAgentStore: ref.watch(hostUserAgentStoreProvider),
  );
  ref.onDispose(service.stopPrefetch);
  return service;
});

final Provider<AiChatService> aiChatServiceProvider = Provider<AiChatService>(
  (ref) {
    final client = ref.watch(httpClientProvider);
    final service = client is DioHttpClient
        ? AiChatService.streaming(httpClient: client)
        : AiChatService(httpClient: client);
    ref.onDispose(service.dispose);
    return service;
  },
);

final Provider<AiMcpClient> aiMcpClientProvider = Provider<AiMcpClient>(
  (ref) => AiMcpClient(httpClient: ref.watch(httpClientProvider)),
);

final Provider<TtsEnginePort> ttsEngineProvider = Provider<TtsEnginePort>((ref) {
  // Changing page following must not recreate the engine mid-utterance.
  final ttsSettings = ref.watch(
    appSettingsProvider.select((s) => s.tts.copyWith(autoPageTurn: true)),
  );
  final engine = createTtsEngine(
    ttsSettings,
    httpClient: ref.read(httpClientProvider),
  );
  ref.onDispose(() => unawaited(engine.dispose()));
  return engine;
});

final Provider<WebDavSyncRepository> webDavSyncRepositoryProvider =
    Provider<WebDavSyncRepository>((ref) {
  final persistentDb = ref.watch(databaseProvider);
  final db = persistentDb ?? LegadoDatabase.openInMemory();
  if (persistentDb == null) {
    ref.onDispose(db.dispose);
  }
  final webDavClient = DioHttpClient();
  ref.onDispose(webDavClient.close);
  return WebDavSyncRepository(
    database: db,
    // DAV credentials and responses should not share the book-source cookie jar.
    httpClient: webDavClient,
    readSettings: () => ref.read(appSettingsProvider),
    onSettingsRestored: (restored) async {
      ref.read(appSettingsProvider.notifier).applyRestoredSettings(restored);
    },
    onDataRestored: () async {
      await Future.wait(<Future<void>>[
        ref.read(booksProvider.notifier).refresh(),
        ref.read(sourcesProvider.notifier).refresh(),
        ref.read(bookGroupsProvider.notifier).refresh(),
        ref.read(replaceRulesProvider.notifier).refresh(),
        ref.read(readRecordsProvider.notifier).refresh(),
        ref.read(allBookmarksProvider.notifier).refresh(),
        ref.read(searchKeywordsProvider.notifier).refresh(),
      ]);
      ref.invalidate(bookmarksMapProvider);
      ref.invalidate(highlightsMapProvider);
    },
  );
});

/// One startup pull for this application container, shared with resume-on-launch.
final startupWebDavSyncProvider = FutureProvider<void>((ref) async {
  final settings = ref.read(appSettingsProvider);
  final sync = settings.webDavSync;
  if (settings.webDavUrl.trim().isEmpty || !sync.syncOnOpen ||
      !sync.hasSelectedContent) {
    return;
  }
  try {
    await ref.read(webDavSyncRepositoryProvider)
        .pullFromRemote(preserveLocalDefinitions: true);
  } catch (_) {
    // A cloud error must not stall startup or log credentials.
  }
});

class AppSettingsNotifier extends Notifier<AppSettings> {
  @override
  AppSettings build() => ref.watch(initialSettingsProvider);

  void updateSettings(AppSettings next) {
    final prev = state;
    state = next;
    unawaited(ref.read(settingsRepositoryProvider).save(next));
    if (prev.themePreset != next.themePreset) {
      AppLogStore.instance.event('切换主题：${next.themePreset.name}');
    }
    if (prev.appStyle != next.appStyle) {
      AppLogStore.instance.event('切换界面风格：${next.appStyle.name}');
    }
  }

  void applyRestoredSettings(AppSettings restored) {
    state = restored;
  }

  void updateReaderSettings(ReaderSettings next) {
    updateSettings(state.copyWith(reader: next));
  }

  void setThemePreset(ThemePreset preset) {
    updateSettings(state.copyWith(themePreset: preset, useCustomAccent: false));
  }

  void setBookshelfLayout(BookshelfLayout layout) {
    if (state.bookshelfLayout == layout) return;
    AppLogStore.instance.event('切换书架布局：${layout.name}');
    updateSettings(state.copyWith(bookshelfLayout: layout));
  }

  void toggleBookshelfLayout() {
    final nextLayout = switch (state.bookshelfLayout) {
      BookshelfLayout.grid => BookshelfLayout.list,
      BookshelfLayout.list => BookshelfLayout.shelf3d,
      BookshelfLayout.shelf3d => BookshelfLayout.grid,
    };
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
    if (repo is InMemoryBookRepository && initial.isEmpty) {
      return repo.snapshot;
    }
    return initial;
  }

  Future<void> refresh() async {
    final books = await ref.read(bookRepositoryProvider).listBooks();
    if (!ref.mounted) {
      return;
    }
    state = books;
  }

  void relocateFiles(Map<String, String> paths) {
    if (paths.isEmpty) return;
    state = [
      for (final book in state)
        if (paths[book.isLocal ? book.filePath : null] case final String destination)
          book.copyWith(
            filePath: destination,
            originUrl: book.originUrl == book.filePath ? destination : book.originUrl,
          )
        else
          book,
    ];
  }

  void addImportedBook(Book book) {
    final withoutOld =
        state.where((item) => item.id != book.id).toList(growable: false);
    state = <Book>[book, ...withoutOld];
  }

  Future<void> updateBookGroup(String bookId, String groupId) async {
    Book? target;
    state = state.map((book) {
      if (book.id == bookId) {
        target = book.copyWith(groupId: groupId);
        return target!;
      }
      return book;
    }).toList(growable: false);
    if (target != null) {
      await ref.read(bookRepositoryProvider).upsertBook(target!);
    }
  }

  Future<void> updateBook(Book updated) async {
    state = state
        .map((book) => book.id == updated.id ? updated : book)
        .toList(growable: false);
    await ref.read(bookRepositoryProvider).upsertBook(updated);
  }

  Future<void> clearCustomCoverForPath(String path) async {
    final target = p.normalize(path.trim());
    if (target.isEmpty) return;
    final affected = state
        .where((book) {
          final custom = book.customCoverUrl?.trim();
          return custom != null &&
              custom.isNotEmpty &&
              p.equals(p.normalize(custom), target);
        })
        .toList(growable: false);
    if (affected.isEmpty) return;
    final affectedIds = affected.map((b) => b.id).toSet();
    state = state
        .map(
          (book) => affectedIds.contains(book.id)
              ? book.copyWith(clearCustomCover: true)
              : book,
        )
        .toList(growable: false);
    final repo = ref.read(bookRepositoryProvider);
    for (final book in affected) {
      await repo.upsertBook(book.copyWith(clearCustomCover: true));
    }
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
    if (target != null &&
        target.isLocal &&
        filePath != null &&
        filePath.isNotEmpty) {
      final stillReferenced = state.any(
        (other) => other.filePath == filePath,
      );
      if (!stillReferenced) {
        try {
          final file = File(filePath);
          if (await file.exists()) {
            await file.delete();
          }
        } catch (_) {
          // Ignore cleanup failure for local file cache.
        }
      }
    }

    // Clean up orphaned extracted EPUB cover/image directory if unused.
    final coverPath = target?.coverUrl?.trim();
    if (target != null &&
        target.isLocal &&
        target.mediaType == BookMediaType.epub &&
        coverPath != null &&
        coverPath.isNotEmpty) {
      final stillReferenced = state.any(
        (other) =>
            other.coverUrl != null &&
            p.equals(p.normalize(other.coverUrl!), p.normalize(coverPath)),
      );
      if (!stillReferenced) {
        try {
          final docs = await getApplicationDocumentsDirectory();
          final epubImagesRoot = p.normalize(p.join(docs.path, 'epub_images'));
          final coverDir = p.normalize(p.dirname(coverPath));
          if (p.isWithin(epubImagesRoot, coverDir) &&
              p.equals(p.dirname(coverDir), epubImagesRoot)) {
            final dir = Directory(coverDir);
            if (await dir.exists()) {
              await dir.delete(recursive: true);
            }
          }
        } catch (_) {
          // Best-effort cleanup of extracted EPUB images.
        }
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

class AllBookmarksNotifier extends Notifier<List<Bookmark>> {
  @override
  List<Bookmark> build() => ref.watch(initialAllBookmarksProvider);

  Future<void> refresh() async {
    final items = await ref.read(bookmarkRepositoryProvider).listAllBookmarks();
    if (!ref.mounted) return;
    state = items;
  }

  Future<void> removeBookmark(Bookmark bm) async {
    state = state.where((b) => b.id != bm.id).toList(growable: false);
    await ref.read(bookmarkRepositoryProvider).removeBookmark(bm.id);
    if (!ref.mounted) return;
    await ref.read(bookmarksMapProvider.notifier).loadForBook(bm.bookId);
  }
}

final NotifierProvider<AllBookmarksNotifier, List<Bookmark>>
    allBookmarksProvider =
    NotifierProvider<AllBookmarksNotifier, List<Bookmark>>(
  AllBookmarksNotifier.new,
);

class BookmarksMapNotifier extends Notifier<Map<String, List<Bookmark>>> {
  @override
  Map<String, List<Bookmark>> build() => const <String, List<Bookmark>>{};

  Future<void> loadForBook(String bookId) async {
    final items = await ref.read(bookmarkRepositoryProvider).listBookmarks(bookId);
    if (!ref.mounted) return;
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
    unawaited(() async {
      try {
        await ref.read(bookmarkRepositoryProvider).addBookmark(bookmark);
        if (!ref.mounted) return;
        await ref.read(allBookmarksProvider.notifier).refresh();
      } catch (error) {
        debugPrint('Legado: addBookmark failed: $error');
      }
    }());
  }

  void removeBookmark(String bookId, String bookmarkId) {
    final existing = state[bookId] ?? const <Bookmark>[];
    final next =
        existing.where((item) => item.id != bookmarkId).toList(growable: false);
    state = <String, List<Bookmark>>{
      ...state,
      bookId: next,
    };
    unawaited(() async {
      try {
        await ref.read(bookmarkRepositoryProvider).removeBookmark(bookmarkId);
        if (!ref.mounted) return;
        await ref.read(allBookmarksProvider.notifier).refresh();
      } catch (error) {
        debugPrint('Legado: removeBookmark failed: $error');
      }
    }());
  }
}

final NotifierProvider<BookmarksMapNotifier, Map<String, List<Bookmark>>>
    bookmarksMapProvider =
    NotifierProvider<BookmarksMapNotifier, Map<String, List<Bookmark>>>(
  BookmarksMapNotifier.new,
);

class HighlightsMapNotifier
    extends Notifier<Map<String, List<ReadingHighlight>>> {
  @override
  Map<String, List<ReadingHighlight>> build() =>
      const <String, List<ReadingHighlight>>{};

  Future<void> loadForBook(String bookId) async {
    final items =
        await ref.read(readingHighlightRepositoryProvider).listHighlights(bookId);
    if (!ref.mounted) {
      return;
    }
    state = <String, List<ReadingHighlight>>{
      ...state,
      bookId: items,
    };
  }

  Future<void> upsertHighlight(ReadingHighlight highlight) async {
    final existing = state[highlight.bookId] ?? const <ReadingHighlight>[];
    final next = <ReadingHighlight>[
      highlight,
      ...existing.where((item) => item.id != highlight.id),
    ];
    state = <String, List<ReadingHighlight>>{
      ...state,
      highlight.bookId: next,
    };
    await ref.read(readingHighlightRepositoryProvider).upsertHighlight(highlight);
  }

  Future<void> removeHighlight(String bookId, String highlightId) async {
    final existing = state[bookId] ?? const <ReadingHighlight>[];
    final next = existing
        .where((item) => item.id != highlightId)
        .toList(growable: false);
    state = <String, List<ReadingHighlight>>{
      ...state,
      bookId: next,
    };
    await ref
        .read(readingHighlightRepositoryProvider)
        .removeHighlight(highlightId);
  }
}

final NotifierProvider<HighlightsMapNotifier,
        Map<String, List<ReadingHighlight>>> highlightsMapProvider =
    NotifierProvider<HighlightsMapNotifier, Map<String, List<ReadingHighlight>>>(
  HighlightsMapNotifier.new,
);

class BookGroupsNotifier extends Notifier<List<BookGroup>> {
  @override
  List<BookGroup> build() => ref.watch(initialBookGroupsProvider);

  Future<void> createGroup(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      return;
    }
    final group = BookGroup(
      id: 'grp-${DateTime.now().microsecondsSinceEpoch}',
      name: trimmed,
      order: state.length,
    );
    await ref.read(bookGroupRepositoryProvider).upsertGroup(group);
    final groups = await ref.read(bookGroupRepositoryProvider).listGroups();
    if (!ref.mounted) return;
    state = groups;
  }

  Future<void> refresh() async {
    final groups = await ref.read(bookGroupRepositoryProvider).listGroups();
    if (!ref.mounted) return;
    state = groups;
  }

  Future<void> removeGroup(String id) async {
    await ref.read(bookGroupRepositoryProvider).removeGroup(id);
    final groups = await ref.read(bookGroupRepositoryProvider).listGroups();
    if (!ref.mounted) return;
    state = groups;
  }
}

final NotifierProvider<BookGroupsNotifier, List<BookGroup>> bookGroupsProvider =
    NotifierProvider<BookGroupsNotifier, List<BookGroup>>(
  BookGroupsNotifier.new,
);

class SearchKeywordsNotifier extends Notifier<List<SearchKeyword>> {
  @override
  List<SearchKeyword> build() => ref.watch(initialSearchKeywordsProvider);

  Future<void> refresh() async {
    final items = await ref.read(searchKeywordRepositoryProvider).listKeywords();
    if (!ref.mounted) return;
    state = items;
  }

  Future<void> recordKeyword(String word) async {
    await ref.read(searchKeywordRepositoryProvider).recordKeyword(word);
    final items = await ref.read(searchKeywordRepositoryProvider).listKeywords();
    if (!ref.mounted) return;
    state = items;
  }

  Future<void> removeKeyword(String word) async {
    await ref.read(searchKeywordRepositoryProvider).removeKeyword(word);
    final items = await ref.read(searchKeywordRepositoryProvider).listKeywords();
    if (!ref.mounted) return;
    state = items;
  }

  Future<void> clearAll() async {
    await ref.read(searchKeywordRepositoryProvider).clearAll();
    if (!ref.mounted) return;
    state = const <SearchKeyword>[];
  }
}

final NotifierProvider<SearchKeywordsNotifier, List<SearchKeyword>>
    searchKeywordsProvider =
    NotifierProvider<SearchKeywordsNotifier, List<SearchKeyword>>(
  SearchKeywordsNotifier.new,
);

class ReadRecordsState {
  const ReadRecordsState({
    this.bookRecords = const <ReadRecord>[],
    this.dailyRecords = const <ReadRecordDaily>[],
  });

  final List<ReadRecord> bookRecords;
  final List<ReadRecordDaily> dailyRecords;
}

class ReadRecordsNotifier extends Notifier<ReadRecordsState> {
  int _refreshVersion = 0;
  @override
  ReadRecordsState build() => ReadRecordsState(
        bookRecords: ref.watch(initialReadBookRecordsProvider),
        dailyRecords: ref.watch(initialReadDailyRecordsProvider),
      );

  Future<void> recordDuration({
    required Book book,
    required int deltaMs,
    int? startedAtEpochMs,
    int? endedAtEpochMs,
  }) async {
    if (deltaMs <= 0) {
      return;
    }
    final repo = ref.read(readRecordRepositoryProvider);
    await repo.addReadDuration(
      bookId: book.id,
      bookTitle: book.title,
      author: book.author,
      coverUrl: book.effectiveCoverUrl,
      deltaMs: deltaMs,
      startedAtEpochMs: startedAtEpochMs,
      nowEpochMs: endedAtEpochMs,
    );
    if (!ref.mounted) return;
    await refresh();
    if (ref.mounted) await ref.read(booksProvider.notifier).refresh();
  }

  Future<void> refresh() async {
    final request = ++_refreshVersion;
    final repo = ref.read(readRecordRepositoryProvider);
    final (books, daily) =
        await (repo.listBookRecords(), repo.listDailyRecords()).wait;
    if (!ref.mounted || request != _refreshVersion) return;
    state = ReadRecordsState(bookRecords: books, dailyRecords: daily);
  }

  Future<void> deleteBookRecord(String bookId) async {
    await ref.read(readRecordRepositoryProvider).deleteBookRecord(bookId);
    if (ref.mounted) await refresh();
  }

  Future<void> clearAll() async {
    await ref.read(readRecordRepositoryProvider).clearAll();
    if (ref.mounted) await refresh();
  }
}

final NotifierProvider<ReadRecordsNotifier, ReadRecordsState>
    readRecordsProvider =
    NotifierProvider<ReadRecordsNotifier, ReadRecordsState>(
  ReadRecordsNotifier.new,
);

class ReplaceRulesNotifier extends Notifier<List<ReplaceRule>> {
  @override
  List<ReplaceRule> build() => ref.watch(initialReplaceRulesProvider);

  Future<void> upsertRule(ReplaceRule rule) async {
    await ref.read(replaceRuleRepositoryProvider).upsertRule(rule);
    ref.read(onlineBookServiceProvider).invalidateReplaceRulesCache();
    final items = await ref.read(replaceRuleRepositoryProvider).listRules();
    if (!ref.mounted) return;
    state = items;
  }

  Future<void> toggleEnabled(String id, bool enabled) async {
    await ref
        .read(replaceRuleRepositoryProvider)
        .setEnabled(id, enabled: enabled);
    ref.read(onlineBookServiceProvider).invalidateReplaceRulesCache();
    if (!ref.mounted) return;
    state = state
        .map((r) => r.id == id ? r.copyWith(enabled: enabled) : r)
        .toList(growable: false);
  }

  Future<void> refresh() async {
    final items = await ref.read(replaceRuleRepositoryProvider).listRules();
    if (!ref.mounted) return;
    state = items;
  }

  Future<void> removeRule(String id) async {
    await ref.read(replaceRuleRepositoryProvider).removeRule(id);
    ref.read(onlineBookServiceProvider).invalidateReplaceRulesCache();
    final items = await ref.read(replaceRuleRepositoryProvider).listRules();
    if (!ref.mounted) return;
    state = items;
  }
}

final NotifierProvider<ReplaceRulesNotifier, List<ReplaceRule>>
    replaceRulesProvider =
    NotifierProvider<ReplaceRulesNotifier, List<ReplaceRule>>(
  ReplaceRulesNotifier.new,
);

class SourcesNotifier extends Notifier<List<BookSource>> {
  @override
  List<BookSource> build() {
    final initial = ref.watch(initialSourcesProvider);
    final repo = ref.watch(bookSourceRepositoryProvider);
    if (repo is InMemoryBookSourceRepository && initial.isEmpty) {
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

  Future<int> importFromJson(
    String rawInput, {
    String? sourceUrlHint,
  }) async {
    final cleaned = rawInput.replaceFirst(RegExp(r'^\uFEFF+'), '').trim();
    if (cleaned.isEmpty) {
      return 0;
    }

    final List<BookSource> parsed;
    final urls = _extractImportUrls(cleaned);
    if (urls != null) {
      final httpClient = ref.read(httpClientProvider);
      final collected = <BookSource>[];
      for (final url in urls) {
        final response = await httpClient.send(
          NetworkRequest(
            url: url,
            timeout: const Duration(seconds: 25),
          ),
        );
        if (response.statusCode < 200 || response.statusCode >= 300) {
          throw StateError(
            '网络请求失败 (HTTP ${response.statusCode}): $url',
          );
        }
        try {
          collected.addAll(
            BookSource.parseSources(response.body, sourceUrlHint: url),
          );
        } on FormatException {
          throw StateError('链接返回的不是有效 Legado JSON 或轻悦时光 HTML: $url');
        }
      }
      parsed = collected;
    } else {
      parsed = BookSource.parseSources(cleaned, sourceUrlHint: sourceUrlHint);
    }

    if (parsed.isEmpty) {
      return 0;
    }
    final repo = ref.read(bookSourceRepositoryProvider);
    await repo.upsertSources(parsed);
    final nextSources = await repo.listSources();
    if (!ref.mounted) return parsed.length;
    state = nextSources;
    return parsed.length;
  }

  static List<String>? _extractImportUrls(String input) {
    if (input.startsWith('{') || input.startsWith('[')) {
      return null;
    }
    final lines = input
        .split(RegExp(r'[\r\n]+'))
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList(growable: false);
    if (lines.isEmpty) {
      return null;
    }

    final urls = <String>[];
    for (final line in lines) {
      if (line.startsWith('legado://')) {
        final parsedUri = Uri.tryParse(line);
        final src = parsedUri?.queryParameters['src']?.trim();
        if (src == null ||
            (!src.startsWith('http://') && !src.startsWith('https://'))) {
          throw StateError('legado:// 链接缺少有效的 src 参数');
        }
        urls.add(src);
      } else if (line.startsWith('http://') || line.startsWith('https://')) {
        urls.add(line);
      } else {
        return null;
      }
    }
    return urls.isEmpty ? null : urls;
  }

  Future<void> refresh() async {
    final nextSources = await ref.read(bookSourceRepositoryProvider).listSources();
    if (!ref.mounted) return;
    state = nextSources;
  }

  Future<void> saveSource(BookSource source) async {
    final repo = ref.read(bookSourceRepositoryProvider);
    await repo.upsertSource(source);
    final nextSources = await repo.listSources();
    if (!ref.mounted) return;
    state = nextSources;
  }

  Future<void> saveSourceVariable(BookSource source, String newVariable) async {
    final repo = ref.read(bookSourceRepositoryProvider);
    await repo.setSourceVariable(source.url, newVariable);
    state = state
        .map(
          (item) => item.url == source.url
              ? item.copyWith(variable: newVariable)
              : item,
        )
        .toList(growable: false);
  }

  void removeSource(String url) {
    state = state.where((s) => s.url != url).toList(growable: false);
    unawaited(ref.read(bookSourceRepositoryProvider).removeSource(url));
  }
}

final NotifierProvider<SourcesNotifier, List<BookSource>> sourcesProvider =
    NotifierProvider<SourcesNotifier, List<BookSource>>(SourcesNotifier.new);
