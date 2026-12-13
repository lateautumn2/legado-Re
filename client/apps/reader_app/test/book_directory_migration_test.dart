import 'dart:async';
import 'dart:io';

import 'package:core_domain/core_domain.dart';
import 'package:core_storage/core_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:reader_app/app/book_directory_migration.dart';
import 'package:reader_app/app/book_file_storage.dart';
import 'package:reader_app/app/providers.dart';

void main() {
  late Directory root;
  late Directory old;
  late Directory next;
  const downloadName = '连载-download-0123456789abcdefabcdef01.txt';

  setUp(() async {
    root = await Directory.systemTemp.createTemp('reading-re-move-');
    old = await Directory(p.join(root.path, '旧书库')).create();
    next = await Directory(p.join(root.path, '新书库')).create();
  });
  tearDown(() => root.delete(recursive: true));

  test(
    'moves managed books/downloads and commits path changes to SQLite',
    () async {
      final novel = await File(
        p.join(old.path, '原书.epub'),
      ).writeAsString('epub data');
      final download = await File(
        p.join(old.path, downloadName),
      ).writeAsString('TXT data');
      final unrelated = await File(
        p.join(old.path, '我的文档.txt'),
      ).writeAsString('keep me');
      final conflicting = await File(
        p.join(next.path, '原书.epub'),
      ).writeAsString('already here');
      final db = LegadoDatabase.openInMemory();
      addTearDown(db.dispose);
      final repository = SqliteBookRepository(db);
      final book = Book(
        id: 'demo',
        title: '原书',
        author: '作者',
        mediaType: BookMediaType.epub,
        filePath: novel.path,
        originUrl: novel.path,
        isLocal: true,
        progress: 0.75,
        currentChapterIndex: 3,
      );
      await repository.upsertBook(book);

      final scope = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          bookRepositoryProvider.overrideWithValue(repository),
          initialBooksProvider.overrideWithValue([book]),
        ],
      );
      addTearDown(scope.dispose);
      final setting = scope.read(bookFileDirectoryProvider.notifier);
      setting.selectValidatedDirectory(old.path);
      final summary = await setting.moveTo(next.path);
      expect(summary, (moved: 2, oldCopiesKept: 0));

      final persisted = (await repository.getBookById('demo'))!;
      final movedPath = persisted.filePath!;
      expect(p.dirname(movedPath), await next.resolveSymbolicLinks());
      expect(p.basename(movedPath), '原书 (2).epub');
      expect(persisted.originUrl, movedPath);
      expect(persisted.progress, 0.75);
      expect(persisted.currentChapterIndex, 3);
      expect(scope.read(booksProvider).single.filePath, movedPath);
      expect(await File(movedPath).readAsString(), 'epub data');
      expect(
        await File(p.join(next.path, downloadName)).readAsString(),
        'TXT data',
      );
      expect(await conflicting.readAsString(), 'already here');
      expect(await unrelated.readAsString(), 'keep me');
      expect(await novel.exists(), isFalse);
      expect(await download.exists(), isFalse);

      final restarted = ProviderContainer(
        overrides: [databaseProvider.overrideWithValue(db)],
      );
      addTearDown(restarted.dispose);
      expect(
        restarted.read(bookFileDirectoryProvider),
        await next.resolveSymbolicLinks(),
      );
    },
  );

  test(
    'SQLite update failure keeps original files, book paths and directory',
    () async {
      final original = await File(
        p.join(old.path, '小说.txt'),
      ).writeAsString('old data');
      final db = LegadoDatabase.openInMemory();
      addTearDown(db.dispose);
      final repository = SqliteBookRepository(db);
      await repository.upsertBook(
        Book(
          id: 'novel',
          title: '小说',
          author: '',
          mediaType: BookMediaType.text,
          isLocal: true,
          filePath: original.path,
          originUrl: original.path,
        ),
      );
      final scope = ProviderContainer(
        overrides: [databaseProvider.overrideWithValue(db)],
      );
      addTearDown(scope.dispose);
      final setting = scope.read(bookFileDirectoryProvider.notifier);
      setting.selectValidatedDirectory(old.path);
      db.raw.execute("""
      CREATE TRIGGER reject_directory_update
      BEFORE UPDATE ON app_kv
      WHEN OLD.key = 'book_file_directory'
      BEGIN SELECT RAISE(ABORT, 'test transaction failure'); END;
    """);

      await expectLater(
        setting.moveTo(next.path),
        throwsA(
          predicate(
            (error) => error.toString().contains('test transaction failure'),
          ),
        ),
      );
      expect((await repository.getBookById('novel'))!.filePath, original.path);
      expect(scope.read(bookFileDirectoryProvider), old.path);
      expect(await original.readAsString(), 'old data');
      expect(await next.list().toList(), isEmpty);
    },
  );

  test('does not migrate during a download or import', () async {
    final migration = BookDirectoryMigration();
    final running = Completer<void>();
    final job = migration.withFiles(() => running.future);
    await expectLater(
      migration.move(
        previous: BookFileStorage(customPath: old.path),
        selectedPath: next.path,
        localBookPaths: () => const [],
        commit: (_, _) =>
            fail('must not commit while another operation is active'),
      ),
      throwsA(isA<BookDirectoryMigrationException>()),
    );
    running.complete();
    await job;
  });
}
