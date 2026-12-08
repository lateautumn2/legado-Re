import 'package:core_domain/core_domain.dart';

class ReplaceRuleEngine {
  const ReplaceRuleEngine();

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
          final regex = RegExp(rule.pattern, multiLine: true);
          result = result.replaceAll(regex, rule.replacement);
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
