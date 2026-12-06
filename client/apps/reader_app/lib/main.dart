import 'package:core_storage/core_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:reader_app/app/legado_app.dart';
import 'package:reader_app/app/providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final docsDir = await getApplicationDocumentsDirectory();
  final dbPath = p.join(docsDir.path, 'legado_v4.db');
  final database = LegadoDatabase.openFile(dbPath);

  final bookRepo = SqliteBookRepository(database);
  final chapterRepo = SqliteChapterRepository(database);
  final bookmarkRepo = SqliteBookmarkRepository(database);
  final sourceRepo = SqliteBookSourceRepository(database);
  final settingsRepo = SqliteSettingsRepository(database);

  var books = await bookRepo.listBooks();
  if (books.isEmpty) {
    for (final book in InMemoryBookRepository.defaultSeedBooks) {
      await bookRepo.upsertBook(book);
      final chapters = InMemoryChapterRepository.defaultSeedChapters[book.id];
      if (chapters != null && chapters.isNotEmpty) {
        await chapterRepo.replaceChapters(book.id, chapters);
      }
    }
    books = await bookRepo.listBooks();
  }

  var sources = await sourceRepo.listSources();
  if (sources.isEmpty) {
    for (final source in InMemoryBookSourceRepository.defaultSeedSources) {
      await sourceRepo.upsertSource(source);
    }
    sources = await sourceRepo.listSources();
  }

  final settings = await settingsRepo.load();

  runApp(
    ProviderScope(
      overrides: [
        bookRepositoryProvider.overrideWithValue(bookRepo),
        chapterRepositoryProvider.overrideWithValue(chapterRepo),
        bookmarkRepositoryProvider.overrideWithValue(bookmarkRepo),
        bookSourceRepositoryProvider.overrideWithValue(sourceRepo),
        settingsRepositoryProvider.overrideWithValue(settingsRepo),
        initialBooksProvider.overrideWithValue(books),
        initialSourcesProvider.overrideWithValue(sources),
        initialSettingsProvider.overrideWithValue(settings),
      ],
      child: const LegadoApp(),
    ),
  );
}
