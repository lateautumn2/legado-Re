import 'package:core_domain/core_domain.dart';

abstract interface class BookRepository {
  Future<List<Book>> listBooks();
  Future<Book?> getBookById(String id);
  Future<void> upsertBook(Book book);
  Future<void> removeBook(String id);
  Future<void> updateReadingPosition({
    required String bookId,
    required int chapterIndex,
    required String chapterTitle,
    required int pageIndex,
    required double progress,
    required int lastReadAtEpochMs,
  });
}

class InMemoryBookRepository implements BookRepository {
  InMemoryBookRepository({List<Book>? initialBooks})
      : _books = List<Book>.from(initialBooks ?? defaultSeedBooks);

  final List<Book> _books;

  List<Book> get snapshot => List<Book>.unmodifiable(_books);

  static const List<Book> defaultSeedBooks = <Book>[
    Book(
      id: 'book-santi',
      title: '三体全集',
      author: '刘慈欣',
      mediaType: BookMediaType.epub,
      originName: '本地 EPUB',
      latestChapterTitle: '第 3 章 黑暗森林的注脚',
      currentChapterIndex: 0,
      currentChapterTitle: '第 1 章 科学边界',
      totalChapters: 3,
      progress: 0.0,
      lastReadAtEpochMs: 1765000000000,
      wordCount: 3600,
      isLocal: true,
    ),
    Book(
      id: 'book-guimi',
      title: '诡秘之主',
      author: '爱潜水的乌贼',
      mediaType: BookMediaType.text,
      originUrl: 'https://source.demo/qidian-mirror',
      originName: '精选书源 A',
      latestChapterTitle: '第 1430 章 愚者',
      currentChapterIndex: 0,
      currentChapterTitle: '第 1 章 绯红',
      totalChapters: 2,
      progress: 0.0,
      lastReadAtEpochMs: 1764980000000,
      wordCount: 2400,
    ),
    Book(
      id: 'book-changan',
      title: '长安的荔枝',
      author: '马伯庸',
      mediaType: BookMediaType.text,
      originName: '本地 TXT',
      latestChapterTitle: '尾声 归途',
      currentChapterIndex: 0,
      currentChapterTitle: '第 1 章 荔枝使',
      totalChapters: 2,
      progress: 0.0,
      lastReadAtEpochMs: 1764960000000,
      wordCount: 1800,
      isLocal: true,
    ),
    Book(
      id: 'manga-yiren',
      title: '镖人',
      author: '许先哲',
      mediaType: BookMediaType.manga,
      originUrl: 'https://source.demo/manga-hub',
      originName: '漫画图源',
      latestChapterTitle: '第 128 话 长安暗流',
      currentChapterIndex: 89,
      currentChapterTitle: '第 90 话 大漠行',
      totalChapters: 128,
      progress: 0.70,
      lastReadAtEpochMs: 1764920000000,
    ),
    Book(
      id: 'audio-ming',
      title: '明朝那些事儿 (有声精读)',
      author: '当年明月',
      mediaType: BookMediaType.audio,
      originUrl: 'https://source.demo/audio-fm',
      originName: '听书源',
      latestChapterTitle: '第 7 部 帝国落日',
      currentChapterIndex: 0,
      currentChapterTitle: '第 1 集 童年',
      totalChapters: 2,
      progress: 0.0,
      lastReadAtEpochMs: 1764900000000,
    ),
    Book(
      id: 'video-poetry',
      title: '中国通史纪录精选',
      author: '文史讲堂',
      mediaType: BookMediaType.video,
      originUrl: 'https://source.demo/video-clean',
      originName: '纯净视频源',
      latestChapterTitle: '第 100 集 百年沧桑',
      currentChapterIndex: 11,
      currentChapterTitle: '第 12 集 贞观之治',
      totalChapters: 100,
      progress: 0.12,
      lastReadAtEpochMs: 1764880000000,
    ),
  ];

  @override
  Future<List<Book>> listBooks() async => List<Book>.unmodifiable(_books);

  @override
  Future<Book?> getBookById(String id) async {
    for (final book in _books) {
      if (book.id == id) {
        return book;
      }
    }
    return null;
  }

  @override
  Future<void> upsertBook(Book book) async {
    final index = _books.indexWhere((item) => item.id == book.id);
    if (index >= 0) {
      _books[index] = book;
    } else {
      _books.insert(0, book);
    }
  }

  @override
  Future<void> removeBook(String id) async {
    _books.removeWhere((item) => item.id == id);
  }

  @override
  Future<void> updateReadingPosition({
    required String bookId,
    required int chapterIndex,
    required String chapterTitle,
    required int pageIndex,
    required double progress,
    required int lastReadAtEpochMs,
  }) async {
    final index = _books.indexWhere((item) => item.id == bookId);
    if (index < 0) {
      return;
    }
    _books[index] = _books[index].copyWith(
      currentChapterIndex: chapterIndex,
      currentChapterTitle: chapterTitle,
      currentPageIndex: pageIndex,
      progress: progress,
      lastReadAtEpochMs: lastReadAtEpochMs,
    );
  }
}
