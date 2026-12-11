import 'dart:convert';

/// TXT heading rule in the 阅读 R / Legado JSON format.
class TxtTocRule {
  const TxtTocRule({
    required this.id,
    required this.name,
    required this.pattern,
    this.enabled = true,
    this.example = '',
    this.order = 0,
  });

  final int id;
  final String name;
  final String pattern;
  final bool enabled;
  final String example;
  final int order;

  bool get isFallback => id == -100 && pattern.isEmpty;

  static final List<TxtTocRule> defaults = decode(_legacyDefaults);

  factory TxtTocRule.fromJson(Map<String, Object?> json) {
    final name = json['name'];
    final pattern = json['rule'];
    final id = json['id'];
    if (name is! String || name.trim().isEmpty || pattern is! String) {
      throw const FormatException('规则缺少名称或正则表达式');
    }
    final replacement = json['replacement'];
    if (replacement is String && replacement.trim().isNotEmpty) {
      throw const FormatException('暂不支持带 JavaScript 标题替换的目录规则');
    }
    final flag = json['enable'];
    final order = json['serialNumber'];
    final rule = TxtTocRule(
      id: id is num ? id.toInt() : 0,
      name: name.trim(),
      pattern: pattern,
      enabled: flag is bool
          ? flag
          : flag != 0 && flag != 'false' && flag != '0',
      example: json['example'] is String ? json['example'] as String : '',
      order: order is num ? order.toInt() : 0,
    );
    if (!rule.isFallback) compile(rule.pattern);
    return rule;
  }

  static RegExp compile(String pattern) {
    if (pattern.trim().isEmpty || pattern.length > 4096) {
      throw const FormatException('正则表达式不能为空，且不能超过 4096 个字符');
    }
    var expr = pattern;
    var ignoreCase = false;
    var dotAll = false;
    final flags = RegExp(r'^\(\?([ims]+)\)');
    while (true) {
      final m = flags.firstMatch(expr);
      if (m == null) break;
      ignoreCase |= m.group(1)!.contains('i');
      dotAll |= m.group(1)!.contains('s');
      expr = expr.substring(m.end);
    }
    if (expr.trim().isEmpty) throw const FormatException('缺少正则表达式');
    try {
      return RegExp(
        expr,
        multiLine: true,
        caseSensitive: !ignoreCase,
        dotAll: dotAll,
      );
    } on FormatException {
      throw const FormatException('正则表达式语法无效或不受支持');
    }
  }

  static List<TxtTocRule> decode(String raw) {
    if (raw.length > 1024 * 1024) {
      throw const FormatException('目录规则 JSON 超过 1 MiB');
    }
    final text = raw.startsWith('\uFEFF') ? raw.substring(1) : raw;
    final value = jsonDecode(text);
    final items = value is List ? value : [value];
    if (items.length > 256) {
      throw const FormatException('一次最多导入 256 条规则');
    }
    final rules = <TxtTocRule>[];
    for (final (index, row) in items.indexed) {
      try {
        if (row is! Map<String, Object?>) {
          throw const FormatException('需要 JSON 对象');
        }
        rules.add(TxtTocRule.fromJson(row));
      } on FormatException catch (error) {
        throw FormatException('第 ${index + 1} 条：${error.message}');
      }
    }
    return List.unmodifiable(rules);
  }

  TxtTocRule copyWith({
    int? id,
    String? name,
    String? pattern,
    bool? enabled,
    String? example,
    int? order,
  }) => TxtTocRule(
    id: id ?? this.id,
    name: name ?? this.name,
    pattern: pattern ?? this.pattern,
    enabled: enabled ?? this.enabled,
    example: example ?? this.example,
    order: order ?? this.order,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'rule': pattern,
    'enable': enabled,
    'example': example,
    'serialNumber': order,
  };

  @override
  bool operator ==(Object other) =>
      other is TxtTocRule &&
      other.id == id &&
      other.name == name &&
      other.pattern == pattern &&
      other.enabled == enabled &&
      other.example == example &&
      other.order == order;

  @override
  int get hashCode => Object.hash(id, name, pattern, enabled, example, order);
}

