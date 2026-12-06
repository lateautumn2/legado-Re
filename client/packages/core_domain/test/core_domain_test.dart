import 'package:core_domain/core_domain.dart';
import 'package:test/test.dart';

void main() {
  group('core_domain settings & models', () {
    test('AppSettings defaults match streamlined configuration design', () {
      const settings = AppSettings();
      expect(settings.themePreset, ThemePreset.paperLight);
      expect(settings.accentPreset, AccentPreset.slateTeal);
      expect(settings.bookshelfLayout, BookshelfLayout.grid);
      expect(settings.preloadChapterCount, 3);
      expect(settings.enableReplaceRules, isTrue);
      expect(settings.autoChangeSource, isTrue);
      expect(settings.remoteParserEndpoint, isEmpty);
      expect(settings.reader.fontSize, 18.0);
      expect(settings.reader.pageTurnMode, PageTurnMode.cover);
    });

    test('ReaderSettings copyWith updates targeted fields only', () {
      const base = ReaderSettings();
      final updated = base.copyWith(
        fontSize: 22.0,
        pageTurnMode: PageTurnMode.scroll,
        traditionalChinese: true,
      );

      expect(updated.fontSize, 22.0);
      expect(updated.pageTurnMode, PageTurnMode.scroll);
      expect(updated.traditionalChinese, isTrue);
      expect(updated.lineHeight, base.lineHeight);
      expect(updated.horizontalPadding, base.horizontalPadding);
    });

    test('AppSettings copyWith updates nested reader and theme cleanly', () {
      const base = AppSettings();
      final updated = base.copyWith(
        themePreset: ThemePreset.inkDark,
        accentPreset: AccentPreset.terracotta,
        remoteParserEndpoint: 'https://parser.example.com',
        reader: base.reader.copyWith(lineHeight: 1.8),
      );

      expect(updated.themePreset, ThemePreset.inkDark);
      expect(updated.accentPreset, AccentPreset.terracotta);
      expect(updated.remoteParserEndpoint, 'https://parser.example.com');
      expect(updated.reader.lineHeight, 1.8);
      expect(updated.preloadChapterCount, 3);
    });

    test('AppSettings and ReaderSettings JSON round-trip with safe fallback',
        () {
      const original = AppSettings(
        themePreset: ThemePreset.warmPaper,
        accentPreset: AccentPreset.indigoInk,
        bookshelfLayout: BookshelfLayout.list,
        preloadChapterCount: 5,
        enableReplaceRules: false,
        autoChangeSource: false,
        remoteParserEndpoint: 'https://proxy.local',
        webDavUrl: 'https://dav.local',
        aiModel: 'claude-sonnet',
        reader: ReaderSettings(
          fontSize: 21.5,
          lineHeight: 1.75,
          paragraphSpacing: 16.0,
          horizontalPadding: 28.0,
          pageTurnMode: PageTurnMode.slide,
          traditionalChinese: true,
          twoColumnOnWideScreen: false,
        ),
      );

      final roundTripped = AppSettings.fromJson(original.toJson());
      expect(roundTripped, original);

      final fallback = AppSettings.fromJson(const <String, Object?>{
        'themePreset': 'unknown_preset',
        'reader': <String, Object?>{'pageTurnMode': 'legacy_simulation'},
      });
      expect(fallback.themePreset, ThemePreset.paperLight);
      expect(fallback.reader.pageTurnMode, PageTurnMode.cover);
    });

    test('Book and BookSource copyWith preserve defaults and local fields', () {
      const book = Book(
        id: 'b1',
        title: '测试书目',
        author: '作者',
        mediaType: BookMediaType.epub,
        filePath: '/books/b1.epub',
        wordCount: 12000,
      );
      final readBook = book.copyWith(
        progress: 0.45,
        currentChapterIndex: 12,
        currentPageIndex: 3,
      );
      expect(readBook.progress, 0.45);
      expect(readBook.currentChapterIndex, 12);
      expect(readBook.currentPageIndex, 3);
      expect(readBook.filePath, '/books/b1.epub');
      expect(readBook.charset, 'utf-8');
      expect(readBook.wordCount, 12000);

      const source = BookSource(
        url: 'https://source.example.com',
        name: '示例书源',
      );
      expect(
        source.executionPolicy,
        SourceExecutionPolicy.preferLocalFallbackRemote,
      );
      expect(source.copyWith(enabled: false).enabled, isFalse);
    });
  });
}
