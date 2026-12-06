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
  });

  final String text;
  final bool isHeading;
  final bool isContinuation;
}

class TextPageData {
  const TextPageData({
    required this.pageIndex,
    required this.totalPages,
    required this.chapterTitle,
    required this.paragraphs,
  });

  final int pageIndex;
  final int totalPages;
  final String chapterTitle;
  final List<TextPageParagraph> paragraphs;

  String get plainText =>
      paragraphs.map((paragraph) => paragraph.text).join('\n');
}

abstract interface class PageLayoutEngine {
  Future<List<TextPageData>> paginateChapter({
    required String chapterTitle,
    required String content,
    required LayoutViewport viewport,
  });
}
