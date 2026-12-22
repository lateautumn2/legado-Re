import 'package:core_domain/core_domain.dart';

class LayoutViewport {
  const LayoutViewport({
    required this.width,
    required this.height,
    required this.settings,
  });

  final double width;
  final double height;
  final ReaderSettings settings;
}

class TextPageParagraph {
  const TextPageParagraph({
    required this.text,
    this.isHeading = false,
    this.isContinuation = false,
    this.startOffset = -1,
    this.endOffset = -1,
    this.commentMarkers = const <ParagraphCommentMarker>[],
  });

  final String text;
  final bool isHeading;
  final bool isContinuation;
  final int startOffset;
  final int endOffset;
  final List<ParagraphCommentMarker> commentMarkers;

  bool get isImageTag {
    final trimmed = text.trim();
    return trimmed.startsWith('[IMG:') && trimmed.endsWith(']');
  }

  bool get isSelectableBody =>
      !isHeading && !isImageTag && startOffset >= 0 && endOffset > startOffset;
}

class TextPageData {
  const TextPageData({
    required this.pageIndex,
    required this.totalPages,
    required this.chapterTitle,
    required this.paragraphs,
    this.chapterIndex = 0,
  });

  final int pageIndex;
  final int totalPages;
  final String chapterTitle;
  final List<TextPageParagraph> paragraphs;
  final int chapterIndex;

  String get plainText =>
      paragraphs.map((paragraph) => paragraph.text).join('\n');

  int get firstBodyOffset {
    for (final p in paragraphs) {
      if (p.isSelectableBody) {
        return p.startOffset;
      }
    }
    return -1;
  }

  int get lastBodyOffset {
    for (var i = paragraphs.length - 1; i >= 0; i--) {
      if (paragraphs[i].isSelectableBody) {
        return paragraphs[i].endOffset;
      }
    }
    return -1;
  }
}

abstract interface class PageLayoutEngine {
  Future<List<TextPageData>> paginateChapter({
    required String chapterTitle,
    required String content,
    required LayoutViewport viewport,
  });
}
