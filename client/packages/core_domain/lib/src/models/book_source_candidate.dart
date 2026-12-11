import 'package:core_domain/src/models/book.dart';

enum ChangeSourceMatch {
  exact('匹配书籍'),
  differentAuthor('不同作者'),
  similarTitle('相似名称');

  const ChangeSourceMatch(this.label);

  final String label;
}

class BookSourceCandidate {
  const BookSourceCandidate({
    required this.bookUrl,
    required this.sourceUrl,
    required this.sourceName,
    this.title = '',
    this.author = '',
    this.coverUrl,
    this.latestChapter = '',
    this.intro = '',
  });

  final String bookUrl;
  final String sourceUrl;
  final String sourceName;
  final String title;
  final String author;
  final String? coverUrl;
  final String latestChapter;
  final String intro;

  bool isCurrentFor(Book book) {
    final currentSource = book.sourceUrl.trim();
    final sourceMatches = currentSource.isNotEmpty
        ? currentSource == sourceUrl.trim()
        : book.originName.trim().isNotEmpty &&
              book.originName.trim() == sourceName.trim();
    if (!sourceMatches) return false;
    final currentUrl = book.bookUrl.trim().isNotEmpty
        ? book.bookUrl
        : book.originUrl;
    return _canonicalUrl(currentUrl) == _canonicalUrl(bookUrl) ||
        (book.bookUrl.trim().isEmpty &&
            _canonicalUrl(currentUrl) == _canonicalUrl(sourceUrl));
  }

  ChangeSourceMatch? matchFor(Book book) {
    final expected = normalize(book.title);
    final found = normalize(title.trim().isEmpty ? book.title : title);
    if (expected.isEmpty || found.isEmpty) return null;
    if (expected != found) {
      return _similar(expected, found) ? ChangeSourceMatch.similarTitle : null;
    }
    final expectedAuthor = _authorKey(book.author);
    final foundAuthor = _authorKey(author);
    return expectedAuthor.isNotEmpty && expectedAuthor == foundAuthor
        ? ChangeSourceMatch.exact
        : ChangeSourceMatch.differentAuthor;
  }

  static String _canonicalUrl(String raw) {
    final value = raw.trim();
    final uri = Uri.tryParse(value);
    return uri == null ? value : uri.removeFragment().toString();
  }

  static final _punctuation = RegExp(r'[\p{P}\p{Z}\s]+', unicode: true);

  static String normalize(String value) => String.fromCharCodes(
    value.runes.map(
      (rune) => rune >= 0xff01 && rune <= 0xff5e ? rune - 0xfee0 : rune,
    ),
  ).toLowerCase().replaceAll(_punctuation, '');

  static String _authorKey(String value) {
    var author = normalize(
      value.trim().replaceFirst(
        RegExp(r'^(?:作者\s*[:：]|by\s+)\s*', caseSensitive: false),
        '',
      ),
    );
    if (author.isEmpty ||
        const ['未知作者', '未知', '佚名', '匿名', 'unknown'].contains(author)) {
      author = '';
    }
    return author;
  }

  static bool _similar(String a, String b) {
    final shorter = a.length <= b.length ? a : b;
    final longer = a.length <= b.length ? b : a;
    if (shorter.length < 2) return false;
    if (shorter.length * 2 >= longer.length && longer.contains(shorter)) {
      return true;
    }
    if (shorter.length < 3 || longer.length > 96) return false;
    final allowance = shorter.length ~/ 4 + 1;
    if (longer.length - shorter.length > allowance) return false;
    var previous = List<int>.generate(longer.length + 1, (index) => index);
    for (var i = 1; i <= shorter.length; i++) {
      final next = <int>[i];
      for (var j = 1; j <= longer.length; j++) {
        final substitute =
            previous[j - 1] +
            (shorter.codeUnitAt(i - 1) == longer.codeUnitAt(j - 1) ? 0 : 1);
        final insert = next[j - 1] + 1;
        final delete = previous[j] + 1;
        next.add(
          substitute < insert
              ? (substitute < delete ? substitute : delete)
              : (insert < delete ? insert : delete),
        );
      }
      previous = next;
    }
    return previous.last <= allowance;
  }
}
