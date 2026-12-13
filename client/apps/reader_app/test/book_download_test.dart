import 'dart:async';
import 'dart:io';

import 'package:book_parser/book_parser.dart';
import 'package:core_domain/core_domain.dart';
import 'package:core_network/core_network.dart';
import 'package:core_storage/core_storage.dart';
import 'package:feature_bookshelf/feature_bookshelf.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reader_app/app/book_download.dart';
import 'package:reader_app/app/book_file_storage.dart';
import 'package:reader_app/app/legado_app.dart';
import 'package:reader_app/app/online_book_service.dart';
import 'package:reader_app/app/providers.dart';
import 'package:reader_app/app/router.dart';
import 'package:rule_engine/rule_engine.dart';

const _url = 'https://download-fixture.example';
const _book = Book(
  id: 'novel',
  title: '街灯',
  author: '测试作者',
  mediaType: BookMediaType.text,
  sourceUrl: _url,
  originUrl: _url,
  bookUrl: '$_url/novel',
  tocUrl: '$_url/toc',
);
const _one = BookChapter(
  id: 'c1',
  bookId: 'novel',
  index: 0,
  title: '序幕',
  url: '$_url/chapter/one',
);
const _volume = BookChapter(
  id: 'volume',
  bookId: 'novel',
  index: 1,
  title: '第一卷',
  url: '',
  isVolume: true,
);
const _two = BookChapter(
  id: 'c2',
  bookId: 'novel',
  index: 2,
  title: '远行',
  url: '$_url/chapter/two',
);

class _Fixture implements HttpClientPort {
  final calls = <String>[];

  @override
  Future<NetworkResponse> send(NetworkRequest request) async {
    final path = Uri.parse(request.url).path;
    calls.add(path);
    final body = switch (path) {
      '/toc' =>
        '<ul id="chapters"><li><a href="/chapter/one">序幕</a></li><li><a href="/chapter/two">远行</a></li></ul>',
      '/chapter/one' => '<article>第一章的测试正文。</article>',
      '/chapter/two' => '<article>第二章的测试正文。</article>',
      _ => throw StateError('Unexpected request: $path'),
    };
    return NetworkResponse(statusCode: 200, finalUrl: request.url, body: body);
  }
}

