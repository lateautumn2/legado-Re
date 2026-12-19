import 'package:core_domain/core_domain.dart';
import 'package:core_storage/core_storage.dart';
import 'package:design_system/design_system.dart';
import 'package:feature_reader/feature_reader.dart';
import 'package:feature_settings/feature_settings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reader_app/app/book_file_storage.dart';
import 'package:reader_app/app/legado_app.dart';
import 'package:reader_app/app/local_book_importer.dart';
import 'package:reader_app/app/providers.dart';

const _novel = Book(
  id: 'library-novel',
  title: '书架测试小说',
  author: '作者',
  mediaType: BookMediaType.text,
  isLocal: true,
  lastReadAtEpochMs: 100,
);
const _video = Book(
  id: 'library-video',
  title: '书架测试视频',
  author: '作者',
  mediaType: BookMediaType.video,
  lastReadAtEpochMs: 200,
);

class _ImportPickerSpy extends LocalBookImporter {
  _ImportPickerSpy()
    : super(
        bookRepository: InMemoryBookRepository(),
        chapterRepository: InMemoryChapterRepository(),
      );

  int calls = 0;

  @override
  Future<({List<Book> imported, List<String> errors})> pickAndImportMultiple({
    Future<void> Function(int count)? onSelected,
  }) async {
    calls++;
    return (imported: const <Book>[], errors: const <String>[]);
  }
}

