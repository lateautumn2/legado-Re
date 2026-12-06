import 'package:core_domain/core_domain.dart';

abstract interface class BookRepository {
  Future<List<Book>> listBooks();
  Future<Book?> getBookById(String id);
  Future<void> upsertBook(Book book);
  Future<void> removeBook(String id);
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
      latestChapterTitle: '第 3 卷 死神永生 - 时间之外的往事',
      currentChapterIndex: 18,
      currentChapterTitle: '第 19 章 广播纪元',
      totalChapters: 64,
      progress: 0.34,
      lastReadAtEpochMs: 1765000000000,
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
      currentChapterIndex: 512,
      currentChapterTitle: '第 513 章 迷雾海',
      totalChapters: 1430,
      progress: 0.36,
      lastReadAtEpochMs: 1764980000000,
    ),
    Book(
      id: 'book-changan',
      title: '长安的荔枝',
      author: '马伯庸',
      mediaType: BookMediaType.text,
      originName: '本地 TXT',
      latestChapterTitle: '尾声 归途',
      currentChapterIndex: 8,
      currentChapterTitle: '第 9 章 驿站转运',
      totalChapters: 14,
      progress: 0.62,
      lastReadAtEpochMs: 1764960000000,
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
      currentChapterIndex: 24,
      currentChapterTitle: '第 25 集 土木堡之变',
      totalChapters: 96,
      progress: 0.25,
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
      _books.add(book);
    }
  }

  @override
  Future<void> removeBook(String id) async {
    _books.removeWhere((item) => item.id == id);
  }
}
