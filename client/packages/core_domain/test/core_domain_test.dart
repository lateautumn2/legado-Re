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

    test('Book and BookSource copyWith preserve defaults', () {
      const book = Book(
        id: 'b1',
        title: '测试书目',
        author: '作者',
        mediaType: BookMediaType.epub,
      );
      final readBook = book.copyWith(progress: 0.45, currentChapterIndex: 12);
      expect(readBook.progress, 0.45);
      expect(readBook.currentChapterIndex, 12);
      expect(readBook.title, '测试书目');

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
