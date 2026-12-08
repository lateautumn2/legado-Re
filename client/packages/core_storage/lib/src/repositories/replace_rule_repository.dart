import 'package:core_domain/core_domain.dart';

abstract interface class ReplaceRuleRepository {
  Future<List<ReplaceRule>> listRules();
  Future<void> upsertRule(ReplaceRule rule);
  Future<void> setEnabled(String id, {required bool enabled});
  Future<void> removeRule(String id);
}

class InMemoryReplaceRuleRepository implements ReplaceRuleRepository {
  InMemoryReplaceRuleRepository({List<ReplaceRule>? initialRules})
      : _rules = List<ReplaceRule>.from(initialRules ?? const <ReplaceRule>[]);

  final List<ReplaceRule> _rules;

  @override
  Future<List<ReplaceRule>> listRules() async =>
      List<ReplaceRule>.unmodifiable(_rules);

  @override
  Future<void> upsertRule(ReplaceRule rule) async {
    final idx = _rules.indexWhere((r) => r.id == rule.id);
    if (idx >= 0) {
      _rules[idx] = rule;
    } else {
      _rules.insert(0, rule);
    }
  }

  @override
  Future<void> setEnabled(String id, {required bool enabled}) async {
    final idx = _rules.indexWhere((r) => r.id == id);
    if (idx >= 0) {
      _rules[idx] = _rules[idx].copyWith(enabled: enabled);
    }
  }

  @override
  Future<void> removeRule(String id) async {
    _rules.removeWhere((r) => r.id == id);
  }
}
