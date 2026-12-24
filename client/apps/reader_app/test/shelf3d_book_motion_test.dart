import 'package:core_domain/core_domain.dart';
import 'package:core_storage/core_storage.dart';
import 'package:feature_bookshelf/feature_bookshelf.dart';
import 'package:feature_reader/feature_reader.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reader_app/app/book_reader_page.dart';
import 'package:reader_app/app/legado_app.dart';
import 'package:reader_app/app/paper_book_flight.dart';
import 'package:reader_app/app/providers.dart';

const List<Book> _books = <Book>[
  Book(
    id: 's3d-1',
    title: '我们没有故事',
    author: '水泽梦',
    mediaType: BookMediaType.text,
    isLocal: true,
    totalChapters: 12,
    currentChapterIndex: 1,
  ),
  Book(
    id: 's3d-2',
    title: '星尘邮局',
    author: '夏槿',
    mediaType: BookMediaType.text,
    isLocal: true,
    totalChapters: 24,
    currentChapterIndex: 4,
  ),
  Book(
    id: 's3d-3',
    title: '小猫料亭营业中',
    author: '浅野',
    mediaType: BookMediaType.text,
    isLocal: true,
    totalChapters: 18,
    currentChapterIndex: 0,
  ),
];

const BookChapter _chapter = BookChapter(
  id: 's3d-ch-1',
  bookId: 's3d-1',
  title: '第一章',
  content: '正文测试内容。',
  index: 0,
  url: '',
);

void main() {
  testWidgets('3D shelf opens book with curved plane flight', (tester) async {
    tester.view.physicalSize = const Size(400, 820);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bookRepositoryProvider.overrideWithValue(
            InMemoryBookRepository(initialBooks: _books),
          ),
          initialSettingsProvider.overrideWithValue(
            const AppSettings(
              bookshelfLayout: BookshelfLayout.shelf3d,
              libraryReading: LibraryReadingSettings(openAnimation: true),
            ),
          ),
          chapterRepositoryProvider.overrideWithValue(
            InMemoryChapterRepository(
              initialChapters: {
                's3d-1': const [_chapter],
              },
            ),
          ),
        ],
        child: const LegadoApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(ArchiveShelfCarousel), findsOneWidget);
    expect(find.text('01 / 03'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('archive-footer-s3d-1')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 180));

    final route = ModalRoute.of(tester.element(find.byType(ReaderScreen)));
    expect(route?.transitionDuration, BookReaderPage.shelfOpenDuration);
    expect(find.byType(PaperCoverBendSurface), findsOneWidget);
    // Cover rect must strictly match the book body clip rect during opening.
    final hingeSize = tester.getSize(find.byKey(const ValueKey('reader-book-hinge')));
    final paperRect = tester
        .widget<ClipRRect>(
          find
              .descendant(
                of: find.byKey(const ValueKey('reader-book-body-layer')),
                matching: find.byType(ClipRRect),
              )
              .first,
        )
        .clipper!
        .getClip(tester.getSize(find.byKey(const ValueKey('reader-book-body-layer'))))
        .outerRect;
    expect(hingeSize.width, closeTo(paperRect.width, 0.5));
    expect(hingeSize.height, closeTo(paperRect.height, 0.5));

    await tester.pumpAndSettle();
    expect(find.byType(ReaderScreen), findsOneWidget);

    // Pop back to shelf cleanly.
    Navigator.of(tester.element(find.byType(ReaderScreen))).pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 220));
    expect(find.byType(PaperCoverBendSurface), findsOneWidget);

    await tester.pumpAndSettle();
    expect(find.byType(ArchiveShelfCarousel), findsOneWidget);
  });
}
