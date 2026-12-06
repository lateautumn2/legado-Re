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
  final List<String> paragraphs;
}

abstract interface class PageLayoutEngine {
  Future<List<TextPageData>> paginateChapter({
    required String chapterTitle,
    required String content,
    required LayoutViewport viewport,
  });
}
