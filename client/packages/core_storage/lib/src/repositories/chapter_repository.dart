import 'package:core_domain/core_domain.dart';

/// A source may reuse chapter URLs. Ambiguous or empty keys cannot identify a body.
Set<String> uniqueChapterUrls(List<BookChapter> chapters) {
  final seen = <String>{};
  final duplicate = <String>{};
  for (final ch in chapters) {
    if (ch.isVolume || ch.url.trim().isEmpty) continue;
    if (!seen.add(ch.url)) duplicate.add(ch.url);
  }
  return seen..removeAll(duplicate);
}

/// A single match returned by [ChapterRepository.searchChapters].
class ChapterSearchMatch {
  const ChapterSearchMatch({
    required this.chapterIndex,
    required this.chapterTitle,
    required this.snippet,
  });

  final int chapterIndex;
  final String chapterTitle;
  final String snippet;
}

/// Escapes SQLite `LIKE` wildcard characters (`\`, `%`, `_`) using `\` as the
/// `ESCAPE` character.
String escapeSqlLikePattern(String input) {
  return input
      .replaceAll(r'\', r'\\')
      .replaceAll('%', r'\%')
      .replaceAll('_', r'\_');
}

/// Builds a concise context snippet around the first match of [lowerQuery] in
/// [content], falling back to [title] when only the chapter title matched.
String buildChapterSearchSnippet(
  String title,
  String? content,
  String lowerQuery,
) {
  final body = content ?? '';
  if (body.isNotEmpty && lowerQuery.isNotEmpty) {
    final bodyIdx = body.toLowerCase().indexOf(lowerQuery);
    if (bodyIdx >= 0) {
      final start = (bodyIdx - 18).clamp(0, body.length);
      final end = (bodyIdx + lowerQuery.length + 36).clamp(start, body.length);
      final snippet = body.substring(start, end).replaceAll('\n', ' ').trim();
      if (snippet.isNotEmpty) {
        return snippet;
      }
    }
  }
  return title;
}

abstract interface class ChapterRepository {
  Future<List<BookChapter>> listChapters(String bookId);

  /// Searches chapter titles and cached/local chapter contents without loading
  /// every chapter body into memory.
  Future<List<ChapterSearchMatch>> searchChapters(
    String bookId,
    String query, {
    int limit = 60,
  });

  /// Bounded lookahead anchored to an unchanged chapter in the saved catalog.
  Future<List<BookChapter>> listReadableAfter(BookChapter current, int limit);
  Future<BookChapter?> getChapter(String bookId, int index);
  Future<String?> getChapterContent(String bookId, int index);
  Future<void> saveChapterContent(String bookId, int index, String content);
  Future<void> savePrefetchedChapter(BookChapter chapter, String content);
  Future<void> clearChapterContent(String bookId, int index);
  Future<void> replaceChapters(
    String bookId,
    List<BookChapter> chapters, {
    bool preserveCachedContent = false,
  });
  Future<int> countCachedOnlineChapters();
  Future<int> clearCachedOnlineChapters();
  Future<int> clearCachedChaptersForBook(String bookId);
}

class InMemoryChapterRepository implements ChapterRepository {
  InMemoryChapterRepository({Map<String, List<BookChapter>>? initialChapters})
      : _chaptersByBook = <String, List<BookChapter>>{
          for (final entry
              in (initialChapters ?? const <String, List<BookChapter>>{})
                  .entries)
            entry.key: List<BookChapter>.from(entry.value),
        };

  final Map<String, List<BookChapter>> _chaptersByBook;

  @override
  Future<List<BookChapter>> listChapters(String bookId) async {
    return List<BookChapter>.unmodifiable(
      _chaptersByBook[bookId] ?? const <BookChapter>[],
    );
  }

  @override
  Future<List<ChapterSearchMatch>> searchChapters(
    String bookId,
    String query, {
    int limit = 60,
  }) async {
    final q = query.trim().toLowerCase();
    if (q.isEmpty || limit <= 0) {
      return const <ChapterSearchMatch>[];
    }
    final chapters = _chaptersByBook[bookId] ?? const <BookChapter>[];
    final matches = <ChapterSearchMatch>[];
    for (final chapter in chapters) {
      final titleMatch = chapter.title.toLowerCase().contains(q);
      final content = chapter.content ?? '';
      final bodyMatch = content.toLowerCase().contains(q);
      if (titleMatch || bodyMatch) {
        matches.add(
          ChapterSearchMatch(
            chapterIndex: chapter.index,
            chapterTitle: chapter.title,
            snippet: buildChapterSearchSnippet(chapter.title, content, q),
          ),
        );
        if (matches.length >= limit) {
          break;
        }
      }
    }
    return matches;
  }

  @override
  Future<List<BookChapter>> listReadableAfter(
    BookChapter current,
    int limit,
  ) async {
    final chapters = _chaptersByBook[current.bookId];
    if (chapters == null || limit <= 0) return const [];
    final anchor = chapters.indexWhere(
      (chapter) =>
          chapter.index == current.index &&
          chapter.id == current.id &&
          chapter.url == current.url,
    );
    if (anchor < 0) return const [];
    return chapters
        .skip(anchor + 1)
        .where((chapter) => !chapter.isVolume && chapter.url.trim().isNotEmpty)
        .take(limit)
        .toList(growable: false);
  }

  @override
  Future<BookChapter?> getChapter(String bookId, int index) async {
    final chapters = _chaptersByBook[bookId];
    if (chapters == null || index < 0 || index >= chapters.length) {
      return null;
    }
    return chapters[index];
  }

  @override
  Future<String?> getChapterContent(String bookId, int index) async {
    final chapter = await getChapter(bookId, index);
    return chapter?.content;
  }

  @override
  Future<void> saveChapterContent(
    String bookId,
    int index,
    String content,
  ) async {
    final chapters = _chaptersByBook[bookId];
    if (chapters == null || index < 0 || index >= chapters.length) {
      return;
    }
    chapters[index] = chapters[index].copyWith(content: content);
  }

  @override
  Future<void> savePrefetchedChapter(BookChapter chapter, String content) async {
    final chapters = _chaptersByBook[chapter.bookId];
    final index = chapter.index;
    if (chapters == null || index < 0 || index >= chapters.length) return;
    final current = chapters[index];
    if (current.id != chapter.id ||
        current.url != chapter.url ||
        current.content?.trim().isNotEmpty == true) {
      return;
    }
    chapters[index] = current.copyWith(content: content);
  }

  @override
  Future<void> clearChapterContent(String bookId, int index) async {
    final chapters = _chaptersByBook[bookId];
    if (chapters == null || index < 0 || index >= chapters.length) {
      return;
    }
    final ch = chapters[index];
    if (ch.url.startsWith('local://') || ch.content == null) {
      return;
    }
    chapters[index] = BookChapter(
      id: ch.id,
      bookId: ch.bookId,
      index: ch.index,
      title: ch.title,
      url: ch.url,
      startOffset: ch.startOffset,
      endOffset: ch.endOffset,
      isVolume: ch.isVolume,
    );
  }

  @override
  Future<void> replaceChapters(
    String bookId,
    List<BookChapter> chapters, {
    bool preserveCachedContent = false,
  }) async {
    if (!preserveCachedContent) {
      _chaptersByBook[bookId] = List<BookChapter>.from(chapters);
      return;
    }
    final old = _chaptersByBook[bookId] ?? const <BookChapter>[];
    final existing = <String, String?>{};
    for (final ch in old.where((ch) => !ch.isVolume)) {
      existing[ch.url] = existing.containsKey(ch.url) ? null : ch.content;
    }
    final unique = uniqueChapterUrls(chapters);
    _chaptersByBook[bookId] = [
      for (final ch in chapters)
        if (ch.content == null && !ch.isVolume && unique.contains(ch.url))
          ch.copyWith(content: existing[ch.url])
        else
          ch,
    ];
  }

  @override
  Future<int> countCachedOnlineChapters() async {
    var count = 0;
    for (final list in _chaptersByBook.values) {
      for (final ch in list) {
        if (!ch.url.startsWith('local://') && ch.content != null) {
          count++;
        }
      }
    }
    return count;
  }

  @override
  Future<int> clearCachedOnlineChapters() async {
    var cleared = 0;
    for (final list in _chaptersByBook.values) {
      for (var i = 0; i < list.length; i++) {
        final ch = list[i];
        if (!ch.url.startsWith('local://') && ch.content != null) {
          list[i] = BookChapter(
            id: ch.id,
            bookId: ch.bookId,
            index: ch.index,
            title: ch.title,
            url: ch.url,
            startOffset: ch.startOffset,
            endOffset: ch.endOffset,
            isVolume: ch.isVolume,
          );
          cleared++;
        }
      }
    }
    return cleared;
  }

  @override
  Future<int> clearCachedChaptersForBook(String bookId) async {
    final list = _chaptersByBook[bookId];
    if (list == null) {
      return 0;
    }
    var cleared = 0;
    for (var i = 0; i < list.length; i++) {
      final ch = list[i];
      if (!ch.url.startsWith('local://') && ch.content != null) {
        list[i] = BookChapter(
          id: ch.id,
          bookId: ch.bookId,
          index: ch.index,
          title: ch.title,
          url: ch.url,
          startOffset: ch.startOffset,
          endOffset: ch.endOffset,
          isVolume: ch.isVolume,
        );
        cleared++;
      }
    }
    return cleared;
  }
}
