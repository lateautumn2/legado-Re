import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:feature_bookshelf/feature_bookshelf.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _book = Book(
  id: 'book',
  title: '测试书籍',
  author: '作者',
  mediaType: BookMediaType.text,
  isLocal: true,
  lastReadAtEpochMs: 1,
  intro: '测试简介',
);
const _chapters = [
  BookChapter(id: 'c1', bookId: 'book', index: 0, title: '序幕', url: 'one'),
  BookChapter(id: 'c2', bookId: 'book', index: 1, title: '远行', url: 'two'),
];

void main() {
  testWidgets('目录在功能栏，弹层选章；简介始终单独显示', (tester) async {
    int? openedIndex;
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(splashFactory: InkRipple.splashFactory),
        home: BookInfoScreen(
          initialBook: _book,
          initialChapters: _chapters,
          isInBookshelf: false,
          onStartReading: (book, chapters, {chapterIndex}) async {
            openedIndex = chapterIndex;
          },
        ),
      ),
    );

    expect(
      tester.widget<MinimalBookCover>(find.byType(MinimalBookCover)).local,
      isTrue,
    );

    final directory = find.text('目录：第 2 章 · 远行');
    final chapterCount = find.text('共 2 章');
    final progress = find.text('进度：尚未开始阅读');
    final source = find.textContaining('来源:');
    expect(directory, findsOneWidget);
    expect(chapterCount, findsOneWidget);
    expect(progress, findsOneWidget);
    expect(source, findsOneWidget);
    expect(find.textContaining('分组'), findsNothing);
    expect(
      tester.getCenter(directory).dx,
      lessThan(tester.getCenter(chapterCount).dx),
    );
    expect(
      tester.getCenter(directory).dy,
      closeTo(tester.getCenter(chapterCount).dy, 1),
    );
    expect(tester.getTopLeft(progress).dx, tester.getTopLeft(directory).dx);
    expect(
      tester.widget<Text>(progress).style,
      tester.widget<Text>(directory).style,
    );
    expect(
      tester.widget<Text>(progress).style,
      tester.widget<Text>(source).style,
    );
    expect(
      tester.getCenter(chapterCount).dy,
      lessThan(tester.getCenter(progress).dy),
    );
    expect(find.text('测试简介'), findsOneWidget);
    expect(find.text('远行'), findsNothing);

    await tester.tap(directory);
    await tester.pumpAndSettle();
    expect(find.byTooltip('关闭'), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('toc-tab-indicator-align')),
      findsOneWidget,
    );
    expect(find.text('书签'), findsOneWidget);
    expect(find.text('笔记'), findsOneWidget);
    expect(find.text('当前'), findsNothing);
    expect(find.text('定位'), findsNothing);
    await tester.tap(find.text('正序'));
    await tester.pumpAndSettle();
    expect(find.text('倒序'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('远行')).dy,
      lessThan(tester.getTopLeft(find.text('序幕')).dy),
    );
    await tester.tap(find.text('远行'));
    await tester.pumpAndSettle();
    expect(openedIndex, 1);
    expect(find.text('测试简介'), findsOneWidget);
    expect(find.text('远行'), findsNothing);
  });

  testWidgets('目录和进度只清理相同章号，保留原始章节和不同章号', (tester) async {
    const raw = '第253章 番茄 第253章 结束';
    const distinct = '第252章 回顾 第251章';
    int? openedIndex;
    String? rawOpenedTitle;
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(splashFactory: InkRipple.splashFactory),
        home: BookInfoScreen(
          initialBook: _book.copyWith(currentChapterIndex: 1, progress: 0.5),
          initialChapters: [
            _chapters[0].copyWith(title: distinct),
            _chapters[1].copyWith(title: raw),
          ],
          isInBookshelf: true,
          onStartReading: (book, chapters, {chapterIndex}) async {
            openedIndex = chapterIndex;
            rawOpenedTitle = chapters[chapterIndex!].title;
          },
        ),
      ),
    );

    final directory = find.text('目录：第253章 番茄 结束');
    expect(directory, findsOneWidget);
    expect(find.text('进度：第253章 番茄 结束'), findsOneWidget);
    expect(find.textContaining(raw), findsNothing);
    await tester.tap(directory);
    await tester.pumpAndSettle();

    expect(find.text(distinct), findsOneWidget);
    expect(find.text('定位'), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('toc-current-chapter-indicator')),
      findsOneWidget,
    );
    final chapterRow = find.text('第253章 番茄 结束').hitTestable();
    expect(chapterRow, findsOneWidget);
    await tester.tap(chapterRow);
    await tester.pumpAndSettle();

    expect(openedIndex, 1);
    expect(rawOpenedTitle, raw);
  });

  testWidgets('浮动卡片支持加入、移出书架，保存后同步章节进度', (tester) async {
    var added = 0;
    var removed = 0;
    Widget screen({Book? savedBook, bool onShelf = false}) => MaterialApp(
      theme: ThemeData(splashFactory: InkRipple.splashFactory),
      home: BookInfoScreen(
        initialBook: _book,
        initialChapters: _chapters,
        isInBookshelf: onShelf,
        savedBook: savedBook,
        onAddToBookshelf: (book, chapters) async {
          added++;
        },
        onRemoveFromBookshelf: (book) async {
          removed++;
        },
        onStartReading: (book, chapters, {chapterIndex}) async {},
      ),
    );

    await tester.pumpWidget(screen());
    final shelfButton = find.text('放入书架');
    final readButton = find.text('开始阅读');
    final dock = find.ancestor(
      of: shelfButton,
      matching: find.byType(FloatingCard),
    );
    expect(dock, findsOneWidget);
    expect(find.descendant(of: dock, matching: readButton), findsOneWidget);

    await tester.tap(shelfButton);
    await tester.pumpAndSettle();
    expect(added, 1);
    await tester.tap(find.text('移出书架'));
    await tester.pumpAndSettle();
    expect(removed, 1);
    expect(shelfButton, findsOneWidget);

    await tester.pumpWidget(
      screen(
        onShelf: true,
        savedBook: _book.copyWith(currentChapterTitle: '序幕', readTimeMs: 1),
      ),
    );
    expect(find.text('进度：第 1 章 · 序幕'), findsOneWidget);
    expect(find.text('继续阅读'), findsOneWidget);

    await tester.pumpWidget(
      screen(
        onShelf: true,
        savedBook: _book.copyWith(
          currentChapterIndex: 1,
          currentChapterTitle: '远行',
          progress: 0.5,
        ),
      ),
    );
    expect(find.text('进度：第 2 章 · 远行'), findsOneWidget);
  });
}