void main() {
  late Directory root;
  late BookFileStorage storage;
  late BookDownloadService downloads;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('book-download-test-');
    storage = BookFileStorage(customPath: root.path);
    downloads = BookDownloadService();
  });
  tearDown(() async => root.delete(recursive: true));

  test('下载在线小说到所选目录，TXT 无网络也能按章解析且不加入书架', () async {
    final repo = InMemoryBookRepository();
    final fixture = _Fixture();
    final online = OnlineBookService(
      bookRepo: repo,
      chapterRepo: InMemoryChapterRepository(),
      sourceRepo: InMemoryBookSourceRepository(
        initialSources: const [
          BookSource(
            url: _url,
            name: '真实解析测试规则',
            ruleToc: BookTocRule(
              chapterList: '#chapters li a',
              chapterName: 'text',
              chapterUrl: 'href',
            ),
            ruleContent: BookContentRule(content: 'article@text'),
          ),
        ],
      ),
      replaceRuleRepo: InMemoryReplaceRuleRepository(),
      router: SourceExecutorRouter(
        localExecutor: LocalRuleExecutor(httpClient: fixture),
      ),
    );
    final progress = <BookDownloadProgress>[];
    final file = await downloads.download(
      book: _book,
      storage: storage,
      loadChapters: () =>
          online.loadCatalogForDownload(_book, isCancelled: () => false),
      loadContent: (chapter) => online.loadChapterForDownload(
        _book,
        chapter,
        isCancelled: () => false,
      ),
      onProgress: progress.add,
      isCancelled: () => false,
    );
    expect(fixture.calls, ['/toc', '/chapter/one', '/chapter/two']);
    expect(await repo.listBooks(), isEmpty);
    expect(file.parent.path, root.path);
    expect(progress, [
      (completed: 0, total: 2),
      (completed: 1, total: 2),
      (completed: 2, total: 2),
    ]);
    final parsed = await const TxtBookParser().parse(file.path);
    expect(
      parsed.chapters.map((chapter) => chapter.title),
      containsAllInOrder(['第1章 序幕', '第2章 远行']),
    );
    expect(
      parsed.chapters.map((chapter) => chapter.content).join(),
      contains('第二章的测试正文。'),
    );
  });

  test('章节按顺序下载，跳过卷标；失败不覆盖已有下载', () async {
    final requested = <String>[];
    Future<File> run({bool fail = false}) => downloads.download(
      book: _book,
      storage: storage,
      loadChapters: () async => [_two, _volume, _one],
      loadContent: (chapter) async {
        requested.add(chapter.id);
        if (fail && chapter == _two) return '  ';
        return fail ? '失败时的临时正文' : '原正文：${chapter.title}';
      },
      onProgress: (_) {},
      isCancelled: () => false,
    );
    final file = await run();
    final original = await file.readAsBytes();
    expect(requested, ['c1', 'c2']);
    await expectLater(run(fail: true), throwsA(isA<BookDownloadException>()));
    expect(await file.readAsBytes(), original);
    expect(await root.list().length, 1);
  });

  test('重复下载被拦截，取消后不留下半成品', () async {
    final loading = Completer<void>();
    final body = Completer<String>();
    var cancelled = false;
    Future<File> run() => downloads.download(
      book: _book,
      storage: storage,
      loadChapters: () async => [_one],
      loadContent: (chapter) {
        loading.complete();
        return body.future;
      },
      onProgress: (_) {},
      isCancelled: () => cancelled,
    );
    final first = run();
    final failure = expectLater(first, throwsA(isA<BookDownloadCancelled>()));
    await loading.future;
    await expectLater(run(), throwsA(isA<BookDownloadException>()));
    cancelled = true;
    body.complete('不应写入成最终文件');
    await failure;
    expect(await root.list().isEmpty, isTrue);
  });

  for (final (useDefault, wholeBook) in [
    (false, false),
    (true, false),
    (false, true),
  ]) {
    final name = wholeBook
        ? '书架长按仅提供全文下载，完整目录写入单个 TXT'
        : useDefault
        ? '详情页分章下载前建议公共目录，并允许继续'
        : '详情页勾选指定章节并下载离线文件';
    testWidgets(name, (tester) async {
      tester.view.physicalSize = const Size(420, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final chapters = InMemoryChapterRepository(
        initialChapters: {
          _book.id: [
            _one.copyWith(content: '不应选中的第一章'),
            _volume,
            _two.copyWith(content: '缓存可离线读取的正文。'),
          ],
        },
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            initialBooksProvider.overrideWithValue(const [_book]),
            chapterRepositoryProvider.overrideWithValue(chapters),
            bookFileStorageProvider.overrideWithValue(
              useDefault
                  ? BookFileStorage(documentsDirectory: () async => root)
                  : storage,
            ),
          ],
          child: const LegadoApp(),
        ),
      );
      await tester.pumpAndSettle();
      final router = GoRouter.of(tester.element(find.byType(BookshelfScreen)));
      unawaited(
        router.push<void>(
          '/book-info',
          extra: const BookInfoRouteArgs(initialBook: _book),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('下载书籍'), findsNothing);
      expect(find.text('全文下载'), findsNothing);
      expect(find.text('分章下载'), findsOneWidget);
      final action = find.text('下载所选章节');
      if (wholeBook) {
        router.pop();
        await tester.pumpAndSettle();
        await tester.longPress(find.text(_book.title).first);
        await tester.pumpAndSettle();
        expect(find.text('分章下载'), findsNothing);
        await tester.tap(find.text('全文下载'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text('全文下载'), findsOneWidget);
        expect(find.byType(CheckboxListTile), findsNothing);
      } else {
        await tester.tap(find.text('分章下载'));
        await tester.pumpAndSettle();
        expect(find.text('已选 0 / 2 章'), findsOneWidget);
        expect(
          tester
              .widget<FilledButton>(
                find.ancestor(of: action, matching: find.byType(FilledButton)),
              )
              .onPressed,
          isNull,
        );
        await tester.tap(find.text('全选'));
        await tester.pumpAndSettle();
        expect(find.text('已选 2 / 2 章'), findsOneWidget);
        await tester.tap(find.text('清空'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(CheckboxListTile, _two.title));
        await tester.pumpAndSettle();
        expect(find.text('已选 1 / 2 章'), findsOneWidget);
      }
      final suggestion = find.text('建议使用公共目录');
      if (useDefault) {
        await tester.tap(action);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(suggestion, findsOneWidget);
        await tester.tap(find.text('去设置'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text('书籍存储目录').hitTestable(), findsOneWidget);
        router.pop();
        await tester.pumpAndSettle();
        expect(find.text('已选 1 / 2 章'), findsOneWidget);

        await tester.tap(action);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(suggestion, findsOneWidget);
      }
      if (!wholeBook) {
        await tester.tap(useDefault ? find.text('用默认目录下载') : action);
      }
      final directory = useDefault
          ? Directory('${root.path}${Platform.pathSeparator}books')
          : root;
      File? saved;
      for (var i = 0; i < 120; i++) {
        await tester.pump(const Duration(milliseconds: 20));
        final files = await tester.runAsync<List<File>>(() async {
          await Future<void>.delayed(const Duration(milliseconds: 20));
          if (!await directory.exists()) return <File>[];
          return directory
              .list()
              .where((e) => e is File && e.path.endsWith('.txt'))
              .cast<File>()
              .toList();
        });
        saved = files?.firstOrNull;
        if (saved != null &&
            find.text('已下载：${saved.path}').evaluate().isNotEmpty) {
          break;
        }
      }
      await tester.pumpAndSettle();

      expect(suggestion, findsNothing);
      expect(saved, isNotNull);
      expect(find.text('已下载：${saved!.path}'), findsOneWidget);
      final text = saved.readAsStringSync();
      expect(text, contains('缓存可离线读取的正文。'));
      if (wholeBook) {
        expect(text, contains('不应选中的第一章'));
        expect(text, contains('第2章'));
      } else {
        expect(text, contains('第3章'));
        expect(text, isNot(contains('不应选中的第一章')));
      }
    });
  }

  test('单章、不同选章与整本 TXT 使用独立文件名', () async {
    Future<File> export(List<BookChapter> chapters, {bool subset = false}) =>
        downloads.download(
          book: _book,
          storage: storage,
          loadChapters: () async => chapters,
          loadContent: (chapter) async => '正文：${chapter.title}',
          onProgress: (_) {},
          isCancelled: () => false,
          selectedSubset: subset,
        );
    final complete = await export([_one, _two]);
    final first = await export([_one], subset: true);
    final second = await export([_two], subset: true);
    expect({complete.path, first.path, second.path}, hasLength(3));
    expect(await complete.readAsString(), contains(_two.title));
    expect(await first.readAsString(), isNot(contains(_two.title)));
    expect(await second.readAsString(), contains('第3章 ${_two.title}'));
  });
}