void main() {
  test('reading options round-trip without changing unrelated settings', () {
    const first = AppSettings(bookshelfSort: BookshelfSort.titleAsc);
    final settings = first.copyWith(
      libraryReading: first.libraryReading
          .withMedia(LibraryMediaType.video, false)
          .copyWith(resumeOnLaunch: true, openAnimation: false),
    );
    expect(AppSettings.fromJson(settings.toJson()), settings);
    expect(settings.libraryReading.showsBook(BookMediaType.epub), isTrue);
    expect(settings.libraryReading.showsBook(BookMediaType.video), isFalse);
    expect(settings.bookshelfSort, BookshelfSort.titleAsc);
  });

  void setViewport(WidgetTester tester) {
    tester.view.physicalSize = const Size(420, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  testWidgets('未选择自定义目录也可以直接导入本地书籍', (tester) async {
    setViewport(tester);
    final importer = _ImportPickerSpy();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [localBookImporterProvider.overrideWithValue(importer)],
        child: const LegadoApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('添加本地书籍'));
    await tester.pumpAndSettle();
    expect(importer.calls, 1);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('阅读设置即时改变书架排序选项和可见类型', (tester) async {
    setViewport(tester);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          initialBooksProvider.overrideWithValue(const [_novel, _video]),
          bookFileStorageProvider.overrideWithValue(
            BookFileStorage(customPath: '测试书库目录'),
          ),
          bookFileStoragePathProvider.overrideWith((ref) async => '测试书库目录'),
          initialSettingsProvider.overrideWithValue(
            const AppSettings(enableReplaceRules: false),
          ),
        ],
        child: const LegadoApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(_video.title), findsWidgets);
    await tester.tap(find.text('设置'));
    await tester.pumpAndSettle();
    expect(find.text('其他设置'), findsNothing);
    final entry = find.text('阅读设置');
    await tester.drag(find.byType(ListView).first, const Offset(0, -460));
    await tester.pumpAndSettle();
    expect(entry.hitTestable(), findsOneWidget);
    await tester.tap(entry);
    await tester.pumpAndSettle();

    final storage = find.text('书籍存储目录');
    await tester.ensureVisible(storage);
    expect(find.text('测试书库目录'), findsOneWidget);
    await tester.tap(storage);
    await tester.pumpAndSettle();
    expect(find.text('选择存储目录'), findsOneWidget);
    expect(find.text('复制当前路径'), findsOneWidget);
    expect(find.text('恢复默认目录'), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    final purificationSwitch = find.descendant(
      of: find.widgetWithText(MinimalSettingRow, '启用正文替换净化规则'),
      matching: find.byType(Switch),
    );
    expect(tester.widget<Switch>(purificationSwitch).value, isFalse);
    await tester.tap(purificationSwitch);
    await tester.pumpAndSettle();

    await tester.drag(find.byType(ListView).first, const Offset(0, 320));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('书架排序'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('书架排序'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('书名升序'));
    await tester.pumpAndSettle();

    final ttsCacheIncrease = find.descendant(
      of: find.widgetWithText(MinimalSettingRow, '朗读缓存'),
      matching: find.text('+1'),
    );
    await tester.ensureVisible(ttsCacheIncrease);
    expect(find.text('提前缓存后续 15 段（默认 15 段）'), findsOneWidget);
    await tester.tap(ttsCacheIncrease);
    await tester.pumpAndSettle();
    expect(find.text('提前缓存后续 16 段（默认 15 段）'), findsOneWidget);

    final backgroundPlaySwitch = find.descendant(
      of: find.widgetWithText(MinimalSettingRow, '后台播放'),
      matching: find.byType(Switch),
    );
    await tester.ensureVisible(backgroundPlaySwitch);
    expect(tester.widget<Switch>(backgroundPlaySwitch).value, isTrue);
    await tester.tap(backgroundPlaySwitch);
    await tester.pumpAndSettle();

    final mixPlaySwitch = find.descendant(
      of: find.widgetWithText(MinimalSettingRow, '同时播放'),
      matching: find.byType(Switch),
    );
    await tester.ensureVisible(mixPlaySwitch);
    expect(tester.widget<Switch>(mixPlaySwitch).value, isFalse);
    await tester.tap(mixPlaySwitch);
    await tester.pumpAndSettle();

    final videoSwitch = find.descendant(
      of: find.widgetWithText(MinimalSettingRow, '视频'),
      matching: find.byType(Switch),
    );
    await tester.ensureVisible(videoSwitch);
    await tester.tap(videoSwitch);
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(LibraryReadingSettingsScreen)),
    );
    expect(
      container.read(appSettingsProvider).bookshelfSort,
      BookshelfSort.titleAsc,
    );
    expect(container.read(appSettingsProvider).enableReplaceRules, isTrue);
    expect(container.read(appSettingsProvider).tts.cacheSegments, 16);
    expect(container.read(appSettingsProvider).tts.backgroundPlay, isFalse);
    expect(container.read(appSettingsProvider).tts.allowSimultaneousPlay, isTrue);
    expect(container.read(booksProvider), hasLength(2));

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('书架'));
    await tester.pumpAndSettle();
    expect(find.text(_novel.title), findsWidgets);
    expect(find.text(_video.title), findsNothing);
  });

  testWidgets('冷启动恢复上次可见书籍且可禁用开书动画', (tester) async {
    setViewport(tester);
    final chapters = InMemoryChapterRepository(
      initialChapters: {
        _novel.id: const [
          BookChapter(
            id: 'library-chapter',
            bookId: 'library-novel',
            index: 0,
            title: '继续阅读章节',
            url: '',
            content: '验证继续阅读的正文。',
          ),
        ],
      },
    );
    const defaults = LibraryReadingSettings();
    final preferences = defaults
        .withMedia(LibraryMediaType.video, false)
        .copyWith(resumeOnLaunch: true, openAnimation: false);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          initialSettingsProvider.overrideWithValue(
            AppSettings(libraryReading: preferences),
          ),
          initialBooksProvider.overrideWithValue(const [_novel, _video]),
          bookFileStorageProvider.overrideWithValue(
            BookFileStorage(customPath: '测试书库目录'),
          ),
          bookFileStoragePathProvider.overrideWith((ref) async => '测试书库目录'),
          chapterRepositoryProvider.overrideWithValue(chapters),
        ],
        child: const LegadoApp(),
      ),
    );
    await tester.pumpAndSettle();
    final reader = find.byType(ReaderScreen);
    expect(tester.widget<ReaderScreen>(reader).book.id, _novel.id);
    final page = ModalRoute.of(tester.element(reader));
    expect(page?.transitionDuration, Duration.zero);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(reader, findsNothing);
  });
}
