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
      : _books = List<Book>.from(initialBooks ?? const <Book>[]);

  final List<Book> _books;

  List<Book> get snapshot => List<Book>.unmodifiable(_books);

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
