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
    this.customCoverUrl,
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
    this.intro = '',
    this.kind = '',
    this.bookUrl = '',
    this.sourceUrl = '',
    this.tocUrl = '',
    this.readTimeMs = 0,
  });

  final String id;
  final String title;
  final String author;
  final BookMediaType mediaType;
  final String? coverUrl;
  final String? customCoverUrl;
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
  final String intro;
  final String kind;
  final String bookUrl;
  final String sourceUrl;
  final String tocUrl;
  final int readTimeMs;

  /// Effective cover source honoring individual user override over the book's
  /// original cover (online URL or extracted EPUB cover). Unified fallback
  /// covers are applied by the rendering layer when this is empty.
  String? get effectiveCoverUrl {
    final custom = customCoverUrl?.trim();
    if (custom != null && custom.isNotEmpty) return custom;
    final original = coverUrl?.trim();
    if (original != null && original.isNotEmpty) return original;
    return null;
  }

  bool get hasCustomCover {
    final custom = customCoverUrl?.trim();
    return custom != null && custom.isNotEmpty;
  }

  bool get hasNativeCover {
    final original = coverUrl?.trim();
    return original != null && original.isNotEmpty;
  }

  Book copyWith({
    String? id,
    String? title,
    String? author,
    BookMediaType? mediaType,
    String? coverUrl,
    String? customCoverUrl,
    bool clearCustomCover = false,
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
    String? intro,
    String? kind,
    String? bookUrl,
    String? sourceUrl,
    String? tocUrl,
    int? readTimeMs,
  }) {
    return Book(
      id: id ?? this.id,
      title: title ?? this.title,
      author: author ?? this.author,
      mediaType: mediaType ?? this.mediaType,
      coverUrl: coverUrl ?? this.coverUrl,
      customCoverUrl:
          clearCustomCover ? null : (customCoverUrl ?? this.customCoverUrl),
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
      intro: intro ?? this.intro,
      kind: kind ?? this.kind,
      bookUrl: bookUrl ?? this.bookUrl,
      sourceUrl: sourceUrl ?? this.sourceUrl,
      tocUrl: tocUrl ?? this.tocUrl,
      readTimeMs: readTimeMs ?? this.readTimeMs,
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
    this.show = true,
    this.enableRefresh = true,
    this.bookSort = -1,
  });

  static const String primaryAll = 'primary_all';
  static const String primaryNovel = 'primary_novel';
  static const String primaryManga = 'primary_manga';
  static const String primaryAudio = 'primary_audio';
  static const String primaryVideo = 'primary_video';

  static const String secondaryAll = 'all';
  static const String secondaryLocal = 'local';
  static const String secondaryUngrouped = 'ungrouped';

  final String id;
  final String name;
  final int order;
  final bool show;
  final bool enableRefresh;
  final int bookSort;

  BookGroup copyWith({
    String? id,
    String? name,
    int? order,
    bool? show,
    bool? enableRefresh,
    int? bookSort,
  }) {
    return BookGroup(
      id: id ?? this.id,
      name: name ?? this.name,
      order: order ?? this.order,
      show: show ?? this.show,
      enableRefresh: enableRefresh ?? this.enableRefresh,
      bookSort: bookSort ?? this.bookSort,
    );
  }
}

class SearchKeyword {
  const SearchKeyword({
    required this.word,
    this.usage = 1,
    this.lastUseTime = 0,
  });

  final String word;
  final int usage;
  final int lastUseTime;
}

class ReadRecord {
  const ReadRecord({
    required this.bookId,
    required this.bookTitle,
    this.author = '',
    this.coverUrl,
    this.readTimeMs = 0,
    this.lastReadAtEpochMs = 0,
  });

  final String bookId;
  final String bookTitle;
  final String author;
  final String? coverUrl;
  final int readTimeMs;
  final int lastReadAtEpochMs;
}

class ReadSession {
  const ReadSession({
    required this.startedAtEpochMs,
    required this.durationMs,
  });

  final int startedAtEpochMs;
  final int durationMs;
}

class ReadRecordDaily {
  const ReadRecordDaily({
    required this.date,
    this.readTimeMs = 0,
    this.updatedAtEpochMs = 0,
  });

  final String date;
  final int readTimeMs;
  final int updatedAtEpochMs;
}

class ExploreKind {
  const ExploreKind({
    required this.title,
    this.url,
    this.js,
    this.type = 0,
    this.width = 0,
    this.kindType = 'url',
    this.action,
    this.chars = const <String>[],
    this.defaultValue,
    this.viewName,
    this.flexBasisPercent,
    this.flexGrow,
  });

  final String title;
  final String? url;
  final String? js;
  final int type;
  final int width;
  final String kindType;
  final String? action;
  final List<String> chars;
  final String? defaultValue;
  final String? viewName;
  final double? flexBasisPercent;
  final double? flexGrow;

  bool get hasUrl => url != null && url!.trim().isNotEmpty;
  bool get hasJs => js != null && js!.trim().isNotEmpty;
  bool get hasAction => action != null && action!.trim().isNotEmpty;
  bool get isWebView => type == 1 && (hasUrl || hasJs);

  bool get isPureJsUrl {
    final raw = url?.trim() ?? '';
    if (raw.isEmpty) {
      return false;
    }
    if (raw.startsWith('{{') && raw.endsWith('}}')) {
      final inner = raw.substring(2, raw.length - 2).trim();
      if (inner.isNotEmpty &&
          inner != 'page' &&
          inner != 'key' &&
          (inner.contains('(') ||
              inner.contains('java.') ||
              inner.contains(';'))) {
        return true;
      }
    }
    final lower = raw.toLowerCase();
    return (lower.startsWith('@js:') || lower.contains('<js>')) &&
        (lower.contains('startbrowser') ||
            lower.contains('open(') ||
            lower.contains('toast('));
  }

  String get normalizedKindType => kindType.trim().toLowerCase();
  bool get isSelectControl =>
      normalizedKindType == 'select' || (type == 2 && chars.isNotEmpty);
  bool get isTextControl => normalizedKindType == 'text' || type == 3;
  bool get isToggleControl => normalizedKindType == 'toggle';
  bool get isActionButton =>
      normalizedKindType == 'button' || type == 4 || isPureJsUrl;
  bool get isSpacer =>
      !hasUrl &&
      !hasAction &&
      !hasJs &&
      RegExp(r'^[-─=*_\s]+$').hasMatch(title.trim());
  bool get isInteractiveControl =>
      isActionButton ||
      isToggleControl ||
      isSelectControl ||
      isTextControl ||
      isWebView ||
      (!hasUrl && (hasAction || hasJs));
  bool get isContentCategory => hasUrl && !isInteractiveControl;
  bool get isSectionHeader => !hasUrl && !isInteractiveControl && !isSpacer;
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
