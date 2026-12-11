import 'dart:convert';

/// A Reading R dictionary rule. Script rules can be stored but not executed.
class DictionaryRule {
  const DictionaryRule({
    required this.name,
    required this.urlRule,
    this.showRule = '',
    this.enabled = true,
    this.sortNumber = 0,
  });

  final String name;
  final String urlRule;
  final String showRule;
  final bool enabled;
  final int sortNumber;

  static const maxJsonBytes = 1024 * 1024;
  static const maxRules = 256;

  static final _legacyScript = RegExp(
    r'@js:|<js\b|</js>|##',
    caseSensitive: false,
  );
  static final _placeholder = RegExp(r'\{\{([^}]+)\}\}');
  static final _key = RegExp(r'\{\{\s*key\s*\}\}');

  bool get isSupported {
    if (_legacyScript.hasMatch(urlRule) || _legacyScript.hasMatch(showRule)) {
      return false;
    }
    if (_placeholder.allMatches(urlRule).any((m) => m[1]!.trim() != 'key')) {
      return false;
    }
    const marker = 'legadorc-dictionary-query-value';
    final optionStart = urlRule.indexOf(',{');
    final rawUrl = optionStart < 0
        ? urlRule
        : urlRule.substring(0, optionStart);
    final url = Uri.tryParse(rawUrl.replaceAll(_key, marker));
    if (url == null || !isWebUrl(url) || url.authority.contains(marker)) {
      return false;
    }
    if (optionStart < 0) return _key.hasMatch(rawUrl);
    if (showRule.isEmpty) return false;
    try {
      final options = jsonDecode(urlRule.substring(optionStart + 1));
      if (options is! Map<String, dynamic>) return false;
      final method = options['method']?.toString().toUpperCase() ?? 'GET';
      if (method != 'GET' && method != 'POST') return false;
      if (options['webView']?.toString().toLowerCase() == 'true') return false;
      final body = options['body'];
      return _key.hasMatch(rawUrl) ||
          (method == 'POST' && body is String && _key.hasMatch(body));
    } on FormatException {
      return false;
    }
  }

  static bool isWebUrl(Uri uri) =>
      (uri.scheme == 'https' || uri.scheme == 'http') &&
      uri.host.isNotEmpty &&
      uri.userInfo.isEmpty;

  /// Browser-only rules admit a URL with no request options.
  Uri? browserUrl(String word) {
    if (!isSupported || urlRule.contains(',{')) return null;
    final uri = Uri.tryParse(
      urlRule.replaceAll(_key, Uri.encodeComponent(word)),
    );
    return uri != null && isWebUrl(uri) ? uri : null;
  }

  factory DictionaryRule.fromJson(Map<String, Object?> json) {
    final name = json['name'];
    final url = json['urlRule'];
    final show = json['showRule'];
    if (name is! String ||
        name.trim().isEmpty ||
        name.length > 100 ||
        url is! String ||
        url.trim().isEmpty ||
        url.length > 32768 ||
        (show != null && (show is! String || show.length > 32768))) {
      throw const FormatException('请填写有效的字典名称和查询地址');
    }
    return DictionaryRule(
      name: name.trim(),
      urlRule: url.trim(),
      showRule: (show as String?)?.trim() ?? '',
      enabled: json['enabled'] != false,
      sortNumber: json['sortNumber'] is num
          ? (json['sortNumber'] as num).toInt()
          : 0,
    );
  }

  static List<DictionaryRule> decode(String raw) {
    if (utf8.encode(raw).length > maxJsonBytes) {
      throw const FormatException('字典规则 JSON 超过 1 MiB');
    }
    final decoded = jsonDecode(raw.trim().replaceFirst(RegExp(r'^\uFEFF'), ''));
    final rows = decoded is List ? decoded : [decoded];
    if (rows.length > maxRules) throw const FormatException('字典规则最多 256 条');
    return List.unmodifiable(
      rows.map((entry) {
        if (entry is! Map<String, dynamic> ||
            (entry['sortNumber'] != null && entry['sortNumber'] is! num)) {
          throw const FormatException('不支持的字典规则 JSON 格式');
        }
        return DictionaryRule.fromJson(entry);
      }),
    );
  }

  Map<String, Object?> toJson() => {
    'name': name,
    'urlRule': urlRule,
    'showRule': showRule,
    'enabled': enabled,
    'sortNumber': sortNumber,
  };

