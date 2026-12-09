import 'dart:convert';

import 'package:core_domain/src/models/book.dart';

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

enum BookSourceFormat {
  legado,
  qysg,
}

Map<String, Object?> _decodeRuleMap(Object? raw) {
  if (raw is Map) {
    final result = <String, Object?>{};
    for (final entry in raw.entries) {
      if (entry.key is String) {
        result[entry.key as String] = entry.value;
      }
    }
    return result;
  }
  if (raw is String && raw.trim().startsWith('{')) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        final result = <String, Object?>{};
        for (final entry in decoded.entries) {
          if (entry.key is String) {
            result[entry.key as String] = entry.value;
          }
        }
        return result;
      }
    } catch (_) {
      return const <String, Object?>{};
    }
  }
  return const <String, Object?>{};
}

String? _asNonEmptyString(Object? value) {
  if (value is String) {
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
  return null;
}

bool _asBool(Object? value, {required bool defaultValue}) {
  if (value is bool) {
    return value;
  }
  if (value is num) {
    return value != 0;
  }
  if (value is String) {
    final normalized = value.trim().toLowerCase();
    if (normalized == 'true' || normalized == '1' || normalized == 'yes') {
      return true;
    }
    if (normalized == 'false' || normalized == '0' || normalized == 'no') {
      return false;
    }
  }
  return defaultValue;
}

double? _asDouble(Object? value) {
  if (value is num) {
    return value.toDouble();
  }
  if (value is String) {
    return double.tryParse(value.trim());
  }
  return null;
}

dynamic _decodeJsonLenient(String raw) {
  try {
    return jsonDecode(raw);
  } catch (_) {
    final buf = StringBuffer();
    var inString = false;
    var escaped = false;
    for (var i = 0; i < raw.length; i++) {
      final ch = raw[i];
      if (inString) {
        if (escaped) {
          buf.write(ch);
          escaped = false;
          continue;
        }
        if (ch == r'\') {
          buf.write(ch);
          escaped = true;
          continue;
        }
        if (ch == '"') {
          inString = false;
          buf.write(ch);
          continue;
        }
        if (ch == '\n') {
          buf.write(r'\n');
          continue;
        }
        if (ch == '\r') {
          buf.write(r'\r');
          continue;
        }
        if (ch == '\t') {
          buf.write(r'\t');
          continue;
        }
        buf.write(ch);
        continue;
      }
      if (ch == '"') {
        inString = true;
        buf.write(ch);
        continue;
      }
      if (ch == ',') {
        var look = i + 1;
        while (look < raw.length &&
            (raw[look] == ' ' ||
                raw[look] == '\n' ||
                raw[look] == '\r' ||
                raw[look] == '\t')) {
          look++;
        }
        if (look < raw.length && (raw[look] == '}' || raw[look] == ']')) {
          continue;
        }
      }
      buf.write(ch);
    }
    return jsonDecode(buf.toString());
  }
}

String? _asScalarString(Object? value) {
  if (value == null) {
    return null;
  }
  if (value is String) {
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
  if (value is num || value is bool) {
    return value.toString();
  }
  return null;
}

List<String> _asStringList(Object? value) {
  if (value is List) {
    return value
        .where((e) => e != null)
        .map((e) => e.toString())
        .toList(growable: false);
  }
  return const <String>[];
}

int _asInt(Object? value, {required int defaultValue}) {
  if (value is num) {
    return value.toInt();
  }
  if (value is String) {
    return int.tryParse(value.trim()) ?? defaultValue;
  }
  return defaultValue;
}

String? _asHeaderString(Object? value) {
  if (value is Map) {
    if (value.isEmpty) {
      return null;
    }
    return jsonEncode(value);
  }
  return _asNonEmptyString(value);
}

BookSourceType _parseBookSourceType(Object? rawType) {
  int? code;
  if (rawType is num) {
    code = rawType.toInt();
  } else if (rawType is String) {
    final trimmed = rawType.trim();
    code = int.tryParse(trimmed);
    if (code == null) {
      final lower = trimmed.toLowerCase();
      return BookSourceType.values.firstWhere(
        (item) => item.name == lower,
        orElse: () => BookSourceType.text,
      );
    }
  }
  return switch (code) {
    1 => BookSourceType.audio,
    2 => BookSourceType.manga,
    4 => BookSourceType.video,
    _ => BookSourceType.text,
  };
}

class BookSearchRule {
  const BookSearchRule({
    this.bookList,
    this.name,
    this.author,
    this.intro,
    this.kind,
    this.lastChapter,
    this.bookUrl,
    this.coverUrl,
    this.wordCount,
  });

  factory BookSearchRule.fromJson(Map<String, Object?> json) {
    return BookSearchRule(
      bookList: _asNonEmptyString(json['bookList']),
      name: _asNonEmptyString(json['name']),
      author: _asNonEmptyString(json['author']),
      intro: _asNonEmptyString(json['intro']),
      kind: _asNonEmptyString(json['kind']),
      lastChapter: _asNonEmptyString(json['lastChapter']),
      bookUrl: _asNonEmptyString(json['bookUrl']),
      coverUrl: _asNonEmptyString(json['coverUrl']),
      wordCount: _asNonEmptyString(json['wordCount']),
    );
  }

  final String? bookList;
  final String? name;
  final String? author;
  final String? intro;
  final String? kind;
  final String? lastChapter;
  final String? bookUrl;
  final String? coverUrl;
  final String? wordCount;

  Map<String, Object?> toJson() => <String, Object?>{
        if (bookList != null) 'bookList': bookList,
        if (name != null) 'name': name,
        if (author != null) 'author': author,
        if (intro != null) 'intro': intro,
        if (kind != null) 'kind': kind,
        if (lastChapter != null) 'lastChapter': lastChapter,
        if (bookUrl != null) 'bookUrl': bookUrl,
        if (coverUrl != null) 'coverUrl': coverUrl,
        if (wordCount != null) 'wordCount': wordCount,
      };
}

class BookInfoRule {
  const BookInfoRule({
    this.init,
    this.name,
    this.author,
    this.intro,
    this.kind,
    this.lastChapter,
    this.coverUrl,
    this.tocUrl,
    this.wordCount,
    this.canReName,
  });

  factory BookInfoRule.fromJson(Map<String, Object?> json) {
    return BookInfoRule(
      init: _asNonEmptyString(json['init']),
      name: _asNonEmptyString(json['name']),
      author: _asNonEmptyString(json['author']),
      intro: _asNonEmptyString(json['intro']),
      kind: _asNonEmptyString(json['kind']),
      lastChapter: _asNonEmptyString(json['lastChapter']),
      coverUrl: _asNonEmptyString(json['coverUrl']),
      tocUrl: _asNonEmptyString(json['tocUrl']),
      wordCount: _asNonEmptyString(json['wordCount']),
      canReName: _asNonEmptyString(json['canReName']),
    );
  }

  final String? init;
  final String? name;
  final String? author;
  final String? intro;
  final String? kind;
  final String? lastChapter;
  final String? coverUrl;
  final String? tocUrl;
  final String? wordCount;
  final String? canReName;

  Map<String, Object?> toJson() => <String, Object?>{
        if (init != null) 'init': init,
        if (name != null) 'name': name,
        if (author != null) 'author': author,
        if (intro != null) 'intro': intro,
        if (kind != null) 'kind': kind,
        if (lastChapter != null) 'lastChapter': lastChapter,
        if (coverUrl != null) 'coverUrl': coverUrl,
        if (tocUrl != null) 'tocUrl': tocUrl,
        if (wordCount != null) 'wordCount': wordCount,
        if (canReName != null) 'canReName': canReName,
      };
}

class BookTocRule {
  const BookTocRule({
    this.chapterList,
    this.chapterName,
    this.chapterUrl,
    this.isVolume,
    this.nextTocUrl,
    this.preUpdateJs,
    this.formatJs,
  });

  factory BookTocRule.fromJson(Map<String, Object?> json) {
    return BookTocRule(
      chapterList: _asNonEmptyString(json['chapterList']),
      chapterName: _asNonEmptyString(json['chapterName']),
      chapterUrl: _asNonEmptyString(json['chapterUrl']),
      isVolume: _asNonEmptyString(json['isVolume']),
      nextTocUrl: _asNonEmptyString(json['nextTocUrl']),
      preUpdateJs: _asNonEmptyString(json['preUpdateJs']),
      formatJs: _asNonEmptyString(json['formatJs']),
    );
  }

  final String? chapterList;
  final String? chapterName;
  final String? chapterUrl;
  final String? isVolume;
  final String? nextTocUrl;
  final String? preUpdateJs;
  final String? formatJs;

  Map<String, Object?> toJson() => <String, Object?>{
        if (chapterList != null) 'chapterList': chapterList,
        if (chapterName != null) 'chapterName': chapterName,
        if (chapterUrl != null) 'chapterUrl': chapterUrl,
        if (isVolume != null) 'isVolume': isVolume,
        if (nextTocUrl != null) 'nextTocUrl': nextTocUrl,
        if (preUpdateJs != null) 'preUpdateJs': preUpdateJs,
        if (formatJs != null) 'formatJs': formatJs,
      };
}

class BookContentRule {
  const BookContentRule({
    this.content,
    this.nextContentUrl,
    this.replaceRegex,
    this.webJs,
    this.sourceRegex,
    this.title,
  });

  factory BookContentRule.fromJson(Map<String, Object?> json) {
    return BookContentRule(
      content: _asNonEmptyString(json['content']),
      nextContentUrl: _asNonEmptyString(json['nextContentUrl']),
      replaceRegex: _asNonEmptyString(json['replaceRegex']),
      webJs: _asNonEmptyString(json['webJs']),
      sourceRegex: _asNonEmptyString(json['sourceRegex']),
      title: _asNonEmptyString(json['title']),
    );
  }

  final String? content;
  final String? nextContentUrl;
  final String? replaceRegex;
  final String? webJs;
  final String? sourceRegex;
  final String? title;

  Map<String, Object?> toJson() => <String, Object?>{
        if (content != null) 'content': content,
        if (nextContentUrl != null) 'nextContentUrl': nextContentUrl,
        if (replaceRegex != null) 'replaceRegex': replaceRegex,
        if (webJs != null) 'webJs': webJs,
        if (sourceRegex != null) 'sourceRegex': sourceRegex,
        if (title != null) 'title': title,
      };
}

class RowUiItem {
  const RowUiItem({
    required this.name,
    required this.type,
    this.action,
    this.chars = const <String>[],
    this.defaultValue,
    this.viewName,
    this.flexBasisPercent,
    this.flexGrow,
  });

  final String name;
  final String type;
  final String? action;
  final List<String> chars;
  final String? defaultValue;
  final String? viewName;
  final double? flexBasisPercent;
  final double? flexGrow;
}

class BookSource {
  const BookSource({
    required this.url,
    required this.name,
    this.group = '默认',
    this.type = BookSourceType.text,
    this.format = BookSourceFormat.legado,
    this.qysgHtml,
    this.enabled = true,
    this.enabledExplore = true,
    this.executionPolicy = SourceExecutionPolicy.preferLocalFallbackRemote,
    this.weight = 0,
    this.comment = '',
    this.searchUrl,
    this.exploreUrl,
    this.header,
    this.jsLib,
    this.loginUrl,
    this.loginUi,
    this.variable = '',
    this.ruleSearch,
    this.ruleExplore,
    this.ruleBookInfo,
    this.ruleToc,
    this.ruleContent,
    this.rawJson = '',
  });

  factory BookSource.fromLegadoJson(
    Map<String, Object?> json, {
    String? rawJson,
  }) {
    final explicitFormat = _asNonEmptyString(json['sourceFormat']);
    final qysgRaw = _asNonEmptyString(json['qysgHtml']) ??
        (() {
          for (final key in const <String>['html', 'code', 'sourceHtml']) {
            final candidate = _asNonEmptyString(json[key]);
            if (candidate != null && looksLikeQysgHtml(candidate)) {
              return candidate;
            }
          }
          return null;
        })();

    if (explicitFormat == 'qysg' ||
        (qysgRaw != null && qysgRaw.isNotEmpty)) {
      final html = qysgRaw ?? '';
      final hintUrl = _asNonEmptyString(json['bookSourceUrl']) ??
          _asNonEmptyString(json['url']);
      final base = BookSource.fromQysgHtml(
        html,
        sourceUrlHint: hintUrl,
        fallbackName: _asNonEmptyString(json['bookSourceName']) ??
            _asNonEmptyString(json['name']),
        groupOverride: _asNonEmptyString(json['bookSourceGroup']) ??
            _asNonEmptyString(json['group']),
      );
      final overriddenType = json.containsKey('bookSourceType')
          ? _parseBookSourceType(json['bookSourceType'])
          : base.type;
      final restored = base.copyWith(
        url: hintUrl ?? base.url,
        name: _asNonEmptyString(json['bookSourceName']) ??
            _asNonEmptyString(json['name']) ??
            base.name,
        group: _asNonEmptyString(json['bookSourceGroup']) ??
            _asNonEmptyString(json['group']) ??
            base.group,
        type: overriddenType,
        enabled: _asBool(json['enabled'], defaultValue: true),
        enabledExplore: _asBool(json['enabledExplore'], defaultValue: true),
        weight: _asInt(json['weight'], defaultValue: 0),
        comment: _asNonEmptyString(json['bookSourceComment']) ??
            _asNonEmptyString(json['comment']) ??
            base.comment,
        variable: _asNonEmptyString(json['variable']) ?? base.variable,
      );
      return restored.copyWith(
        rawJson: rawJson ?? jsonEncode(restored.toLegadoJson()),
      );
    }

    final url = _asNonEmptyString(json['bookSourceUrl']) ??
        _asNonEmptyString(json['url']) ??
        '';
    final name = _asNonEmptyString(json['bookSourceName']) ??
        _asNonEmptyString(json['name']) ??
        url;
    final group = _asNonEmptyString(json['bookSourceGroup']) ??
        _asNonEmptyString(json['group']) ??
        '默认';

    final type = _parseBookSourceType(json['bookSourceType']);

    final searchMap = _decodeRuleMap(json['ruleSearch']);
    final exploreMap = _decodeRuleMap(json['ruleExplore']);
    final infoMap = _decodeRuleMap(json['ruleBookInfo']);
    final tocMap = _decodeRuleMap(json['ruleToc']);
    final contentMap = _decodeRuleMap(json['ruleContent']);

    final ruleSearch =
        searchMap.isEmpty ? null : BookSearchRule.fromJson(searchMap);
    final ruleExplore =
        exploreMap.isEmpty ? null : BookSearchRule.fromJson(exploreMap);
    final ruleBookInfo =
        infoMap.isEmpty ? null : BookInfoRule.fromJson(infoMap);
    final ruleToc = tocMap.isEmpty ? null : BookTocRule.fromJson(tocMap);
    final ruleContent =
        contentMap.isEmpty ? null : BookContentRule.fromJson(contentMap);

    final searchUrl = _asNonEmptyString(json['searchUrl']);
    final exploreUrl = _asNonEmptyString(json['exploreUrl']);
    final header = _asHeaderString(json['header']);
    final jsLib = _asNonEmptyString(json['jsLib']);
    final loginUrl = _asNonEmptyString(json['loginUrl']);
    final loginUiRaw = json['loginUi'];
    final loginUi = loginUiRaw is List
        ? jsonEncode(loginUiRaw)
        : _asNonEmptyString(loginUiRaw);
    final variable = _asNonEmptyString(json['variable']) ?? '';
    final serialized = rawJson ?? jsonEncode(json);

    final policyRaw = json['executionPolicy'];
    final SourceExecutionPolicy policy;
    if (policyRaw is String) {
      policy = SourceExecutionPolicy.values.firstWhere(
        (item) => item.name == policyRaw,
        orElse: () => _detectPolicyFromStrings(<String?>[
          searchUrl,
          exploreUrl,
          header,
          serialized,
        ]),
      );
    } else {
      policy = _detectPolicyFromStrings(<String?>[
        searchUrl,
        exploreUrl,
        header,
        serialized,
      ]);
    }

    return BookSource(
      url: url,
      name: name,
      group: group,
      type: type,
      enabled: _asBool(json['enabled'], defaultValue: true),
      enabledExplore: _asBool(json['enabledExplore'], defaultValue: true),
      executionPolicy: policy,
      weight: _asInt(json['weight'], defaultValue: 0),
      comment: _asNonEmptyString(json['bookSourceComment']) ??
          _asNonEmptyString(json['comment']) ??
          '',
      searchUrl: searchUrl,
      exploreUrl: exploreUrl,
      header: header,
      jsLib: jsLib,
      loginUrl: loginUrl,
      loginUi: loginUi,
      variable: variable,
      ruleSearch: ruleSearch,
      ruleExplore: ruleExplore,
      ruleBookInfo: ruleBookInfo,
      ruleToc: ruleToc,
      ruleContent: ruleContent,
      rawJson: serialized,
    );
  }

  static SourceExecutionPolicy _detectPolicyFromStrings(List<String?> values) {
    for (final value in values) {
      if (value == null || value.isEmpty) {
        continue;
      }
      final lower = value.toLowerCase();
      if (lower.contains('@js:') || lower.contains('<js>')) {
        return SourceExecutionPolicy.preferLocalFallbackRemote;
      }
    }
    return SourceExecutionPolicy.localOnly;
  }

  static List<BookSource> parseSources(
    String rawText, {
    String? sourceUrlHint,
  }) {
    final trimmed = rawText.replaceFirst(RegExp(r'^\uFEFF+'), '').trim();
    if (trimmed.isEmpty) {
      return const <BookSource>[];
    }

    if (looksLikeQysgHtml(trimmed)) {
      return <BookSource>[
        BookSource.fromQysgHtml(trimmed, sourceUrlHint: sourceUrlHint),
      ];
    }

    final decoded = _decodeJsonLenient(trimmed);
    final rawItems = <Map<String, Object?>>[];

    void collectMap(Object? item) {
      if (item is Map) {
        final typed = <String, Object?>{};
        for (final entry in item.entries) {
          if (entry.key is String) {
            typed[entry.key as String] = entry.value;
          }
        }
        rawItems.add(typed);
      }
    }

    if (decoded is List) {
      for (final item in decoded) {
        collectMap(item);
      }
    } else if (decoded is Map) {
      collectMap(decoded);
    }

    final sources = <BookSource>[];
    for (final map in rawItems) {
      final source = BookSource.fromLegadoJson(map);
      if (source.url.isNotEmpty) {
        sources.add(source);
      }
    }
    return sources;
  }

  static List<BookSource> parseListFromJson(String jsonText) {
    return parseSources(jsonText);
  }

  static bool looksLikeQysgHtml(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty ||
        trimmed.startsWith('{') ||
        trimmed.startsWith('[')) {
      return false;
    }
    final lower = trimmed.toLowerCase();
    final hasHtmlShape = lower.startsWith('<!doctype html') ||
        lower.startsWith('<html') ||
        lower.contains('<script');
    if (!hasHtmlShape) {
      return false;
    }
    return lower.contains('flutterjsbridge') ||
        lower.contains('flutter_inappwebview') ||
        RegExp(
          r'(?:async\s+)?function\s+(?:search|getfinds|find|info|chapter|content|getloginurl)\s*\(',
          caseSensitive: false,
        ).hasMatch(lower);
  }

  static BookSource fromQysgHtml(
    String html, {
    String? sourceUrlHint,
    String? fallbackName,
    String? groupOverride,
  }) {
    final titleMatch = RegExp(
      r'<title[^>]*>([\s\S]*?)</title>',
      caseSensitive: false,
    ).firstMatch(html);
    final parsedTitle = (titleMatch?.group(1) ?? '').trim();

    String? filenameFallback;
    final trimmedHint = sourceUrlHint?.trim() ?? '';
    final isHttpHint = trimmedHint.toLowerCase().startsWith('http://') ||
        trimmedHint.toLowerCase().startsWith('https://');
    if (trimmedHint.isNotEmpty) {
      final uri = Uri.tryParse(trimmedHint);
      final seg = (uri?.pathSegments.isNotEmpty ?? false)
          ? uri!.pathSegments.last
          : '';
      if (seg.isNotEmpty) {
        filenameFallback = seg.replaceFirst(RegExp(r'\.(?:html?|json)$'), '');
      }
    }

    final name = parsedTitle.isNotEmpty
        ? parsedTitle
        : (fallbackName != null && fallbackName.trim().isNotEmpty
            ? fallbackName.trim()
            : (filenameFallback != null && filenameFallback.isNotEmpty
                ? filenameFallback
                : '轻悦时光书源'));

    final baseUrlMatch = RegExp(
      r'''(?:var|let|const)\s+baseurl\s*=\s*["']([^"']+)["']''',
      caseSensitive: false,
    ).firstMatch(html);
    final extractedBaseUrl = (baseUrlMatch?.group(1) ?? '').trim();
    final cleanBaseUrl = extractedBaseUrl.isNotEmpty &&
            !extractedBaseUrl.contains('{{')
        ? extractedBaseUrl
        : null;

    final resolvedUrl = cleanBaseUrl ??
        (isHttpHint
            ? trimmedHint
            : 'qysg://${_stableSourceHash('$name|$html')}');

    final lowerName = name.toLowerCase();
    final BookSourceType detectedType;
    if (lowerName.contains('听书') ||
        lowerName.contains('有声') ||
        lowerName.contains('喜马拉雅') ||
        html.contains('getttsurl') ||
        RegExp(r'''(?:var|let|const)\s+book\s*=\s*\{[\s\S]{0,400}?["']?type["']?\s*:\s*1\b''')
            .hasMatch(html)) {
      detectedType = BookSourceType.audio;
    } else if (lowerName.contains('漫画') ||
        RegExp(r'''(?:var|let|const)\s+book\s*=\s*\{[\s\S]{0,400}?["']?type["']?\s*:\s*2\b''')
            .hasMatch(html)) {
      detectedType = BookSourceType.manga;
    } else if (lowerName.contains('视频') ||
        RegExp(r'''(?:var|let|const)\s+book\s*=\s*\{[\s\S]{0,400}?["']?type["']?\s*:\s*4\b''')
            .hasMatch(html)) {
      detectedType = BookSourceType.video;
    } else {
      detectedType = BookSourceType.text;
    }

    final hasSearchFn = RegExp(
      r'(?:async\s+)?function\s+search\s*\(',
      caseSensitive: false,
    ).hasMatch(html);
    final hasExploreFn = RegExp(
      r'(?:async\s+)?function\s+(?:getfinds|find)\s*\(',
      caseSensitive: false,
    ).hasMatch(html);
    final hasLoginFn = RegExp(
      r'(?:async\s+)?function\s+getloginurl\s*\(',
      caseSensitive: false,
    ).hasMatch(html);

    final initial = BookSource(
      url: resolvedUrl,
      name: name,
      group: groupOverride ?? '轻悦时光',
      type: detectedType,
      format: BookSourceFormat.qysg,
      qysgHtml: html,
      executionPolicy: SourceExecutionPolicy.preferLocalFallbackRemote,
      comment: '轻悦时光 WebView 书源',
      searchUrl: hasSearchFn ? 'qysg://search' : null,
      exploreUrl: hasExploreFn ? 'qysg://explore' : null,
      loginUrl: hasLoginFn ? 'qysg://login' : null,
    );
    return initial.copyWith(rawJson: jsonEncode(initial.toLegadoJson()));
  }

  static String _stableSourceHash(String input) {
    var hash = 0x811C9DC5;
    for (final unit in input.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0x7FFFFFFF;
    }
    return hash.toRadixString(16);
  }

  final String url;
  final String name;
  final String group;
  final BookSourceType type;
  final BookSourceFormat format;
  final String? qysgHtml;
  final bool enabled;
  final bool enabledExplore;
  final SourceExecutionPolicy executionPolicy;
  final int weight;
  final String comment;
  final String? searchUrl;
  final String? exploreUrl;
  final String? header;
  final String? jsLib;
  final String? loginUrl;
  final String? loginUi;
  final String variable;
  final BookSearchRule? ruleSearch;
  final BookSearchRule? ruleExplore;
  final BookInfoRule? ruleBookInfo;
  final BookTocRule? ruleToc;
  final BookContentRule? ruleContent;
  final String rawJson;

  bool get isQysg => format == BookSourceFormat.qysg;

  bool get hasExplore =>
      isQysg || (exploreUrl != null && exploreUrl!.trim().isNotEmpty);

  bool get hasJsExplore {
    if (isQysg) {
      return true;
    }
    final trimmed = exploreUrl?.trim().toLowerCase() ?? '';
    return trimmed.startsWith('@js:') || trimmed.contains('<js>');
  }

  bool get hasJsLoginUi {
    final trimmed = loginUi?.trim().toLowerCase() ?? '';
    return trimmed.startsWith('@js:') || trimmed.contains('<js>');
  }

  bool get hasWebLoginUrl {
    final trimmed = loginUrl?.trim().toLowerCase() ?? '';
    return trimmed.startsWith('http://') || trimmed.startsWith('https://');
  }

  String? get loginJs {
    final raw = loginUrl?.trim();
    if (raw == null || raw.isEmpty) {
      return null;
    }
    final lower = raw.toLowerCase();
    if (lower.startsWith('http://') ||
        lower.startsWith('https://') ||
        lower.startsWith('qysg://')) {
      return null;
    }
    if (lower.startsWith('@js:')) {
      final code = raw.substring(4).trim();
      return code.isEmpty ? null : code;
    }
    if (lower.startsWith('<js>')) {
      final endIdx = lower.lastIndexOf('</js>');
      if (endIdx > 4) {
        final code = raw.substring(4, endIdx).trim();
        return code.isEmpty ? null : code;
      }
      final fallbackEnd = raw.lastIndexOf('<');
      if (fallbackEnd > 4) {
        final code = raw.substring(4, fallbackEnd).trim();
        return code.isEmpty ? null : code;
      }
    }
    return raw;
  }

  static List<String> _splitExploreSegments(String input) {
    final segments = <String>[];
    final buf = StringBuffer();
    var braceDepth = 0;
    String? quote;
    var i = 0;
    while (i < input.length) {
      final ch = input[i];
      if (quote != null) {
        buf.write(ch);
        if (ch == r'\' && i + 1 < input.length) {
          i++;
          buf.write(input[i]);
        } else if (ch == quote) {
          quote = null;
        }
        i++;
        continue;
      }
      if (ch == '"' || ch == "'") {
        quote = ch;
        buf.write(ch);
        i++;
        continue;
      }
      if (ch == '{') {
        braceDepth++;
        buf.write(ch);
        i++;
        continue;
      }
      if (ch == '}' && braceDepth > 0) {
        braceDepth--;
        buf.write(ch);
        i++;
        continue;
      }
      if (braceDepth == 0) {
        if (ch == '\r' || ch == '\n') {
          final seg = buf.toString().trim();
          if (seg.isNotEmpty) {
            segments.add(seg);
          }
          buf.clear();
          i++;
          continue;
        }
        if (ch == '&' && i + 1 < input.length && input[i + 1] == '&') {
          final seg = buf.toString().trim();
          if (seg.isNotEmpty) {
            segments.add(seg);
          }
          buf.clear();
          i += 2;
          continue;
        }
      }
      buf.write(ch);
      i++;
    }
    final tail = buf.toString().trim();
    if (tail.isNotEmpty) {
      segments.add(tail);
    }
    return segments;
  }

  static List<ExploreKind> parseExploreKinds(String? exploreUrl) {
    final trimmed = exploreUrl?.trim() ?? '';
    if (trimmed.isEmpty) {
      return const <ExploreKind>[];
    }
    final lower = trimmed.toLowerCase();
    if (lower.startsWith('@js:') || lower.contains('<js>')) {
      return const <ExploreKind>[];
    }
    if (trimmed.startsWith('[')) {
      try {
        final decoded = _decodeJsonLenient(trimmed);
        if (decoded is List) {
          final kinds = <ExploreKind>[];
          for (final item in decoded) {
            if (item is Map) {
              final title = _asNonEmptyString(item['title']) ??
                  _asNonEmptyString(item['name']) ??
                  _asNonEmptyString(item['viewName']);
              if (title != null) {
                final rawType = item['type'];
                final intType = rawType is num
                    ? rawType.toInt()
                    : (int.tryParse('${rawType ?? ''}') ?? 0);
                final strType = rawType is String &&
                        rawType.trim().isNotEmpty &&
                        int.tryParse(rawType.trim()) == null
                    ? rawType.trim().toLowerCase()
                    : 'url';
                final style = item['style'] is Map ? item['style'] as Map : null;
                kinds.add(
                  ExploreKind(
                    title: title,
                    url: _asNonEmptyString(item['url']),
                    js: _asNonEmptyString(item['js']),
                    type: intType,
                    width: _asInt(item['width'], defaultValue: 0),
                    kindType: strType,
                    action: _asNonEmptyString(item['action']),
                    chars: _asStringList(item['chars']),
                    defaultValue: _asScalarString(item['default']),
                    viewName: _asNonEmptyString(item['viewName']),
                    flexBasisPercent:
                        _asDouble(style?['layout_flexBasisPercent']),
                    flexGrow: _asDouble(style?['layout_flexGrow']),
                  ),
                );
              }
            }
          }
          return kinds;
        }
      } catch (_) {
        return const <ExploreKind>[];
      }
    }

    final kinds = <ExploreKind>[];
    for (final segment in _splitExploreSegments(trimmed)) {
      if (!segment.contains('::')) {
        final segLower = segment.toLowerCase();
        if (segLower.startsWith('http://') ||
            segLower.startsWith('https://') ||
            segment.startsWith('/') ||
            segment.contains('{{page}}') ||
            segment.contains(',{')) {
          kinds.add(ExploreKind(title: '发现', url: segment));
        } else {
          kinds.add(ExploreKind(title: segment));
        }
        continue;
      }
      final idx = segment.indexOf('::');
      final title = segment.substring(0, idx).trim();
      final rawUrl = segment.substring(idx + 2).trim();
      if (title.isEmpty) {
        if (rawUrl.isNotEmpty) {
          kinds.add(ExploreKind(title: '发现', url: rawUrl));
        }
        continue;
      }
      kinds.add(
        ExploreKind(
          title: title,
          url: rawUrl.isEmpty ? null : rawUrl,
        ),
      );
    }
    return kinds;
  }

  static List<RowUiItem> parseLoginUi(String? loginUi) {
    final trimmed = loginUi?.trim() ?? '';
    if (trimmed.isEmpty || !trimmed.startsWith('[')) {
      return const <RowUiItem>[];
    }
    try {
      final decoded = _decodeJsonLenient(trimmed);
      if (decoded is! List) {
        return const <RowUiItem>[];
      }
      final items = <RowUiItem>[];
      for (final raw in decoded) {
        if (raw is Map) {
          final name = _asNonEmptyString(raw['name']) ??
              _asNonEmptyString(raw['title']);
          final type =
              _asNonEmptyString(raw['type'])?.toLowerCase() ?? 'text';
          final style = raw['style'] is Map ? raw['style'] as Map : null;
          if (name != null) {
            items.add(
              RowUiItem(
                name: name,
                type: type,
                action: _asNonEmptyString(raw['action']),
                chars: _asStringList(raw['chars']),
                defaultValue: _asScalarString(raw['default']),
                viewName: _asNonEmptyString(raw['viewName']),
                flexBasisPercent:
                    _asDouble(style?['layout_flexBasisPercent']),
                flexGrow: _asDouble(style?['layout_flexGrow']),
              ),
            );
          }
        }
      }
      return items;
    } catch (_) {
      return const <RowUiItem>[];
    }
  }

  Map<String, Object?> toLegadoJson() {
    final map = <String, Object?>{
      'bookSourceUrl': url,
      'bookSourceName': name,
      'bookSourceGroup': group,
      'bookSourceType': switch (type) {
        BookSourceType.text => 0,
        BookSourceType.audio => 1,
        BookSourceType.manga => 2,
        BookSourceType.video => 4,
      },
      if (isQysg) 'sourceFormat': 'qysg',
      if (qysgHtml != null && qysgHtml!.isNotEmpty) 'qysgHtml': qysgHtml,
      'enabled': enabled,
      'enabledExplore': enabledExplore,
      'weight': weight,
      if (comment.isNotEmpty) 'bookSourceComment': comment,
      if (searchUrl != null && searchUrl!.isNotEmpty) 'searchUrl': searchUrl,
      if (exploreUrl != null && exploreUrl!.isNotEmpty) 'exploreUrl': exploreUrl,
      if (header != null && header!.isNotEmpty) 'header': header,
      if (jsLib != null && jsLib!.isNotEmpty) 'jsLib': jsLib,
      if (loginUrl != null && loginUrl!.isNotEmpty) 'loginUrl': loginUrl,
      if (loginUi != null && loginUi!.isNotEmpty) 'loginUi': loginUi,
      if (ruleSearch != null) 'ruleSearch': ruleSearch!.toJson(),
      if (ruleExplore != null) 'ruleExplore': ruleExplore!.toJson(),
      if (ruleBookInfo != null) 'ruleBookInfo': ruleBookInfo!.toJson(),
      if (ruleToc != null) 'ruleToc': ruleToc!.toJson(),
      if (ruleContent != null) 'ruleContent': ruleContent!.toJson(),
    };
    return map;
  }

  BookSource copyWith({
    String? url,
    String? name,
    String? group,
    BookSourceType? type,
    BookSourceFormat? format,
    String? qysgHtml,
    bool? enabled,
    bool? enabledExplore,
    SourceExecutionPolicy? executionPolicy,
    int? weight,
    String? comment,
    String? searchUrl,
    String? exploreUrl,
    String? header,
    String? jsLib,
    String? loginUrl,
    String? loginUi,
    String? variable,
    BookSearchRule? ruleSearch,
    BookSearchRule? ruleExplore,
    BookInfoRule? ruleBookInfo,
    BookTocRule? ruleToc,
    BookContentRule? ruleContent,
    String? rawJson,
  }) {
    return BookSource(
      url: url ?? this.url,
      name: name ?? this.name,
      group: group ?? this.group,
      type: type ?? this.type,
      format: format ?? this.format,
      qysgHtml: qysgHtml ?? this.qysgHtml,
      enabled: enabled ?? this.enabled,
      enabledExplore: enabledExplore ?? this.enabledExplore,
      executionPolicy: executionPolicy ?? this.executionPolicy,
      weight: weight ?? this.weight,
      comment: comment ?? this.comment,
      searchUrl: searchUrl ?? this.searchUrl,
      exploreUrl: exploreUrl ?? this.exploreUrl,
      header: header ?? this.header,
      jsLib: jsLib ?? this.jsLib,
      loginUrl: loginUrl ?? this.loginUrl,
      loginUi: loginUi ?? this.loginUi,
      variable: variable ?? this.variable,
      ruleSearch: ruleSearch ?? this.ruleSearch,
      ruleExplore: ruleExplore ?? this.ruleExplore,
      ruleBookInfo: ruleBookInfo ?? this.ruleBookInfo,
      ruleToc: ruleToc ?? this.ruleToc,
      ruleContent: ruleContent ?? this.ruleContent,
      rawJson: rawJson ?? this.rawJson,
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

  ReplaceRule copyWith({
    String? id,
    String? name,
    String? pattern,
    String? replacement,
    bool? isRegex,
    bool? enabled,
    String? scope,
  }) {
    return ReplaceRule(
      id: id ?? this.id,
      name: name ?? this.name,
      pattern: pattern ?? this.pattern,
      replacement: replacement ?? this.replacement,
      isRegex: isRegex ?? this.isRegex,
      enabled: enabled ?? this.enabled,
      scope: scope ?? this.scope,
    );
  }
}
