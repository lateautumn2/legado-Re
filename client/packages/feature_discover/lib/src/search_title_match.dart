/// A result appears in exactly one of these tabs, in priority order.
enum BookSearchMatch { exact, contains, fuzzy }

final _titleSeparators = RegExp(r'[\p{P}\p{Z}\s]+', unicode: true);

/// Fold casing, full-width Latin letters/digits, spacing and punctuation
/// without removing subtitle or author words.
String normalizeBookSearchText(String value) => String.fromCharCodes(
  value.runes.map(
    (code) => code >= 0xFF01 && code <= 0xFF5E ? code - 0xFEE0 : code,
  ),
).toLowerCase().replaceAll(_titleSeparators, '');

BookSearchMatch classifyBookSearchTitle(String title, String keyword) {
  final query = normalizeBookSearchText(keyword);
  final candidate = normalizeBookSearchText(title);
  if (query.isEmpty) return BookSearchMatch.fuzzy;
  if (candidate == query) return BookSearchMatch.exact;
  if (candidate.contains(query)) return BookSearchMatch.contains;
  // The source already returned this result for the query (for example,
  // approximate title, alternate words, or an author match).
  return BookSearchMatch.fuzzy;
}
