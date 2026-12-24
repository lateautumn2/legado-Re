import 'dart:convert';

import 'package:core_storage/core_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:reader_app/app/app_log_store.dart';
import 'package:reader_app/app/legado_app.dart';
import 'package:reader_app/app/providers.dart';
import 'package:reader_app/app/windows_startup.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final application = _prepareApplication();
  if (defaultTargetPlatform == TargetPlatform.windows) {
    runApp(WindowsStartup(application: application));
  } else {
    // Mobile displays the platform-native launch screen until the first frame.
    runApp(await application);
  }
}

Future<Widget> _prepareApplication() async {
  final docsDir = await getApplicationDocumentsDirectory();
  AppLogStore.instance.installErrorHooks(docsDir: docsDir);
  final dbPath = p.join(docsDir.path, 'legado_v4.db');
  final database = LegadoDatabase.openFile(dbPath);

  final bookRepo = SqliteBookRepository(database);
  final chapterRepo = SqliteChapterRepository(database);
  final bookmarkRepo = SqliteBookmarkRepository(database);
  final sourceRepo = SqliteBookSourceRepository(database);
  final settingsRepo = SqliteSettingsRepository(database);
  final cookieStore = SqliteCookieStore(database);
  final groupRepo = SqliteBookGroupRepository(database);
  final keywordRepo = SqliteSearchKeywordRepository(database);
  final readRecordRepo = SqliteReadRecordRepository(database);
  final replaceRuleRepo = SqliteReplaceRuleRepository(database);
  final highlightRepo = SqliteReadingHighlightRepository(database);

  final books = await bookRepo.listBooks();
  final sources = await sourceRepo.listSources();
  final groups = await groupRepo.listGroups();
  final keywords = await keywordRepo.listKeywords();
  final bookRecords = await readRecordRepo.listBookRecords();
  final dailyRecords = await readRecordRepo.listDailyRecords();
  final replaceRules = await replaceRuleRepo.listRules();
  final allBookmarks = await bookmarkRepo.listAllBookmarks();
  final settings = await settingsRepo.load();
  var initialHostUserAgents = const <String, Object?>{};
  try {
    final kvRows = database.raw.select(
      "SELECT value FROM app_kv WHERE key = 'host_user_agents' LIMIT 1;",
    );
    if (kvRows.isNotEmpty) {
      final raw = kvRows.first['value'] as String?;
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          initialHostUserAgents = <String, Object?>{
            for (final entry in decoded.entries)
              if (entry.key is String) entry.key as String: entry.value,
          };
        }
      }
    }
  } catch (error) {
    debugPrint('Legado: failed to load host_user_agents: $error');
  }

  return ProviderScope(
    overrides: [
      databaseProvider.overrideWithValue(database),
      bookRepositoryProvider.overrideWithValue(bookRepo),
      chapterRepositoryProvider.overrideWithValue(chapterRepo),
      bookmarkRepositoryProvider.overrideWithValue(bookmarkRepo),
      bookSourceRepositoryProvider.overrideWithValue(sourceRepo),
      settingsRepositoryProvider.overrideWithValue(settingsRepo),
      cookieStoreProvider.overrideWithValue(cookieStore),
      bookGroupRepositoryProvider.overrideWithValue(groupRepo),
      searchKeywordRepositoryProvider.overrideWithValue(keywordRepo),
      readRecordRepositoryProvider.overrideWithValue(readRecordRepo),
      replaceRuleRepositoryProvider.overrideWithValue(replaceRuleRepo),
      readingHighlightRepositoryProvider.overrideWithValue(highlightRepo),
      initialBooksProvider.overrideWithValue(books),
      initialSourcesProvider.overrideWithValue(sources),
      initialBookGroupsProvider.overrideWithValue(groups),
      initialSearchKeywordsProvider.overrideWithValue(keywords),
      initialReadBookRecordsProvider.overrideWithValue(bookRecords),
      initialReadDailyRecordsProvider.overrideWithValue(dailyRecords),
      initialReplaceRulesProvider.overrideWithValue(replaceRules),
      initialAllBookmarksProvider.overrideWithValue(allBookmarks),
      initialSettingsProvider.overrideWithValue(settings),
      initialHostUserAgentsProvider.overrideWithValue(initialHostUserAgents),
    ],
    child: const LegadoApp(),
  );
}
