enum BookMediaType {
  text,
  epub,
  manga,
  audio,
  video,
}

class Book {
  const Book({
    required this.id,
    required this.title,
    required this.author,
    required this.mediaType,
    this.coverUrl,
    this.originUrl = 'local',
    this.originName = '本地导入',
    this.filePath,
    this.charset = 'utf-8',
    this.groupId = 'default',
    this.latestChapterTitle = '',
    this.currentChapterIndex = 0,
    this.currentChapterTitle = '',
    this.currentPageIndex = 0,
    this.totalChapters = 1,
    this.progress = 0.0,
    this.lastReadAtEpochMs = 0,
    this.wordCount = 0,
    this.isLocal = false,
  });

  final String id;
  final String title;
  final String author;
  final BookMediaType mediaType;
  final String? coverUrl;
  final String originUrl;
  final String originName;
  final String? filePath;
  final String charset;
  final String groupId;
  final String latestChapterTitle;
  final int currentChapterIndex;
  final String currentChapterTitle;
  final int currentPageIndex;
  final int totalChapters;
  final double progress;
  final int lastReadAtEpochMs;
  final int wordCount;
  final bool isLocal;

  Book copyWith({
    String? id,
    String? title,
    String? author,
    BookMediaType? mediaType,
    String? coverUrl,
    String? originUrl,
    String? originName,
    String? filePath,
    String? charset,
    String? groupId,
    String? latestChapterTitle,
    int? currentChapterIndex,
    String? currentChapterTitle,
    int? currentPageIndex,
    int? totalChapters,
    double? progress,
    int? lastReadAtEpochMs,
    int? wordCount,
    bool? isLocal,
  }) {
    return Book(
      id: id ?? this.id,
      title: title ?? this.title,
      author: author ?? this.author,
      mediaType: mediaType ?? this.mediaType,
      coverUrl: coverUrl ?? this.coverUrl,
      originUrl: originUrl ?? this.originUrl,
      originName: originName ?? this.originName,
      filePath: filePath ?? this.filePath,
      charset: charset ?? this.charset,
      groupId: groupId ?? this.groupId,
      latestChapterTitle: latestChapterTitle ?? this.latestChapterTitle,
      currentChapterIndex: currentChapterIndex ?? this.currentChapterIndex,
      currentChapterTitle: currentChapterTitle ?? this.currentChapterTitle,
      currentPageIndex: currentPageIndex ?? this.currentPageIndex,
      totalChapters: totalChapters ?? this.totalChapters,
      progress: progress ?? this.progress,
      lastReadAtEpochMs: lastReadAtEpochMs ?? this.lastReadAtEpochMs,
      wordCount: wordCount ?? this.wordCount,
      isLocal: isLocal ?? this.isLocal,
    );
  }
}

class BookChapter {
  const BookChapter({
    required this.id,
    required this.bookId,
    required this.index,
    required this.title,
    required this.url,
    this.startOffset,
    this.endOffset,
    this.isVolume = false,
    this.content,
  });

  final String id;
  final String bookId;
  final int index;
  final String title;
  final String url;
  final int? startOffset;
  final int? endOffset;
  final bool isVolume;
  final String? content;

  BookChapter copyWith({
    String? id,
    String? bookId,
    int? index,
    String? title,
    String? url,
    int? startOffset,
    int? endOffset,
    bool? isVolume,
    String? content,
  }) {
    return BookChapter(
      id: id ?? this.id,
      bookId: bookId ?? this.bookId,
      index: index ?? this.index,
      title: title ?? this.title,
      url: url ?? this.url,
      startOffset: startOffset ?? this.startOffset,
      endOffset: endOffset ?? this.endOffset,
      isVolume: isVolume ?? this.isVolume,
      content: content ?? this.content,
    );
  }
}

class BookGroup {
  const BookGroup({
    required this.id,
    required this.name,
    this.order = 0,
  });

  final String id;
  final String name;
  final int order;
}

class Bookmark {
  const Bookmark({
    required this.id,
    required this.bookId,
    required this.chapterIndex,
    required this.chapterTitle,
    required this.excerpt,
    this.note = '',
    this.createdAtEpochMs = 0,
  });

  final String id;
  final String bookId;
  final int chapterIndex;
  final String chapterTitle;
  final String excerpt;
  final String note;
  final int createdAtEpochMs;
}
