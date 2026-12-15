import 'package:core_domain/core_domain.dart';
import 'package:core_network/core_network.dart';
import 'package:design_system/design_system.dart';
import 'package:feature_manga/feature_manga.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const mangaBook = Book(
    id: 'manga-1',
    title: '测试漫画',
    author: '漫画作者',
    originUrl: 'https://manga.example/1',
    mediaType: BookMediaType.manga,
  );

  const chapters = <BookChapter>[
    BookChapter(
      id: 'm0',
      bookId: 'manga-1',
      index: 0,
      title: '第1话',
      url: 'https://manga.example/1/c1',
    ),
    BookChapter(
      id: 'm1',
      bookId: 'manga-1',
      index: 1,
      title: '第2话',
      url: 'https://manga.example/1/c2',
    ),
  ];

  testWidgets('MangaReaderScreen handles empty image list', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(
          ThemePreset.paperLight,
          AccentPreset.values.first,
        ),
        home: MangaReaderScreen(
          book: mangaBook,
          chapters: chapters,
          loadChapterImages: (_) async => const <String>[],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(MangaReaderScreen), findsOneWidget);
  });

  testWidgets('MangaReaderScreen displays AntiBotChallenge error', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(
          ThemePreset.paperLight,
          AccentPreset.values.first,
        ),
        home: MangaReaderScreen(
          book: mangaBook,
          chapters: chapters,
          loadChapterImages: (_) async => throw const AntiBotChallengeException(
            '触发人机验证',
            challengeUrl: 'https://manga.example/challenge',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('触发人机验证'), findsOneWidget);
  });
}