// Bundled from the existing legacy Android app's defaultData/txtTocRule.json.
const _legacyDefaults = r'''
[
  {
    "id": -1,
    "enable": true,
    "name": "目录(去空白)",
    "rule": "(?<=[　\\s])(?:序章|楔子|正文(?!完|结)|终章|后记|尾声|番外|第\\s{0,4}[\\d〇零一二两三四五六七八九十百千万壹贰叁肆伍陆柒捌玖拾佰仟]+?\\s{0,4}(?:章|节(?!课)|卷|集(?![合和]))).{0,30}$",
    "example": "第一章 假装第一章前面有空白但我不要",
    "serialNumber": 0
  },
  {
    "id": -2,
    "enable": true,
    "name": "目录",
    "rule": "^[ 　\\t]{0,4}(?:序章|楔子|正文(?!完|结)|终章|后记|尾声|番外|第\\s{0,4}[\\d〇零一二两三四五六七八九十百千万壹贰叁肆伍陆柒捌玖拾佰仟]+?\\s{0,4}(?:章|节(?!课)|卷|集(?![合和])|部(?![分赛游])|篇(?!张))).{0,30}$",
    "example": "第一章 标准的粤语就是这样",
    "serialNumber": 1
  },
  {
    "id": -3,
    "enable": false,
    "name": "目录(匹配简介)",
    "rule": "(?<=[　\\s])(?:(?:内容|文章)?简介|文案|前言|序章|楔子|正文(?!完|结)|终章|后记|尾声|番外|第\\s{0,4}[\\d〇零一二两三四五六七八九十百千万壹贰叁肆伍陆柒捌玖拾佰仟]+?\\s{0,4}(?:章|节(?!课)|卷|集(?![合和])|部(?![分赛游])|回(?![合来事去])|场(?![和合比电是])|篇(?!张))).{0,30}$",
    "example": "简介 老夫诸葛村夫",
    "serialNumber": 2
  },
  {
    "id": -4,
    "enable": false,
    "name": "目录(古典、轻小说备用)",
    "rule": "^[ 　\\t]{0,4}(?:序章|楔子|正文(?!完|结)|终章|后记|尾声|番外|第\\s{0,4}[\\d〇零一二两三四五六七八九十百千万壹贰叁肆伍陆柒捌玖拾佰仟]+?\\s{0,4}(?:章|节(?!课)|卷|集(?![合和])|部(?![分赛游])|回(?![合来事去])|场(?![和合比电是])|话|篇(?!张))).{0,30}$",
    "example": "第一章 比上面只多了回和话",
    "serialNumber": 3
  },
  {
    "id": -5,
    "enable": false,
    "name": "数字(纯数字标题)",
    "rule": "(?<=[　\\s])\\d+\\.?[ 　\\t]{0,4}$",
    "example": "12",
    "serialNumber": 4
  },
  {
    "id": -6,
    "enable": false,
    "name": "大写数字(纯数字标题)",
    "rule": "(?<=[　\\s])[零一二两三四五六七八九十百千万壹贰叁肆伍陆柒捌玖拾佰仟]{1,12}[ 　\\t]{0,4}$",
    "example": "一百七十",
    "serialNumber": 5
  },
  {
    "id": -7,
    "enable": false,
    "name": "数字混合(纯数字标题)",
    "rule": "(?<=[　\\s])[零一二两三四五六七八九十百千万壹贰叁肆伍陆柒捌玖拾佰仟\\d]{1,12}[ 　\\t]{0,4}$",
    "example": "12\n一百七十",
    "serialNumber": 6
  },
  {
    "id": -8,
    "enable": true,
    "name": "数字 分隔符 标题名称",
    "rule": "^[ 　\\t]{0,4}\\d{1,5}[:：,.， 、_—\\-].{1,30}$",
    "example": "1、这个就是标题",
    "serialNumber": 7
  },
  {
    "id": -9,
    "enable": true,
    "name": "大写数字 分隔符 标题名称",
    "rule": "^[ 　\\t]{0,4}(?:序章|楔子|正文(?!完|结)|终章|后记|尾声|番外|[零一二两三四五六七八九十百千万壹贰叁肆伍陆柒捌玖拾佰仟]{1,8}章?)[ 、_—\\-].{1,30}$",
    "example": "一、只有前面的数字有差别\n二十四章 我瞎编的标题",
    "serialNumber": 8
  },
  {
    "id": -10,
    "enable": false,
    "name": "数字混合 分隔符 标题名称",
    "rule": "^[ 　\\t]{0,4}(?:序章|楔子|正文(?!完|结)|终章|后记|尾声|番外|[零一二两三四五六七八九十百千万壹贰叁肆伍陆柒捌玖拾佰仟]{1,8}章?[ 、_—\\-]|\\d{1,5}章?[:：,.， 、_—\\-]).{0,30}$",
    "example": "1、人参公鸡\n二百二十章 boy next door",
    "serialNumber": 9
  },
  {
    "id": -11,
    "enable": true,
    "name": "正文 标题/序号",
    "rule": "^[ 　\\t]{0,4}正文[ 　]{1,4}.{0,20}$",
    "example": "正文 我奶常山赵子龙",
    "serialNumber": 10
  },
  {
    "id": -12,
    "enable": true,
    "name": "Chapter/Section/Part/Episode 序号 标题",
    "rule": "^[ 　\\t]{0,4}(?:[Cc]hapter|[Ss]ection|[Pp]art|ＰＡＲＴ|[Nn][oO][.、]|[Ee]pisode|(?:内容|文章)?简介|文案|前言|序章|楔子|正文(?!完|结)|终章|后记|尾声|番外)\\s{0,4}\\d{1,4}.{0,30}$",
    "example": "Chapter 1 MyGrandmaIsNB",
    "serialNumber": 11
  },
  {
    "id": -13,
    "enable": false,
    "name": "Chapter(去简介)",
    "rule": "^[ 　\\t]{0,4}(?:[Cc]hapter|[Ss]ection|[Pp]art|ＰＡＲＴ|[Nn][Oo]\\.|[Ee]pisode)\\s{0,4}\\d{1,4}.{0,30}$",
    "example": "Chapter 1 MyGrandmaIsNB",
    "serialNumber": 12
  },
  {
    "id": -14,
    "enable": true,
    "name": "特殊符号 序号 标题",
    "rule": "(?<=[\\s　])[【〔〖「『〈［\\[](?:第|[Cc]hapter)[\\d零一二两三四五六七八九十百千万壹贰叁肆伍陆柒捌玖拾佰仟]{1,10}[章节].{0,20}$",
    "example": "【第一章 后面的符号可以没有",
    "serialNumber": 13
  },
  {
    "id": -15,
    "enable": false,
    "name": "特殊符号 标题(成对)",
    "rule": "(?<=[\\s　]{0,4})(?:[\\[〈「『〖〔《（【\\(].{1,30}[\\)】）》〕〗』」〉\\]]?|(?:内容|文章)?简介|文案|前言|序章|楔子|正文(?!完|结)|终章|后记|尾声|番外)[ 　]{0,4}$",
    "example": "『加个直角引号更专业』\n(11)我奶常山赵子聋",
    "serialNumber": 14
  },
  {
    "id": -16,
    "enable": true,
    "name": "特殊符号 标题(单个)",
    "rule": "(?<=[\\s　]{0,4})(?:[☆★✦✧].{1,30}|(?:内容|文章)?简介|文案|前言|序章|楔子|正文(?!完|结)|终章|后记|尾声|番外)[ 　]{0,4}$",
    "example": "☆、晋江作者最喜欢的格式",
    "serialNumber": 15
  },
  {
    "id": -17,
    "enable": true,
    "name": "章/卷 序号 标题",
    "rule": "^[ \\t　]{0,4}(?:(?:内容|文章)?简介|文案|前言|序章|楔子|正文(?!完|结)|终章|后记|尾声|番外|[卷章][\\d零一二两三四五六七八九十百千万壹贰叁肆伍陆柒捌玖拾佰仟]{1,8})[ 　]{0,4}.{0,30}$",
    "example": "卷五 开源盛世",
    "serialNumber": 16
  },
  {
    "id": -18,
    "enable": false,
    "name": "顶格标题",
    "rule": "^\\S.{1,20}$",
    "example": "20字以内顶格写的都是标题",
    "serialNumber": 17
  },
  {
    "id": -19,
    "enable": false,
    "name": "双标题(前向)",
    "rule": "(?m)(?<=[ \\t　]{0,4})第[\\d〇零一二两三四五六七八九十百千万壹贰叁肆伍陆柒捌玖拾佰仟]{1,8}章.{0,30}$(?=[\\s　]{0,8}第[\\d零一二两三四五六七八九十百千万壹贰叁肆伍陆柒捌玖拾佰仟]{1,8}章)",
    "example": "第一章 真正的标题\n第一章 这个不要",
    "serialNumber": 18
  },
  {
    "id": -20,
    "enable": false,
    "name": "双标题(后向)",
    "rule": "(?m)(?<=[ \\t　]{0,4}第[\\d〇零一二两三四五六七八九十百千万壹贰叁肆伍陆柒捌玖拾佰仟]{1,8}章.{0,30}$[\\s　]{0,8})第[\\d零一二两三四五六七八九十百千万壹贰叁肆伍陆柒捌玖拾佰仟]{1,8}章.{0,30}$",
    "example": "第一章 这个标题不要\n第一章真正的标题",
    "serialNumber": 19
  },
  {
    "id": -21,
    "enable": true,
    "name": "书名 括号 序号",
    "rule": "^[一-龥]{1,20}[ 　\\t]{0,4}[(（][\\d〇零一二两三四五六七八九十百千万壹贰叁肆伍陆柒捌玖拾佰仟]{1,8}[)）][ 　\\t]{0,4}$",
    "example": "标题后面数字有括号(12)",
    "serialNumber": 20
  },
  {
    "id": -22,
    "enable": true,
    "name": "书名 序号",
    "rule": "^[一-龥]{1,20}[ 　\\t]{0,4}[\\d〇零一二两三四五六七八九十百千万壹贰叁肆伍陆柒捌玖拾佰仟]{1,8}[ 　\\t]{0,4}$",
    "example": "标题后面数字没有括号124",
    "serialNumber": 21
  },
  {
    "id": -23,
    "enable": false,
    "name": "特定字符 标题 特定符号",
    "rule": "(?<=\\={3,6}).{1,40}?(?=\\=)",
    "example": "===起这种标题干什么===",
    "serialNumber": 22
  },
  {
    "id": -24,
    "enable": true,
    "name": "字数分割 分节阅读",
    "rule": "(?<=[ 　\\t]{0,4})(?:.{0,15}分[页节章段]阅读[-_ ]|第\\s{0,4}[\\d零一二两三四五六七八九十百千万]{1,6}\\s{0,4}[页节]).{0,30}$",
    "example": "分节|分页|分段阅读\n第一页",
    "serialNumber": 23
  },
  {
    "id": -25,
    "enable": false,
    "name": "通用规则",
    "rule": "(?im)^.{0,6}(?:[引楔]子|正文(?!完|结)|[引序前]言|[序终]章|扉页|[上中下][部篇卷]|卷首语|后记|尾声|番外|={2,4}|第\\s{0,4}[\\d〇零一二两三四五六七八九十百千万壹贰叁肆伍陆柒捌玖拾佰仟]+?\\s{0,4}(?:章|节(?!课)|卷|页[、 　]|集(?![合和])|部(?![分是门落])|篇(?!张))).{0,40}$|^.{0,6}[\\d〇零一二两三四五六七八九十百千万壹贰叁肆伍陆柒捌玖拾佰仟a-z]{1,8}[、. 　].{0,20}$",
    "example": "激进规则,适配更多非常用格式",
    "serialNumber": 24
  },
  {
    "id": -100,
    "enable": false,
    "name": "默认分章规则",
    "rule": "",
    "example": "兜底规则，请勿改动此内容",
    "serialNumber": 99
  }
]
''';
