import 'package:core_domain/core_domain.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reader_engine/reader_engine.dart';

void main() {
  const paginator = TextPaginator();

  group('TextPaginator', () {
    test('splits long Chinese chapter without losing or duplicating characters',
        () async {
      final paragraphs = List<String>.generate(
        18,
        (index) =>
            '第${index + 1}段：清晨的微光穿过百叶窗，在桌面留下一道道极细的几何线条与柔和的阴影。阅读器的每个字句都被完整排版。',
      ).join('\n\n');

      final pages = await paginator.paginateChapter(
        chapterTitle: '第一章 测试分页',
        content: paragraphs,
        viewport: const LayoutViewport(
          width: 380,
          height: 760,
          settings: ReaderSettings(fontSize: 18, lineHeight: 1.65),
        ),
      );

      expect(pages.length, greaterThan(1));
      expect(pages.first.totalPages, pages.length);

      // Reconstruct body paragraphs (excluding chapter heading) and strip added
      // full-width indents at original paragraph starts to verify zero text loss.
      final bodyJoined = pages
          .expand((page) => page.paragraphs)
          .where((p) => !p.isHeading)
          .map((p) => p.isContinuation ? p.text : p.text.replaceFirst('\u3000\u3000', ''))
          .join()
          .replaceAll(RegExp(r'\s+'), '');

      final expected = paragraphs.replaceAll(RegExp(r'\s+'), '');
      expect(bodyJoined, expected);
    });

    test('produces more pages when fontSize increases', () async {
      final sample = List<String>.filled(
        14,
        '这是一段用于测试字号变化与分页页数增加关系的示例中文段落内容。',
      ).join('\n\n');

      final smallPages = await paginator.paginateChapter(
        chapterTitle: '测试章节',
        content: sample,
        viewport: const LayoutViewport(
          width: 360,
          height: 700,
          settings: ReaderSettings(fontSize: 15),
        ),
      );

      final largePages = await paginator.paginateChapter(
        chapterTitle: '测试章节',
        content: sample,
        viewport: const LayoutViewport(
          width: 360,
          height: 700,
          settings: ReaderSettings(fontSize: 24),
        ),
      );

      expect(largePages.length, greaterThan(smallPages.length));
    });

    test('empty content still produces 1 safe page', () async {
      final pages = await paginator.paginateChapter(
        chapterTitle: '空白章',
        content: '',
        viewport: const LayoutViewport(
          width: 360,
          height: 700,
          settings: ReaderSettings(),
        ),
      );

      expect(pages, hasLength(1));
      expect(pages.first.paragraphs, isNotEmpty);
    });

    test('maps paragraph offsets consistently across fontSize reflow & resolves highlights with fallback',
        () async {
      final content = List<String>.generate(
        10,
        (i) => '第${i + 1}段：这是用于验证划线字符偏移与重排稳定性的示例句子内容。',
      ).join('\n');

      final normalized = TextPaginator.buildNormalizedBodyText(content);
      const targetQuote = '用于验证划线字符偏移';
      final start = normalized.indexOf(targetQuote);
      expect(start, greaterThan(0));
      final hl = ReadingHighlight(
        id: 'hl-map',
        bookId: 'b1',
        chapterIndex: 0,
        chapterTitle: '测试章',
        startOffset: start,
        endOffset: start + targetQuote.length,
        selectedText: targetQuote,
      );

      final smallPages = await paginator.paginateChapter(
        chapterTitle: '测试章',
        content: content,
        viewport: const LayoutViewport(
          width: 360,
          height: 700,
          settings: ReaderSettings(
            fontSize: 15,
            titleAlignment: ReaderTitleAlignment.center,
          ),
        ),
      );
      final largePages = await paginator.paginateChapter(
        chapterTitle: '测试章',
        content: content,
        viewport: const LayoutViewport(
          width: 360,
          height: 700,
          settings: ReaderSettings(
            fontSize: 24,
            titleAlignment: ReaderTitleAlignment.center,
          ),
        ),
      );

      // Every selectable slice must match normalized[startOffset:endOffset] exactly.
      for (final page in largePages) {
        for (final p in page.paragraphs) {
          if (p.isSelectableBody) {
            expect(normalized.substring(p.startOffset, p.endOffset), p.text);
          }
        }
      }

      final smallPageIdx = TextPaginator.findPageIndexForOffset(
        smallPages,
        hl.startOffset,
      );
      final largePageIdx = TextPaginator.findPageIndexForOffset(
        largePages,
        hl.startOffset,
      );
      expect(
        largePages[largePageIdx].paragraphs.any(
              (p) => p.text.contains('用于') ||
                  (p.isSelectableBody &&
                      hl.startOffset >= p.startOffset &&
                      hl.startOffset < p.endOffset),
            ),
        isTrue,
      );
      expect(smallPageIdx, greaterThanOrEqualTo(0));

      // Shifted text after replace-rule purification -> falls back to substring match.
      final shiftedText = '新插入前缀。\n$normalized';
      final resolved = TextPaginator.resolveHighlightRange(
        normalizedBodyText: shiftedText,
        highlight: hl,
      );
      expect(resolved, isNotNull);
      expect(
        shiftedText.substring(resolved!.start, resolved.end),
        targetQuote,
      );

      // Completely deleted text -> returns null & page index falls back to 0.
      expect(
        TextPaginator.resolveHighlightRange(
          normalizedBodyText: '完全不相关的新文本',
          highlight: hl,
        ),
        isNull,
      );
      expect(TextPaginator.findPageIndexForOffset(largePages, -1), 0);
    });
  });
}
