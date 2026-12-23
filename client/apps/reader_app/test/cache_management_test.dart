import 'dart:io';

import 'package:core_domain/core_domain.dart';
import 'package:core_storage/core_storage.dart';
import 'package:feature_settings/feature_settings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:reader_app/app/cache_management.dart';

void main() {
  test('only managed backup files are measured and cleared', () async {
    final parent = Directory.systemTemp.resolveSymbolicLinksSync();
    final directory = Directory(parent).createTempSync('legado_cache_test_');
    final resolved = directory.resolveSymbolicLinksSync();
    expect(p.isWithin(parent, resolved), isTrue);
    expect(p.basename(resolved), startsWith('legado_cache_test_'));
    addTearDown(() => Directory(resolved).deleteSync(recursive: true));

    final backup = Directory(p.join(resolved, 'backups'))..createSync();
    final file = File(p.join(backup.path, 'legado_backup_1765000000000.json'))
      ..writeAsStringSync('backup');
    final unrelated = File(p.join(backup.path, 'notes.json'))
      ..writeAsStringSync('keep');
    final nested = Directory(p.join(backup.path, 'other'))..createSync();
    final nestedFile = File(p.join(nested.path, p.basename(file.path)))
      ..writeAsStringSync('keep');
    final books = Directory(p.join(resolved, 'books'))..createSync();
    final book = File(p.join(books.path, 'local.txt'))
      ..writeAsStringSync('keep');

    final app = AppCacheManagement(
      chapters: InMemoryChapterRepository(),
      documentsDirectory: () async => Directory(resolved),
    );
    expect(await app.inspectBackups(), (count: 1, bytes: 6));
    expect(await app.clearBackups(), (count: 1, bytes: 6));
    expect(file.existsSync(), isFalse);
    expect(unrelated.existsSync(), isTrue);
    expect(nestedFile.existsSync(), isTrue);
    expect(book.existsSync(), isTrue);
    expect(await app.inspectBackups(), (count: 0, bytes: 0));
  });

  test('file picker cleanup only touches its cache subtree', () async {
    final parent = Directory.systemTemp.resolveSymbolicLinksSync();
    final directory = Directory(parent).createTempSync('legado_cache_test_');
    final resolved = directory.resolveSymbolicLinksSync();
    expect(p.isWithin(parent, resolved), isTrue);
    expect(p.basename(resolved), startsWith('legado_cache_test_'));
    addTearDown(() => Directory(resolved).deleteSync(recursive: true));

    final picker = Directory(p.join(resolved, 'file_picker', 'nested'))
      ..createSync(recursive: true);
    final cache = File(p.join(picker.path, 'temporary.txt'))
      ..writeAsStringSync('delete');
    final keep = File(p.join(resolved, 'existing_local_book.txt'))
      ..writeAsStringSync('keep');

    final app = AppCacheManagement(
      chapters: InMemoryChapterRepository(),
      temporaryDirectory: () async => Directory(resolved),
      android: true,
    );
    expect(await app.inspectPickerCache(), (count: 1, bytes: 6));
    expect(await app.clearPickerCache(), (count: 1, bytes: 6));
    expect(cache.existsSync(), isFalse);
    expect(keep.existsSync(), isTrue);
  });

  test(
    'online content is cleared without losing local text or the TOC',
    () async {
      final repo = InMemoryChapterRepository(
        initialChapters: {
          'online': [
            const BookChapter(
              id: 'online:0',
              bookId: 'online',
              index: 0,
              title: 'online',
              url: 'https://fixture.invalid/1',
              content: 'online text',
            ),
          ],
          'local': [
            const BookChapter(
              id: 'local:0',
              bookId: 'local',
              index: 0,
              title: 'local',
              url: 'local://local/0',
              content: 'local text',
            ),
          ],
        },
      );
      final app = AppCacheManagement(chapters: repo);
      final row = app.categories.singleWhere((item) => item.title == '书本缓存');
      expect(await row.measure!(), '1 章');
      expect(await row.clear!(), contains('1 章'));
      expect(await row.measure!(), '0 章');
      expect(await repo.getChapterContent('local', 0), 'local text');
      expect((await repo.listChapters('online')).single.title, 'online');
    },
  );

  test(
    'WebView routes to its resource-only operation without data or auth clearing',
    () async {
      for (final platform in ['android', 'ios', 'windows', 'other']) {
        var calls = 0;
        final app = AppCacheManagement(
          chapters: InMemoryChapterRepository(),
          android: platform == 'android',
          ios: platform == 'ios',
          windows: platform == 'windows',
          clearWebResources: () async {
            calls++;
          },
        );
        final rows = app.categories;
        final webview = rows.singleWhere((row) => row.title == 'WebView 缓存');
        if (platform == 'other') {
          expect(webview.clear, isNull);
          continue;
        }
        await webview.clear!();
        expect(calls, 1);
        expect(rows.singleWhere((row) => row.title == '系统缓存').clear, isNull);
        if (platform != 'android') {
          expect(
            rows.singleWhere((row) => row.title == 'Cache 缓存').clear,
            isNull,
          );
        }
      }
    },
  );

  testWidgets(
    'cache rows are distinct and backup clearing needs confirmation',
    (tester) async {
      tester.view.physicalSize = const Size(480, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var deleted = 0;
      final app = AppCacheManagement(
        chapters: InMemoryChapterRepository(),
        android: false,
        ios: false,
        windows: false,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: CacheManageScreen(
            categories: [
              ...app.categories.take(2),
              CacheCategory(
                title: '数据备份',
                description: '本地导出',
                icon: Icons.backup_outlined,
                confirmClear: '确认删除本地备份',
                measure: () async => '${1 - deleted} 份',
                clear: () async {
                  deleted++;
                  return '备份已删除';
                },
              ),
              ...app.categories.skip(3),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final title in [
        '图片缓存',
        '书本缓存',
        '数据备份',
        '系统缓存',
        'WebView 缓存',
        'Cache 缓存',
      ]) {
        expect(find.text(title), findsOneWidget);
      }
      await tester.tap(find.text('删除备份'));
      await tester.pumpAndSettle();
      expect(deleted, 0);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(deleted, 0);

      await tester.tap(find.text('删除备份'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('删除备份'),
        ),
      );
      await tester.pumpAndSettle();
      expect(deleted, 1);
      expect(find.text('0 份'), findsOneWidget);
      expect(find.text('备份已删除'), findsOneWidget);
    },
  );

  testWidgets(
    'one-tap safe clear never deletes caution backups and shows protected hints',
    (tester) async {
      tester.view.physicalSize = const Size(480, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var safeCleared = 0;
      var backupDeleted = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: CacheManageScreen(
            categories: [
              CacheCategory(
                title: '图片缓存',
                description: '封面与内存',
                icon: Icons.image_outlined,
                group: CacheGroup.safe,
                measureBytes: () async => safeCleared == 0 ? 2048 : 0,
                measure: () async => safeCleared == 0 ? '2.0 KiB' : '0 B',
                clear: () async {
                  safeCleared++;
                  return 'ok';
                },
              ),
              CacheCategory(
                title: '数据备份',
                description: '本地导出',
                icon: Icons.backup_outlined,
                group: CacheGroup.caution,
                confirmClear: '确认删除',
                measure: () async => '1 份',
                clear: () async {
                  backupDeleted++;
                  return 'deleted';
                },
              ),
            ],
            protectedHints: AppCacheManagement.protectedHints,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('可安全释放'), findsOneWidget);
      expect(find.text('2.0 KiB'), findsWidgets);
      expect(find.text('本地书籍与下载文件'), findsOneWidget);
      expect(find.text('Cookie 与登录验证状态'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('cache-clear-all-safe')));
      await tester.pumpAndSettle();

      expect(safeCleared, 1);
      expect(backupDeleted, 0);
      expect(find.text('0 B'), findsWidgets);
      expect(find.text('已安全清理 1 项缓存'), findsOneWidget);
    },
  );
}
