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
    this.groupId = 'default',
    this.latestChapterTitle = '',
    this.currentChapterIndex = 0,
    this.currentChapterTitle = '',
    this.totalChapters = 1,
    this.progress = 0.0,
    this.lastReadAtEpochMs = 0,
    this.isLocal = false,
  });

  final String id;
  final String title;
  final String author;
  final BookMediaType mediaType;
  final String? coverUrl;
  final String originUrl;
  final String originName;
  final String groupId;
  final String latestChapterTitle;
  final int currentChapterIndex;
  final String currentChapterTitle;
  final int totalChapters;
  final double progress;
  final int lastReadAtEpochMs;
  final bool isLocal;

  Book copyWith({
    String? id,
    String? title,
    String? author,
    BookMediaType? mediaType,
    String? coverUrl,
    String? originUrl,
    String? originName,
    String? groupId,
    String? latestChapterTitle,
    int? currentChapterIndex,
    String? currentChapterTitle,
    int? totalChapters,
    double? progress,
    int? lastReadAtEpochMs,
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
      groupId: groupId ?? this.groupId,
      latestChapterTitle: latestChapterTitle ?? this.latestChapterTitle,
      currentChapterIndex: currentChapterIndex ?? this.currentChapterIndex,
      currentChapterTitle: currentChapterTitle ?? this.currentChapterTitle,
      totalChapters: totalChapters ?? this.totalChapters,
      progress: progress ?? this.progress,
      lastReadAtEpochMs: lastReadAtEpochMs ?? this.lastReadAtEpochMs,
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
    this.isVolume = false,
  });

  final String id;
  final String bookId;
  final int index;
  final String title;
  final String url;
  final bool isVolume;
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
