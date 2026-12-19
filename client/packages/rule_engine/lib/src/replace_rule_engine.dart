import 'package:core_domain/core_domain.dart';

class ReplaceRuleEngine {
  const ReplaceRuleEngine();

  static final Map<String, RegExp> _regexCache = <String, RegExp>{};
  static const int _maxCachedRegexes = 128;

  static RegExp _compileCached(String pattern) {
    final existing = _regexCache.remove(pattern);
    if (existing != null) {
      _regexCache[pattern] = existing;
      return existing;
    }
    final compiled = RegExp(pattern, multiLine: true);
    if (_regexCache.length >= _maxCachedRegexes) {
      _regexCache.remove(_regexCache.keys.first);
    }
    _regexCache[pattern] = compiled;
    return compiled;
  }

  String apply(
    String content,
    List<ReplaceRule> rules, {
    String? bookTitle,
    String? sourceUrl,
  }) {
    if (content.isEmpty || rules.isEmpty) {
      return content;
    }

    var result = content;
    for (final rule in rules) {
      if (!rule.enabled || rule.pattern.isEmpty) {
        continue;
      }
      if (!_matchesScope(rule.scope, bookTitle: bookTitle, sourceUrl: sourceUrl)) {
        continue;
      }
      if (rule.isRegex) {
        try {
          result = result.replaceAll(_compileCached(rule.pattern), rule.replacement);
        } catch (_) {
          // Skip invalid regex rules without interrupting reading.
        }
      } else {
        result = result.replaceAll(rule.pattern, rule.replacement);
      }
    }
    return result;
  }

  bool _matchesScope(
    String scope, {
    String? bookTitle,
    String? sourceUrl,
  }) {
    final trimmed = scope.trim();
    if (trimmed.isEmpty) {
      return true;
    }
    final tokens = trimmed
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList(growable: false);
    if (tokens.isEmpty) {
      return true;
    }
    for (final token in tokens) {
      if (bookTitle != null && bookTitle.contains(token)) {
        return true;
      }
      if (sourceUrl != null && sourceUrl.contains(token)) {
        return true;
      }
    }
    return false;
  }
}
