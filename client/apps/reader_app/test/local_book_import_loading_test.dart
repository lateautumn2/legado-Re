import 'dart:async';

import 'package:core_domain/core_domain.dart';
import 'package:core_storage/core_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reader_app/app/legado_app.dart';
import 'package:reader_app/app/local_book_importer.dart';
import 'package:reader_app/app/providers.dart';

class _ControlledImporter extends LocalBookImporter {
  _ControlledImporter()
    : super(
        bookRepository: InMemoryBookRepository(),
        chapterRepository: InMemoryChapterRepository(),
      );

  final selected = Completer<bool>();
  final finished = Completer<Book>();
  int calls = 0;
  bool processing = false;

  @override
  Future<({List<Book> imported, List<String> errors})> pickAndImportMultiple({
    Future<void> Function(int count)? onSelected,
  }) async {
    calls++;
    if (!await selected.future) {
      return (imported: const <Book>[], errors: const <String>[]);
    }
    await onSelected?.call(1);
    processing = true;
    final book = await finished.future;
    return (imported: <Book>[book], errors: const <String>[]);
  }
}

void main() {
  const loadingText = '正在导入书籍…';
  const addText = '添加本地书籍';

  Future<_ControlledImporter> openShelf(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final importer = _ControlledImporter();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [localBookImporterProvider.overrideWithValue(importer)],
        child: const LegadoApp(),
      ),
    );
    await tester.pumpAndSettle();
    return importer;
  }

  testWidgets('waits for selection, displays loading, and clears on failure', (
    tester,
  ) async {
    final importer = await openShelf(tester);
    await tester.tap(find.text(addText));
    await tester.pump();
    expect(find.text(loadingText), findsNothing);
    expect(importer.processing, isFalse);
    await tester.tap(find.text(addText));
    expect(importer.calls, 1);

    importer.selected.complete(true);
    await tester.pump();
    expect(find.text(loadingText), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(importer.processing, isTrue);
    expect(find.text(addText).hitTestable(), findsNothing);

    importer.finished.completeError(StateError('文件读取失败'));
    await tester.pumpAndSettle();
    expect(find.text(loadingText), findsNothing);
    expect(find.textContaining('导入失败'), findsOneWidget);
    expect(find.text(addText).hitTestable(), findsOneWidget);
  });

  testWidgets('cancelling file selection never shows a loading overlay', (
    tester,
  ) async {
    final importer = await openShelf(tester);
    await tester.tap(find.text(addText));
    await tester.pump();
    importer.selected.complete(false);
    await tester.pumpAndSettle();
    expect(importer.calls, 1);
    expect(importer.processing, isFalse);
    expect(find.text(loadingText), findsNothing);
    expect(find.textContaining('导入失败'), findsNothing);
  });

  testWidgets('completed import closes loading and opens the imported book', (
    tester,
  ) async {
    final importer = await openShelf(tester);
    await tester.tap(find.text(addText));
    importer.selected.complete(true);
    await tester.pump();
    expect(find.text(loadingText), findsOneWidget);

    importer.finished.complete(
      const Book(
        id: 'test-import',
        title: '测试导入',
        author: '作者',
        mediaType: BookMediaType.text,
        isLocal: true,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(loadingText), findsNothing);
    expect(find.textContaining('已导入《测试导入》'), findsOneWidget);
    expect(find.text(addText), findsNothing);
  });
}
