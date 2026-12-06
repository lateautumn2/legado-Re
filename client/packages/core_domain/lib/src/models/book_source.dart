enum BookSourceType {
  text,
  audio,
  manga,
  video,
}

enum SourceExecutionPolicy {
  localOnly,
  preferLocalFallbackRemote,
  remoteOnly,
}

class BookSource {
  const BookSource({
    required this.url,
    required this.name,
    this.group = '默认',
    this.type = BookSourceType.text,
    this.enabled = true,
    this.enabledExplore = true,
    this.executionPolicy = SourceExecutionPolicy.preferLocalFallbackRemote,
    this.weight = 0,
    this.comment = '',
  });

  final String url;
  final String name;
  final String group;
  final BookSourceType type;
  final bool enabled;
  final bool enabledExplore;
  final SourceExecutionPolicy executionPolicy;
  final int weight;
  final String comment;

  BookSource copyWith({
    String? url,
    String? name,
    String? group,
    BookSourceType? type,
    bool? enabled,
    bool? enabledExplore,
    SourceExecutionPolicy? executionPolicy,
    int? weight,
    String? comment,
  }) {
    return BookSource(
      url: url ?? this.url,
      name: name ?? this.name,
      group: group ?? this.group,
      type: type ?? this.type,
      enabled: enabled ?? this.enabled,
      enabledExplore: enabledExplore ?? this.enabledExplore,
      executionPolicy: executionPolicy ?? this.executionPolicy,
      weight: weight ?? this.weight,
      comment: comment ?? this.comment,
    );
  }
}

class ReplaceRule {
  const ReplaceRule({
    required this.id,
    required this.name,
    required this.pattern,
    this.replacement = '',
    this.isRegex = true,
    this.enabled = true,
    this.scope = '',
  });

  final String id;
  final String name;
  final String pattern;
  final String replacement;
  final bool isRegex;
  final bool enabled;
  final String scope;
}
