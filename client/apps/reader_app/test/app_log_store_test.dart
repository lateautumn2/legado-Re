import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:reader_app/app/app_log_screens.dart';
import 'package:reader_app/app/app_log_store.dart';

void main() {
  test('AppLogStore uses timestamped errorlog.txt files and daily runtime rotation', () async {
    final tmp = Directory.systemTemp.createTempSync('legado_log_test_');
    addTearDown(() {
      if (tmp.existsSync()) tmp.deleteSync(recursive: true);
    });

    var clock = DateTime(2026, 12, 23, 21, 18, 5);
    final store = AppLogStore(
      maxRuntimeEntries: 100,
      maxErrorFileBytes: 4096,
      logsDirectory: tmp,
      now: () => clock,
    );

    expect(await store.listErrorLogs(), isEmpty);

    store.event('打开书籍《三体》');
    clock = DateTime(2026, 12, 23, 21, 19, 12);
    store.event('关闭书籍《三体》');
    clock = DateTime(2026, 12, 23, 21, 20, 0);
    store.error('Crash', 'authorization: Bearer tok123');
    await store.flush();

    expect(store.entries.length, 3);
    final todayText = store.formatRuntimeText();
    expect(todayText, contains('[21:18:05] 打开书籍《三体》'));
    expect(todayText, contains('[21:19:12] 关闭书籍《三体》'));
    expect(
      todayText.indexOf('打开书籍《三体》'),
      lessThan(todayText.indexOf('关闭书籍《三体》')),
    );
    expect(todayText, isNot(contains('tok123')));
    expect(
      AppLogStore.sanitize('cf_clearance=abc123&x=1'),
      'cf_clearance=[redacted]&x=1',
    );

    final day1File = File(p.join(tmp.path, 'runtime_log_2026-12-23.txt'));
    expect(day1File.existsSync(), isTrue);

    final errorFiles = await store.listErrorLogs();
    expect(errorFiles.length, 1);
    expect(errorFiles.single.name, '20261223212000errorlog.txt');
    expect(
      await store.readErrorLogFile(errorFiles.single.path),
      contains('authorization: [redacted]'),
    );

    // Next day: runtime log clears automatically and removes yesterday's file.
    clock = DateTime(2026, 12, 24, 0, 1, 0);
    expect(store.entries, isEmpty);
    store.event('启动应用');
    await store.flush();
    expect(day1File.existsSync(), isFalse);
    expect(
      File(p.join(tmp.path, 'runtime_log_2026-12-24.txt')).existsSync(),
      isTrue,
    );

    // Deleting error file clears list; next error creates a new timestamped file.
    expect(await store.deleteErrorLogFile(errorFiles.single.path), isTrue);
    expect(await store.listErrorLogs(), isEmpty);

    clock = DateTime(2026, 12, 24, 0, 5, 30);
    store.error('Crash', 'second failure');
    await store.flush();
    final nextFiles = await store.listErrorLogs();
    expect(nextFiles.single.name, '20261224000530errorlog.txt');

    store.clearRuntime();
    await store.flush();
    expect(store.entries, isEmpty);
  });

  test('AppLogStore drops stale async runtime load after clearRuntime and rotates error file across midnight', () async {
    final docsDir = Directory.systemTemp.createTempSync('legado_log_race_');
    final logsDir = Directory(p.join(docsDir.path, 'logs'))..createSync();
    addTearDown(() {
      if (docsDir.existsSync()) docsDir.deleteSync(recursive: true);
    });

    final seedFile = File(p.join(logsDir.path, 'runtime_log_2026-12-23.txt'));
    seedFile.writeAsStringSync('[09:00:00] 旧启动记录\n');

    var clock = DateTime(2026, 12, 23, 23, 59, 50);
    final store = AppLogStore(now: () => clock);

    // Kick off async load via configureDirectory and immediately clear before
    // the file read completes.
    store.configureDirectory(docsDir);
    store.clearRuntime();
    store.error('Day1', 'first day error');
    await Future<void>.delayed(const Duration(milliseconds: 80));
    await store.flush();

    expect(
      store.formatRuntimeText(),
      isNot(contains('旧启动记录')),
    );

    // Crossing midnight starts a new timestamped error log file.
    clock = DateTime(2026, 12, 24, 0, 0, 15);
    store.error('Day2', 'second day error');
    await store.flush();

    final files = await store.listErrorLogs();
    expect(
      files.map((f) => f.name).toList(),
      <String>['20261224000015errorlog.txt', '20261223235950errorlog.txt'],
    );
  });

  testWidgets('showAppRuntimeLogSheet places icon actions next to close and clears in one tap', (tester) async {
    final store = AppLogStore(now: () => DateTime(2026, 12, 23, 21, 18, 0));
    store.event('打开书籍《夜读》');
    store.event('清除图片磁盘缓存');

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showAppRuntimeLogSheet(context, store: store),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('运行日志'), findsOneWidget);
    expect(find.byKey(const ValueKey('runtime-log-copy-all')), findsOneWidget);
    expect(find.byKey(const ValueKey('runtime-log-clear-all')), findsOneWidget);
    expect(
      find.textContaining('[21:18:00] 打开书籍《夜读》\n[21:18:00] 清除图片磁盘缓存'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('runtime-log-clear-all')));
    await tester.pumpAndSettle();
    expect(find.text('暂无运行日志'), findsOneWidget);
    expect(store.entries, isEmpty);
  });

  testWidgets('ErrorLogScreen is empty with no placeholder and supports expand, export, delete', (tester) async {
    final tmp = Directory.systemTemp.createTempSync('legado_err_ui_test_');
    addTearDown(() {
      if (tmp.existsSync()) tmp.deleteSync(recursive: true);
    });
    final store = AppLogStore(
      logsDirectory: tmp,
      now: () => DateTime(2026, 12, 23, 23, 1, 50),
    );

    Future<void> waitLoaded() async {
      for (var i = 0; i < 30; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump();
        if (find.byType(CircularProgressIndicator).evaluate().isEmpty) {
          break;
        }
      }
      await tester.pumpAndSettle();
    }

    // Empty state: no placeholder card, no error_log.txt text.
    await tester.pumpWidget(MaterialApp(home: ErrorLogScreen(store: store)));
    await waitLoaded();
    expect(find.text('error_log.txt'), findsNothing);
    expect(find.text('当前没有错误日志文件'), findsNothing);

    // Populate one timestamped error log file.
    await tester.runAsync(() async {
      store.error('Crash', 'sample fatal error');
      await store.flush();
    });
    String? exportedPath;
    await tester.pumpWidget(
      MaterialApp(
        key: const ValueKey('populated'),
        home: ErrorLogScreen(
          store: store,
          onExportFile: (path) async {
            exportedPath = path;
            return '已导出错误日志';
          },
        ),
      ),
    );
    await waitLoaded();

    const expectedName = '20261223230150errorlog.txt';
    expect(find.text(expectedName), findsOneWidget);

    await tester.tap(find.text(expectedName));
    for (var i = 0; i < 30; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
      if (find.textContaining('sample fatal error').evaluate().isNotEmpty) {
        break;
      }
    }
    expect(find.textContaining('sample fatal error'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('error-log-export-$expectedName')));
    await tester.pumpAndSettle();
    expect(exportedPath, isNotNull);
    expect(exportedPath, endsWith(expectedName));

    await tester.tap(find.byKey(const ValueKey('error-log-delete-$expectedName')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('删除'),
      ),
    );
    for (var i = 0; i < 30; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
      if (find.text(expectedName).evaluate().isEmpty &&
          find.byType(CircularProgressIndicator).evaluate().isEmpty) {
        break;
      }
    }
    await tester.pumpAndSettle();
    expect(find.text(expectedName), findsNothing);
    expect(await tester.runAsync(() => store.listErrorLogs()), isEmpty);
  });
}
