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

  /// Builds normalized body string whose character offsets align 1:1 with
  /// [TextPageParagraph.startOffset] and [TextPageParagraph.endOffset].
  static String buildNormalizedBodyText(String content) {
    final paragraphs = buildChapterParagraphs(
      chapterTitle: '',
      content: content,
    );
    return buildNormalizedBodyTextFromParagraphs(paragraphs);
  }

  /// Builds normalized body string from pre-parsed [paragraphs].
  static String buildNormalizedBodyTextFromParagraphs(
    List<TextPageParagraph> paragraphs,
  ) {
    final buffer = StringBuffer();
    var first = true;
    for (final p in paragraphs) {
      if (!p.isSelectableBody) {
        continue;
      }
      if (!first) {
        buffer.write('\n');
      }
      buffer.write(p.text);
      first = false;
    }
    return buffer.toString();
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
    var cursor = 0;
    var hasBodyParagraph = false;

    for (final rawLine in rawLines) {
      final trimmed = rawLine.trim();
      if (trimmed.isEmpty) {
        continue;
      }
      if (trimmed.startsWith('[IMG:') && trimmed.endsWith(']')) {
        result.add(TextPageParagraph(text: trimmed));
        continue;
      }
      // Gracefully expand already-cached bare `data:image/...` strings instead
      // of rendering pages of raw base64 noise.
      if (DataImageUri.isDataImage(trimmed)) {
        if (DataImageUri.isSvgDataImage(trimmed)) {
          final svgText = DataImageUri.extractSvgText(trimmed);
          if (svgText != null && svgText.trim().isNotEmpty) {
            for (final subLine in svgText.split('\n')) {
              final clean = subLine.trim();
              if (clean.isEmpty) continue;
              final indentedSub =
                  clean.startsWith('\u3000') ? clean : '\u3000\u3000$clean';
              if (hasBodyParagraph) cursor += 1;
              final start = cursor;
              final end = start + indentedSub.length;
              cursor = end;
              hasBodyParagraph = true;
              result.add(
                TextPageParagraph(
                  text: indentedSub,
                  startOffset: start,
                  endOffset: end,
                ),
              );
            }
            continue;
          }
        }
        result.add(TextPageParagraph(text: '[IMG:$trimmed]'));
        continue;
      }
      final extractedDp = ParagraphCommentMarker.extractMarkers(trimmed);
      final cleanLine = extractedDp.text.trim();
      if (cleanLine.isEmpty) {
        // Attach standalone `[DP:...]` markers (e.g. `</p><img src="dp:..."/>`)
        // to the preceding body paragraph instead of discarding them.
        if (extractedDp.markers.isNotEmpty && result.isNotEmpty) {
          final prev = result.last;
          if (!prev.isHeading && !prev.isImageTag) {
            result[result.length - 1] = TextPageParagraph(
              text: prev.text,
              isHeading: prev.isHeading,
              isContinuation: prev.isContinuation,
              startOffset: prev.startOffset,
              endOffset: prev.endOffset,
              commentMarkers: <ParagraphCommentMarker>[
                ...prev.commentMarkers,
                ...extractedDp.markers,
              ],
            );
          }
        }
        continue;
      }
      final indented =
          cleanLine.startsWith('\u3000') ? cleanLine : '\u3000\u3000$cleanLine';
      if (hasBodyParagraph) {
        cursor += 1; // '\n' separator between selectable body paragraphs
      }
      final start = cursor;
      final end = start + indented.length;
      cursor = end;
      hasBodyParagraph = true;
      result.add(
        TextPageParagraph(
          text: indented,
          startOffset: start,
          endOffset: end,
          commentMarkers: extractedDp.markers,
        ),
      );
    }

    if (!hasBodyParagraph && content.trim().isEmpty) {
      result.add(const TextPageParagraph(text: '\u3000\u3000本章暂无内容。'));
    }
    return result;
  }

  /// Resolves a stored [ReadingHighlight] onto [normalizedBodyText].
  /// Falls back to substring matching when upstream text changed (e.g., replace rules).
  static ({int start, int end})? resolveHighlightRange({
    required String normalizedBodyText,
    required ReadingHighlight highlight,
  }) {
    final needle = highlight.selectedText;
    if (normalizedBodyText.isEmpty || needle.isEmpty) {
      return null;
    }
    final s = highlight.startOffset;
    final e = highlight.endOffset;
    if (s >= 0 &&
        e > s &&
        e <= normalizedBodyText.length &&
        normalizedBodyText.substring(s, e) == needle) {
      return (start: s, end: e);
    }

    var searchFrom = 0;
    int? bestStart;
    var bestDist = 1 << 30;
    while (true) {
      final idx = normalizedBodyText.indexOf(needle, searchFrom);
      if (idx < 0) {
        break;
      }
      final dist = (idx - s).abs();
      if (dist < bestDist) {
        bestDist = dist;
        bestStart = idx;
      }
      searchFrom = idx + 1;
    }
    if (bestStart != null) {
      return (start: bestStart, end: bestStart + needle.length);
    }

    final trimmedNeedle = needle.trim();
    if (trimmedNeedle.isNotEmpty && trimmedNeedle != needle) {
      final idx = normalizedBodyText.indexOf(trimmedNeedle);
      if (idx >= 0) {
        return (start: idx, end: idx + trimmedNeedle.length);
      }
    }
    return null;
  }

  /// Finds the page index containing [charOffset], clamping safely to bounds.
  static int findPageIndexForOffset(List<TextPageData> pages, int charOffset) {
    if (pages.isEmpty || charOffset < 0) {
      return 0;
    }
    for (var i = 0; i < pages.length; i++) {
      for (final p in pages[i].paragraphs) {
        if (p.isSelectableBody &&
            charOffset >= p.startOffset &&
            charOffset < p.endOffset) {
          return i;
        }
      }
    }
    for (var i = 0; i < pages.length; i++) {
      final last = pages[i].lastBodyOffset;
      if (last > charOffset) {
        return i;
      }
    }
    return pages.length - 1;
  }

  @override
  Future<List<TextPageData>> paginateChapter({
    required String chapterTitle,
    required String content,
    required LayoutViewport viewport,
    int chapterIndex = 0,
  }) async {
    return paginateSync(
      chapterTitle: chapterTitle,
      content: content,
      viewport: viewport,
      chapterIndex: chapterIndex,
    );
  }

  List<TextPageData> paginateSync({
    required String chapterTitle,
    required String content,
    required LayoutViewport viewport,
    int chapterIndex = 0,
    List<TextPageParagraph>? prebuiltParagraphs,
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

    final headingAlign = settings.titleAlignment == ReaderTitleAlignment.center
        ? TextAlign.center
        : TextAlign.start;

    final headingStyle = TextStyle(
      fontSize: settings.fontSize + 3.0,
      fontWeight: FontWeight.w600,
      height: 1.4,
    );
    final bodyStyle = TextStyle(
      fontSize: settings.fontSize,
      height: settings.lineHeight,
    );

    final sourceParagraphs = prebuiltParagraphs ??
        buildChapterParagraphs(
          chapterTitle: chapterTitle,
          content: content,
        );

    final rawPages = <List<TextPageParagraph>>[];
    var currentPage = <TextPageParagraph>[];
    var remainingHeight = columnHeight;
    final painter = TextPainter(textDirection: TextDirection.ltr);

    void flushPage() {
      if (currentPage.isNotEmpty) {
        rawPages.add(currentPage);
        currentPage = <TextPageParagraph>[];
        remainingHeight = columnHeight;
      }
    }

    try {
      for (final source in sourceParagraphs) {
        final style = source.isHeading ? headingStyle : bodyStyle;
        final textAlign = source.isHeading ? headingAlign : TextAlign.start;
        final spacingAfter = source.isHeading
            ? settings.paragraphSpacing + 8.0
            : settings.paragraphSpacing;

        if (source.isImageTag) {
          final imageBoxHeight = 220.0.clamp(120.0, columnHeight);
          if (currentPage.isNotEmpty && imageBoxHeight > remainingHeight) {
            flushPage();
          }
          currentPage.add(
            TextPageParagraph(
              text: source.text,
              isHeading: false,
              isContinuation: source.isContinuation,
            ),
          );
          remainingHeight =
              (remainingHeight - imageBoxHeight - spacingAfter).clamp(
            0.0,
            columnHeight,
          );
          continue;
        }

        if (source.text.isEmpty) {
          continue;
        }

        painter.textAlign = textAlign;
        painter.text = TextSpan(text: source.text, style: style);
        painter.layout(
          minWidth: source.isHeading ? columnWidth : 0.0,
          maxWidth: columnWidth,
        );

        if (painter.height <= remainingHeight) {
          final sliceStart = source.startOffset >= 0 ? source.startOffset : -1;
          final sliceEnd = source.startOffset >= 0
              ? source.startOffset + source.text.length
              : -1;
          currentPage.add(
            TextPageParagraph(
              text: source.text,
              isHeading: source.isHeading,
              isContinuation: source.isContinuation,
              startOffset: sliceStart,
              endOffset: sliceEnd,
              commentMarkers: source.commentMarkers,
            ),
          );
          remainingHeight =
              (remainingHeight - painter.height - spacingAfter).clamp(
            0.0,
            columnHeight,
          );
          continue;
        }

        final lines = painter.computeLineMetrics();
        if (lines.isEmpty) {
          continue;
        }

        var lineIdx = 0;
        var textStart = 0;
        var isContinuation = source.isContinuation;
        final totalLen = source.text.length;

        while (textStart < totalLen && lineIdx < lines.length) {
          var fitLines = 0;
          var usedHeight = 0.0;
          for (var i = lineIdx; i < lines.length; i++) {
            final lineHeight = lines[i].height;
            if (usedHeight + lineHeight <= remainingHeight + 0.01) {
              usedHeight += lineHeight;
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
            usedHeight = lines[lineIdx].height;
          }

          if (lineIdx + fitLines >= lines.length) {
            final tail = source.text.substring(textStart);
            final sliceStart =
                source.startOffset >= 0 ? source.startOffset + textStart : -1;
            final sliceEnd =
                source.startOffset >= 0 ? source.startOffset + totalLen : -1;
            currentPage.add(
              TextPageParagraph(
                text: tail,
                isHeading: source.isHeading,
                isContinuation: isContinuation,
                startOffset: sliceStart,
                endOffset: sliceEnd,
                commentMarkers: source.commentMarkers,
              ),
            );
            final consumedHeight =
                lineIdx == 0 ? painter.height : usedHeight;
            remainingHeight =
                (remainingHeight - consumedHeight - spacingAfter).clamp(
              0.0,
              columnHeight,
            );
            break;
          }

          final lastLine = lines[lineIdx + fitLines - 1];
          final pos = painter.getPositionForOffset(
            Offset(columnWidth, lastLine.baseline),
          );
          final lineBoundary = painter.getLineBoundary(pos);
          var splitIndex = lineBoundary.end;
          if (splitIndex <= textStart) {
            splitIndex = textStart +
                (totalLen - textStart >= 2 &&
                        (source.text.codeUnitAt(textStart) & 0xFC00) ==
                            0xD800 &&
                        (source.text.codeUnitAt(textStart + 1) & 0xFC00) ==
                            0xDC00
                    ? 2
                    : 1);
          } else if (splitIndex < totalLen &&
              (source.text.codeUnitAt(splitIndex - 1) & 0xFC00) == 0xD800 &&
              (source.text.codeUnitAt(splitIndex) & 0xFC00) == 0xDC00) {
            splitIndex += 1;
          }
          if (splitIndex >= totalLen) {
            final tail = source.text.substring(textStart);
            final sliceStart =
                source.startOffset >= 0 ? source.startOffset + textStart : -1;
            final sliceEnd =
                source.startOffset >= 0 ? source.startOffset + totalLen : -1;
            currentPage.add(
              TextPageParagraph(
                text: tail,
                isHeading: source.isHeading,
                isContinuation: isContinuation,
                startOffset: sliceStart,
                endOffset: sliceEnd,
                commentMarkers: source.commentMarkers,
              ),
            );
            remainingHeight = 0.0;
            break;
          }

          final head = source.text.substring(textStart, splitIndex);
          final headStart =
              source.startOffset >= 0 ? source.startOffset + textStart : -1;
          final headEnd =
              source.startOffset >= 0 ? source.startOffset + splitIndex : -1;

          currentPage.add(
            TextPageParagraph(
              text: head,
              isHeading: source.isHeading,
              isContinuation: isContinuation,
              startOffset: headStart,
              endOffset: headEnd,
            ),
          );
          flushPage();

          textStart = splitIndex;
          lineIdx += fitLines;
          isContinuation = true;
        }
      }
    } finally {
      painter.dispose();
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
        chapterIndex: chapterIndex,
        paragraphs: List<TextPageParagraph>.unmodifiable(rawPages[index]),
      ),
      growable: false,
    );
  }
}
