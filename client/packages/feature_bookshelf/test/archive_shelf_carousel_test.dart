import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:feature_bookshelf/feature_bookshelf.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const List<Book> _sampleBooks = <Book>[
  Book(
    id: 'bk-1',
    title: '我们没有故事',
    author: '水泽梦',
    mediaType: BookMediaType.text,
    isLocal: true,
    totalChapters: 12,
    currentChapterIndex: 3,
  ),
  Book(
    id: 'bk-2',
    title: '小猫料亭营业中',
    author: '浅野',
    mediaType: BookMediaType.text,
    totalChapters: 20,
    currentChapterIndex: 0,
  ),
  Book(
    id: 'bk-3',
    title: '星尘邮局',
    author: '夏槿',
    mediaType: BookMediaType.text,
    totalChapters: 24,
    currentChapterIndex: 5,
  ),
  Book(
    id: 'bk-4',
    title: 'Wind and Archive',
    author: 'K. Lin',
    mediaType: BookMediaType.epub,
    isLocal: true,
  ),
];

void main() {
  test('ArchiveScrollSimulation lands exactly on a book detent', () {
    final sim = ArchiveScrollSimulation(
      position: 0,
      velocity: 620,
      pitch: 30,
    );
    expect(sim.target % 30, closeTo(0, 0.001));
    expect(sim.isDone(0), isFalse);
    expect(sim.isDone(5), isTrue);
    expect(sim.x(5), closeTo(sim.target, 0.01));
    expect(sim.dx(5), closeTo(0, 0.1));
  });

  test('archiveSpineRuns groups Latin words while keeping CJK per glyph', () {
    expect(
      archiveSpineRuns('第1章 Wind'),
      <String>['第', '1', '章', 'Wind'],
    );
  });

  testWidgets('ArchiveShelfCarousel renders, steps, and opens with oblique plane',
      (tester) async {
    tester.view.physicalSize = const Size(400, 820);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    Book? opened;
    ShelfCoverOrigin? capturedOrigin;
    ShelfCoverPlane? capturedPlane;
    Rect? capturedBounds;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(ThemePreset.paperLight, AccentPreset.pureWhite),
        home: Scaffold(
          body: Center(
            child: ArchiveShelfCarousel(
              books: _sampleBooks,
              onOpenFromCover: (book, origin) {
                opened = book;
                capturedOrigin = origin;
                capturedPlane = origin.plane;
                capturedBounds = origin.bounds;
              },
              onOpenBookInfo: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('01 / 04'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('archive-footer-bk-1')),
        matching: find.text('我们没有故事'),
      ),
      findsOneWidget,
    );

    await tester.tap(find.byTooltip('下一本'));
    await tester.pumpAndSettle();

    expect(find.text('02 / 04'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('archive-footer-bk-2')),
        matching: find.text('小猫料亭营业中'),
      ),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('archive-footer-bk-2')));
    await tester.pump();

    expect(opened?.id, 'bk-2');
    expect(capturedOrigin, isNotNull);
    expect(capturedBounds, isNotNull);
    expect(capturedBounds!.isEmpty, isFalse);
    expect(capturedPlane, isNotNull);
    expect(capturedPlane!.isFlat, isFalse);
  });

  testWidgets('BookshelfScreen renders ArchiveShelfCarousel in shelf3d layout',
      (tester) async {
    tester.view.physicalSize = const Size(400, 820);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(ThemePreset.paperLight, AccentPreset.pureWhite),
        home: Scaffold(
          body: BookshelfScreen(
            books: _sampleBooks,
            userGroups: const <BookGroup>[],
            layout: BookshelfLayout.shelf3d,
            sort: BookshelfSort.recentRead,
            onOpenBook: (_) {},
            onOpenBookInfo: (_) {},
            onToggleLayout: () {},
            onChangeSort: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(ArchiveShelfCarousel), findsOneWidget);
    expect(find.text('01 / 04'), findsOneWidget);
  });
}
