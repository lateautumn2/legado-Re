import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:core_storage/core_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:reader_app/app/book_file_storage.dart';
import 'package:reader_app/app/local_book_importer.dart';
import 'package:reader_app/app/providers.dart';

void main() {
  late Directory root;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('reading-re-books-');
  });
  tearDown(() => root.delete(recursive: true));

  test(
    'stores imported originals in the configured directory and retains old books',
    () async {
      final original = File(p.join(root.path, '暮色.txt'));
      final content = Uint8List.fromList(utf8.encode('第一章 暮色\n这是本地测试正文。'));
      await original.writeAsBytes(content);
      final books = InMemoryBookRepository();
      final chapters = InMemoryChapterRepository();
      LocalBookImporter importer(BookFileStorage storage) => LocalBookImporter(
        bookRepository: books,
        chapterRepository: chapters,
        storage: storage,
      );
      final initial = await importer(
        BookFileStorage(documentsDirectory: () async => root),
      ).importBytes(content, fileName: '暮色.txt');
      expect(p.dirname(initial.filePath!), p.join(root.path, 'books'));

      final folder = await Directory(p.join(root.path, '自选目录')).create();
      final custom = BookFileStorage(
        customPath: await BookFileStorage.validateSelection(folder.path),
      );
      final second = await importer(
        custom,
      ).importBytes(content, fileName: '晨光.txt');
      expect(p.dirname(second.filePath!), (await custom.directory()).path);
      expect(p.basename(second.filePath!), startsWith('晨光-'));
      expect(await File(second.filePath!).readAsBytes(), content);
      expect(await File(initial.filePath!).readAsBytes(), content);
      expect(await original.readAsBytes(), content);
      expect(await books.listBooks(), hasLength(2));
    },
  );

  test(
    'directory choice persists independently of restorable app settings',
    () async {
      final db = LegadoDatabase.openInMemory();
      addTearDown(db.dispose);
      final first = ProviderContainer(
        overrides: [databaseProvider.overrideWithValue(db)],
      );
      addTearDown(first.dispose);
      first
          .read(bookFileDirectoryProvider.notifier)
          .selectValidatedDirectory(root.path);
      final second = ProviderContainer(
        overrides: [databaseProvider.overrideWithValue(db)],
      );
      addTearDown(second.dispose);
      expect(second.read(bookFileStorageProvider).customPath, root.path);
      await SqliteSettingsRepository(
        db,
      ).save(await SqliteSettingsRepository(db).load());
      expect(second.read(bookFileDirectoryProvider), root.path);
      second
          .read(bookFileDirectoryProvider.notifier)
          .selectValidatedDirectory(null);
      final third = ProviderContainer(
        overrides: [databaseProvider.overrideWithValue(db)],
      );
      addTearDown(third.dispose);
      expect(third.read(bookFileDirectoryProvider), isNull);
      third.read(bookFileDirectoryProvider.notifier).useDefaultDirectory();
      final restarted = ProviderContainer(
        overrides: [databaseProvider.overrideWithValue(db)],
      );
      addTearDown(restarted.dispose);
      expect(restarted.read(bookFileDirectoryProvider), isNotNull);
      expect(restarted.read(bookFileStorageProvider).customPath, isNull);
    },
  );

  test(
    'failed download removes staging and does not overwrite an existing book',
    () async {
      final storage = BookFileStorage(customPath: root.path);
      final good = await storage.save(
        name: '完整.txt',
        id: 'txt-1',
        bytes: const [1, 2],
      );
      final error = StateError('chapter request failed');
      Stream<List<int>> failing() async* {
        yield const [9];
        throw error;
      }

      await expectLater(
        storage.saveStream(name: '完整.txt', id: 'txt-1', chunks: failing()),
        throwsA(same(error)),
      );
      expect(await good.readAsBytes(), const [1, 2]);
      expect(await root.list().toList(), hasLength(1));
    },
  );

  test(
    'unavailable chosen directories fail without falling back silently',
    () async {
      final missing = p.join(root.path, 'removed');
      await expectLater(
        BookFileStorage.validateSelection(missing),
        throwsA(isA<FileSystemException>()),
      );
      await expectLater(
        BookFileStorage(
          customPath: missing,
        ).save(name: '书.txt', id: 'txt-1', bytes: const [1]),
        throwsA(isA<FileSystemException>()),
      );
      expect(await Directory(missing).exists(), isFalse);
    },
  );
}
