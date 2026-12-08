import 'package:core_domain/core_domain.dart';

abstract interface class BookmarkRepository {
  Future<List<Bookmark>> listBookmarks(String bookId);
  Future<List<Bookmark>> listAllBookmarks();
  Future<void> addBookmark(Bookmark bookmark);
  Future<void> removeBookmark(String id);
}

class InMemoryBookmarkRepository implements BookmarkRepository {
  InMemoryBookmarkRepository({List<Bookmark>? initialBookmarks})
      : _bookmarks = List<Bookmark>.from(initialBookmarks ?? const <Bookmark>[]);

  final List<Bookmark> _bookmarks;

  @override
  Future<List<Bookmark>> listBookmarks(String bookId) async {
    final filtered = _bookmarks
        .where((item) => item.bookId == bookId)
        .toList(growable: false);
    filtered.sort(
      (a, b) => b.createdAtEpochMs.compareTo(a.createdAtEpochMs),
    );
    return filtered;
  }

  @override
  Future<List<Bookmark>> listAllBookmarks() async {
    final sorted = List<Bookmark>.from(_bookmarks);
    sorted.sort(
      (a, b) => b.createdAtEpochMs.compareTo(a.createdAtEpochMs),
    );
    return List<Bookmark>.unmodifiable(sorted);
  }

  @override
  Future<void> addBookmark(Bookmark bookmark) async {
    _bookmarks.removeWhere((item) => item.id == bookmark.id);
    _bookmarks.add(bookmark);
  }

  @override
  Future<void> removeBookmark(String id) async {
    _bookmarks.removeWhere((item) => item.id == id);
  }
}
