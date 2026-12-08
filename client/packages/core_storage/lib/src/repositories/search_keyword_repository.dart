import 'package:core_domain/core_domain.dart';

abstract interface class SearchKeywordRepository {
  Future<List<SearchKeyword>> listKeywords({int limit = 30});
  Future<void> recordKeyword(String word);
  Future<void> removeKeyword(String word);
  Future<void> clearAll();
}

class InMemorySearchKeywordRepository implements SearchKeywordRepository {
  InMemorySearchKeywordRepository({List<SearchKeyword>? initialKeywords})
      : _keywords = List<SearchKeyword>.from(
          initialKeywords ?? const <SearchKeyword>[],
        );

  final List<SearchKeyword> _keywords;

  @override
  Future<List<SearchKeyword>> listKeywords({int limit = 30}) async {
    final sorted = List<SearchKeyword>.from(_keywords)
      ..sort((a, b) => b.lastUseTime.compareTo(a.lastUseTime));
    if (sorted.length > limit) {
      return List<SearchKeyword>.unmodifiable(sorted.sublist(0, limit));
    }
    return List<SearchKeyword>.unmodifiable(sorted);
  }

  @override
  Future<void> recordKeyword(String word) async {
    final trimmed = word.trim();
    if (trimmed.isEmpty) {
      return;
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    final idx = _keywords.indexWhere((item) => item.word == trimmed);
    if (idx >= 0) {
      final existing = _keywords[idx];
      _keywords[idx] = SearchKeyword(
        word: trimmed,
        usage: existing.usage + 1,
        lastUseTime: now,
      );
    } else {
      _keywords.add(
        SearchKeyword(word: trimmed, usage: 1, lastUseTime: now),
      );
    }
  }

  @override
  Future<void> removeKeyword(String word) async {
    _keywords.removeWhere((item) => item.word == word);
  }

  @override
  Future<void> clearAll() async {
    _keywords.clear();
  }
}
