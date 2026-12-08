import 'package:core_domain/core_domain.dart';

abstract interface class ReadingHighlightRepository {
  Future<List<ReadingHighlight>> listHighlights(String bookId);
  Future<List<ReadingHighlight>> listHighlightsForChapter(
    String bookId,
    int chapterIndex,
  );
  Future<List<ReadingHighlight>> listAllHighlights();
  Future<void> upsertHighlight(ReadingHighlight highlight);
  Future<void> removeHighlight(String id);
  Future<void> removeHighlightsForBook(String bookId);
}

class InMemoryReadingHighlightRepository implements ReadingHighlightRepository {
  InMemoryReadingHighlightRepository({
    List<ReadingHighlight>? initialHighlights,
  }) : _highlights = List<ReadingHighlight>.from(
          initialHighlights ?? const <ReadingHighlight>[],
        );

  final List<ReadingHighlight> _highlights;

  @override
  Future<List<ReadingHighlight>> listHighlights(String bookId) async {
    final filtered = _highlights
        .where((item) => item.bookId == bookId)
        .toList(growable: false);
    filtered.sort(
      (a, b) => b.createdAtEpochMs.compareTo(a.createdAtEpochMs),
    );
    return List<ReadingHighlight>.unmodifiable(filtered);
  }

  @override
  Future<List<ReadingHighlight>> listHighlightsForChapter(
    String bookId,
    int chapterIndex,
  ) async {
    final filtered = _highlights
        .where(
          (item) =>
              item.bookId == bookId && item.chapterIndex == chapterIndex,
        )
        .toList(growable: false);
    filtered.sort((a, b) => a.startOffset.compareTo(b.startOffset));
    return List<ReadingHighlight>.unmodifiable(filtered);
  }

  @override
  Future<List<ReadingHighlight>> listAllHighlights() async {
    final sorted = List<ReadingHighlight>.from(_highlights);
    sorted.sort(
      (a, b) => b.createdAtEpochMs.compareTo(a.createdAtEpochMs),
    );
    return List<ReadingHighlight>.unmodifiable(sorted);
  }

  @override
  Future<void> upsertHighlight(ReadingHighlight highlight) async {
    final index = _highlights.indexWhere((item) => item.id == highlight.id);
    if (index >= 0) {
      _highlights[index] = highlight;
    } else {
      _highlights.add(highlight);
    }
  }

  @override
  Future<void> removeHighlight(String id) async {
    _highlights.removeWhere((item) => item.id == id);
  }

  @override
  Future<void> removeHighlightsForBook(String bookId) async {
    _highlights.removeWhere((item) => item.bookId == bookId);
  }
}