  DictionaryRule copyWith({bool? enabled, int? sortNumber}) => DictionaryRule(
    name: name,
    urlRule: urlRule,
    showRule: showRule,
    enabled: enabled ?? this.enabled,
    sortNumber: sortNumber ?? this.sortNumber,
  );

  @override
  bool operator ==(Object other) =>
      other is DictionaryRule &&
      other.name == name &&
      other.urlRule == urlRule &&
      other.showRule == showRule &&
      other.enabled == enabled &&
      other.sortNumber == sortNumber;

  @override
  int get hashCode => Object.hash(name, urlRule, showRule, enabled, sortNumber);

  static const zdic = DictionaryRule(
    name: '汉典词典 (ZDIC)',
    urlRule: 'https://zdic.net/hans/{{key}}',
    showRule:
        '@css:#sense-jbjs@all||@css:#sense-xxjs .xxjs-item__def@all||@css:.basicmean@all',
  );

  /// Default sources always extract definitions in the reader.
  static const defaults = <DictionaryRule>[
    zdic,
    DictionaryRule(
      name: '海词中文',
      urlRule: 'https://hanyu.dict.cn/{{key}}',
      showRule: '@css:#ly .h_title@all||@css:#ly@all',
      sortNumber: 1,
    ),
    DictionaryRule(
      name: '海词英文',
      urlRule: 'https://dict.cn/{{key}}',
      showRule: '@css:.dict-basic-ul@all||@css:#dict-chart-basic@all',
      sortNumber: 2,
    ),
    DictionaryRule(
      name: 'Free Dictionary（英英）',
      urlRule: 'https://api.dictionaryapi.dev/api/v2/entries/en/{{key}}',
      showRule: r'$[*].meanings[*].definitions[*].definition',
      sortNumber: 3,
    ),
  ];

  /// Replace an untouched old preset; in a customized list only refresh
  /// matching, unedited built-ins. Keep names, switches and user order.
  static List<DictionaryRule> upgradeSavedDefaults(List<DictionaryRule> rules) {
    if (rules.length == _previousDefaults.length &&
        rules.indexed.every(
          (entry) => entry.$2 == _previousDefaults[entry.$1],
        )) {
      return defaults;
    }
    const replacementIndex = {0: 0, 2: 2, 3: 1, 4: 2};
    return List.unmodifiable([
      for (final rule in rules) _upgradeOne(rule, replacementIndex),
    ]);
  }

  static DictionaryRule _upgradeOne(
    DictionaryRule rule,
    Map<int, int> replacements,
  ) {
    for (final entry in replacements.entries) {
      final old = _previousDefaults[entry.key];
      if (old.name == rule.name &&
          old.urlRule == rule.urlRule &&
          old.showRule == rule.showRule) {
        final next = defaults[entry.value];
        return DictionaryRule(
          name: rule.name,
          urlRule: next.urlRule,
          showRule: next.showRule,
          enabled: rule.enabled,
          sortNumber: rule.sortNumber,
        );
      }
    }
    return rule;
  }

  static const _previousDefaults = <DictionaryRule>[
    DictionaryRule(
      name: '汉典词典 (ZDIC)',
      urlRule: 'https://www.zdic.net/hans/{{key}}',
    ),
    DictionaryRule(
      name: '百度汉语',
      urlRule: 'https://hanyu.baidu.com/s?wd={{key}}',
      sortNumber: 1,
    ),
    DictionaryRule(
      name: '海词词典 (Dict.cn)',
      urlRule: 'https://dict.cn/{{key}}',
      sortNumber: 2,
    ),
    DictionaryRule(
      name: '海词中文',
      urlRule: 'https://hanyu.dict.cn/{{key}}',
      showRule: '#cy@all',
      sortNumber: 3,
    ),
    DictionaryRule(
      name: '海词英文',
      urlRule: 'https://apii.dict.cn/mini.php?q={{key}}',
      showRule: 'tag.body@all',
      sortNumber: 4,
    ),
    DictionaryRule(
      name: '有道',
      urlRule:
          'https://m.youdao.com/translate,{"method":"POST","body":"inputtext={{key}}&type=AUTO"}',
      showRule: '#translateResult@text',
      sortNumber: 5,
    ),
    DictionaryRule(
      name: '哔哩',
      urlRule: 'https://search.bilibili.com/all?keyword={{key}}',
      sortNumber: 6,
    ),
  ];
}
