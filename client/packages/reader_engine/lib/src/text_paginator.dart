import 'package:core_domain/core_domain.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reader_engine/src/layout_contract.dart';

class TextPaginator implements PageLayoutEngine {
  const TextPaginator();

  static const double chromeVerticalReserve = 124.0;
  static const double twoColumnDividerGap = 57.0;
  static const double wideScreenBreakpoint = 900.0;

  static bool isTwoColumnLayout(double width, ReaderSettings settings) {
    return settings.twoColumnOnWideScreen && width >= wideScreenBreakpoint;
  }

  static List<TextPageParagraph> buildChapterParagraphs({
    required String chapterTitle,
    required String content,
  }) {
    final result = <TextPageParagraph>[
      if (chapterTitle.trim().isNotEmpty)
        TextPageParagraph(
          text: chapterTitle.trim(),
          isHeading: true,
        ),
    ];

    final rawLines = content
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .split('\n');
    for (final rawLine in rawLines) {
      final trimmed = rawLine.trim();
      if (trimmed.isEmpty) {
        continue;
      }
      final indented =
          trimmed.startsWith('\u3000') ? trimmed : '\u3000\u3000$trimmed';
      result.add(TextPageParagraph(text: indented));
    }

    if (result.length <= 1 && content.trim().isEmpty) {
      result.add(const TextPageParagraph(text: '\u3000\u3000本章暂无内容。'));
    }
    return result;
  }

  @override
  Future<List<TextPageData>> paginateChapter({
    required String chapterTitle,
    required String content,
    required LayoutViewport viewport,
  }) async {
    return paginateSync(
      chapterTitle: chapterTitle,
      content: content,
      viewport: viewport,
    );
  }

  List<TextPageData> paginateSync({
    required String chapterTitle,
    required String content,
    required LayoutViewport viewport,
  }) {
    final settings = viewport.settings;
    final horizontalTotal = settings.horizontalPadding * 2;
    final twoCol = isTwoColumnLayout(viewport.width, settings);
    final rawColumnWidth = twoCol
        ? (viewport.width - horizontalTotal - twoColumnDividerGap) / 2
        : (viewport.width - horizontalTotal);
    final columnWidth = rawColumnWidth.clamp(140.0, 1200.0);
    final columnHeight =
        (viewport.height - chromeVerticalReserve).clamp(140.0, 2400.0);

    final headingStyle = TextStyle(
      fontSize: settings.fontSize + 3.0,
      fontWeight: FontWeight.w600,
      height: 1.4,
    );
    final bodyStyle = TextStyle(
      fontSize: settings.fontSize,
      height: settings.lineHeight,
    );

    final sourceParagraphs = buildChapterParagraphs(
      chapterTitle: chapterTitle,
      content: content,
    );

    final rawPages = <List<TextPageParagraph>>[];
    var currentPage = <TextPageParagraph>[];
    var remainingHeight = columnHeight;

    void flushPage() {
      if (currentPage.isNotEmpty) {
        rawPages.add(currentPage);
        currentPage = <TextPageParagraph>[];
        remainingHeight = columnHeight;
      }
    }

    for (final source in sourceParagraphs) {
      final style = source.isHeading ? headingStyle : bodyStyle;
      final spacingAfter = source.isHeading
          ? settings.paragraphSpacing + 8.0
          : settings.paragraphSpacing;

      var remainingText = source.text;
      var isContinuation = source.isContinuation;

      while (remainingText.isNotEmpty) {
        final painter = TextPainter(
          text: TextSpan(text: remainingText, style: style),
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: columnWidth);

        if (painter.height <= remainingHeight) {
          currentPage.add(
            TextPageParagraph(
              text: remainingText,
              isHeading: source.isHeading,
              isContinuation: isContinuation,
            ),
          );
          remainingHeight =
              (remainingHeight - painter.height - spacingAfter).clamp(
            0.0,
            columnHeight,
          );
          remainingText = '';
          break;
        }

        final lines = painter.computeLineMetrics();
        if (lines.isEmpty) {
          break;
        }

        var fitLines = 0;
        var usedHeight = 0.0;
        for (final line in lines) {
          if (usedHeight + line.height <= remainingHeight + 0.01) {
            usedHeight += line.height;
            fitLines++;
          } else {
            break;
          }
        }

        if (fitLines == 0) {
          if (currentPage.isNotEmpty) {
            flushPage();
            continue;
          }
          fitLines = 1;
        }

        final lastLine = lines[fitLines - 1];
        final pos = painter.getPositionForOffset(
          Offset(columnWidth, lastLine.baseline),
        );
        final lineBoundary = painter.getLineBoundary(pos);
        var splitIndex = lineBoundary.end;
        if (splitIndex <= 0) {
          splitIndex = 1;
        }
        if (splitIndex >= remainingText.length) {
          currentPage.add(
            TextPageParagraph(
              text: remainingText,
              isHeading: source.isHeading,
              isContinuation: isContinuation,
            ),
          );
          remainingHeight = 0.0;
          remainingText = '';
          break;
        }

        final head = remainingText.substring(0, splitIndex);
        final tail = remainingText.substring(splitIndex);

        currentPage.add(
          TextPageParagraph(
            text: head,
            isHeading: source.isHeading,
            isContinuation: isContinuation,
          ),
        );
        flushPage();

        remainingText = tail;
        isContinuation = true;
      }
    }

    flushPage();

    if (rawPages.isEmpty) {
      rawPages.add(const <TextPageParagraph>[
        TextPageParagraph(text: '\u3000\u3000本章暂无内容。'),
      ]);
    }

    final totalPages = rawPages.length;
    return List<TextPageData>.generate(
      totalPages,
      (index) => TextPageData(
        pageIndex: index,
        totalPages: totalPages,
        chapterTitle: chapterTitle,
        paragraphs: List<TextPageParagraph>.unmodifiable(rawPages[index]),
      ),
      growable: false,
    );
  }
}
