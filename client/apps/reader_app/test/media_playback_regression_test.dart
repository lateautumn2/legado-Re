import 'package:core_domain/core_domain.dart';
import 'package:core_network/core_network.dart';
import 'package:core_storage/core_storage.dart';
import 'package:feature_manga/feature_manga.dart';
import 'package:feature_tts/feature_tts.dart';
import 'package:feature_video/feature_video.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reader_app/app/legado_app.dart';
import 'package:reader_app/app/providers.dart';
import 'package:rule_engine/rule_engine.dart';

void main() {
  testWidgets(
    'AudioPlayScreen, MangaReaderScreen, and VideoPlayerScreen with chapters do not throw on initState',
    (tester) async {
      const audioBook = Book(
        id: 'aud-1',
        title: '三体',
        author: '主播',
        mediaType: BookMediaType.audio,
        isLocal: true,
      );
      const mangaBook = Book(
        id: 'man-1',
        title: '大奉打更人',
        author: '画师',
        mediaType: BookMediaType.manga,
        isLocal: true,
      );
      const videoBook = Book(
        id: 'vid-1',
        title: '时光在意的少年',
        author: '导演',
        mediaType: BookMediaType.video,
        isLocal: true,
      );

      final chapterRepo = InMemoryChapterRepository();
      await chapterRepo.replaceChapters('aud-1', const <BookChapter>[
        BookChapter(
          id: 'aud-1:0',
          bookId: 'aud-1',
          index: 0,
          title: '第1集',
          url: 'https://cdn.example.com/1.mp3',
        ),
        BookChapter(
          id: 'aud-1:1',
          bookId: 'aud-1',
          index: 1,
          title: '第2集',
          url: 'https://cdn.example.com/2.mp3',
        ),
      ]);
      await chapterRepo.replaceChapters('man-1', const <BookChapter>[
        BookChapter(
          id: 'man-1:0',
          bookId: 'man-1',
          index: 0,
          title: '第1话',
          url: 'https://comic.example.com/1',
          content: '',
        ),
      ]);
      await chapterRepo.replaceChapters('vid-1', const <BookChapter>[
        BookChapter(
          id: 'vid-1:0',
          bookId: 'vid-1',
          index: 0,
          title: 'HD中字',
          url: 'https://video.example.com/play/1.m3u8#gqc-ink-online-play-auto-player',
        ),
      ]);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            chapterRepositoryProvider.overrideWithValue(chapterRepo),
            initialBooksProvider.overrideWithValue(const <Book>[
              audioBook,
              mangaBook,
              videoBook,
            ]),
          ],
          child: const LegadoApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Open AudioPlayScreen with chapters
      await tester.tap(find.text('三体').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byType(AudioPlayScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      // Open MangaReaderScreen with chapters
      await tester.tap(find.text('大奉打更人').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byType(MangaReaderScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      // Open VideoPlayerScreen with chapters
      await tester.tap(find.text('时光在意的少年').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byType(VideoPlayerScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'VideoPlayerScreen verify pill is clickable above controls overlay',
    (tester) async {
      var verified = false;
      var attempt = 0;
      const videoBook = Book(
        id: 'vid-cf',
        title: '时光在意的少年',
        author: '导演',
        mediaType: BookMediaType.video,
      );
      const chapter = BookChapter(
        id: 'vid-cf:0',
        bookId: 'vid-cf',
        index: 0,
        title: 'HD中字',
        url: 'https://gqc.ink/bofang/367978-3-1.html',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: VideoPlayerScreen(
            book: videoBook,
            chapters: const <BookChapter>[chapter],
            loadVideoUrl: (_) async {
              attempt++;
              if (attempt == 1) {
                throw const AntiBotChallengeException(
                  '目标站点触发人机验证 / Cloudflare 防护 (403)',
                  challengeUrl: 'https://gqc.ink/bofang/367978-3-1.html',
                );
              }
              return 'https://cdn.example.com/hls/index.m3u8#gqc-ink-online-play-auto-player';
            },
            onVerifyChallenge: (url, title, headers) async {
              verified = true;
              return true;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('去验证'), findsOneWidget);
      await tester.tap(find.text('去验证'));
      await tester.pumpAndSettle();

      expect(verified, isTrue);
      expect(attempt, 2);
    },
  );

  test('QysgResultMapper preserves mkzhan-style image headers in manga content', () {
    const source = BookSource(
      url: 'https://www.mkzhan.com/',
      name: '漫客站',
      type: BookSourceType.manga,
      format: BookSourceFormat.qysg,
    );
    const rawHtml =
        '<img src="https://content.mkzcdn.com/1.jpg?auth_key=abc,{"headers":{"Referer":"https://www.mkzhan.com/","Origin":"https://www.mkzhan.com/"}}" />';
    final parsed = QysgResultMapper.parseContent(rawHtml, source);
    expect(
      parsed,
      'https://content.mkzcdn.com/1.jpg?auth_key=abc,{"headers":{"Referer":"https://www.mkzhan.com/","Origin":"https://www.mkzhan.com/"}}',
    );
  });
}
