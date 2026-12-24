import 'dart:convert';

import 'package:charset/charset.dart';
import 'package:core_network/core_network.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;
import 'package:json_path/json_path.dart';
import 'package:rule_engine/src/source_executor.dart';

class LegadoRuleAnalyzer {
  const LegadoRuleAnalyzer._();

  static final RegExp _jsRulePattern = RegExp(
    r'@js:|<js>',
    caseSensitive: false,
  );
  static final RegExp _templatePlaceholderPattern = RegExp(r'\{\{([^}]+)\}\}');
  static final RegExp _scriptStyleRegex = RegExp(
    r'<(?:script|style)\b[^>]*>[\s\S]*?</(?:script|style)>',
    caseSensitive: false,
  );
  static final RegExp _brRegex = RegExp(r'<br\s*/?>', caseSensitive: false);
  static final RegExp _blockBreakRegex = RegExp(
    r'</?(?:p|div|h[1-6]|li|blockquote|section|article|tr)\b[^>]*>',
    caseSensitive: false,
  );
  static final RegExp _anyTagRegex = RegExp(r'<[^>]+>');

  static const Set<String> _terminalExtractors = <String>{
    'text',
    'textnodes',
    'owntext',
    'html',
    'all',
    'outerhtml',
    'href',
    'src',
    'data-src',
    'data-original',
    'content',
    'title',
    'alt',
    'value',
  };

  static void _guardJsRule(String raw) {
    if (_jsRulePattern.hasMatch(raw)) {
      throw const UnsupportedRuleException(
        'JavaScript rule (@js:/<js>) requires remote proxy or JS runtime',
      );
    }
  }

  static String _encodeQueryWithCharset(String value, String charsetName) {
    final normalized = charsetName.trim().toLowerCase();
    if (normalized == 'gbk' ||
        normalized == 'gb2312' ||
        normalized == 'gb18030') {
      final bytes = gbk.encode(value);
      final buffer = StringBuffer();
      for (final byte in bytes) {
        if ((byte >= 0x41 && byte <= 0x5A) ||
            (byte >= 0x61 && byte <= 0x7A) ||
            (byte >= 0x30 && byte <= 0x39) ||
            byte == 0x2D ||
            byte == 0x5F ||
            byte == 0x2E ||
            byte == 0x7E) {
          buffer.writeCharCode(byte);
        } else if (byte == 0x20) {
          buffer.write('+');
        } else {
          buffer.write('%${byte.toRadixString(16).toUpperCase().padLeft(2, '0')}');
        }
      }
      return buffer.toString();
    }
    return Uri.encodeQueryComponent(value);
  }

  static String _substitutePlaceholders(
    String template, {
    required String encodedKey,
    required int page,
  }) {
    return template.replaceAllMapped(_templatePlaceholderPattern, (match) {
      final token = (match.group(1) ?? '').trim();
      if (token == 'key') {
        return encodedKey;
      }
      if (token == 'page') {
        return '$page';
      }
      throw UnsupportedRuleException(
        'Dynamic template expression {{$token}} is not supported locally',
      );
    });
  }

  static NetworkRequest parseRequestUrl(
    String templateUrl, {
    required String baseUrl,
    String? keyword,
    int page = 1,
    String? sourceHeaderJson,
    String? coalescingScope,
  }) {
    _guardJsRule(templateUrl);

    final raw = templateUrl.trim();
    var rawUrlTemplate = raw;
    String method = 'GET';
    Object? rawBody;
    String charset = 'utf-8';
    var useWebView = false;
    final headers = <String, String>{};

    if (sourceHeaderJson != null && sourceHeaderJson.trim().startsWith('{')) {
      _guardJsRule(sourceHeaderJson);
      try {
        final decoded = jsonDecode(sourceHeaderJson);
        if (decoded is Map) {
          for (final entry in decoded.entries) {
            if (entry.key is String && entry.value != null) {
              headers[entry.key as String] = entry.value.toString();
            }
          }
        }
      } catch (_) {
        // Ignore malformed optional header JSON.
      }
    }

    final optionSplitIndex = raw.indexOf(',{');
    if (optionSplitIndex > 0) {
      final candidateUrl = raw.substring(0, optionSplitIndex).trim();
      final optionJson = raw.substring(optionSplitIndex + 1).trim();
      try {
        final decoded = jsonDecode(optionJson);
        if (decoded is Map) {
          rawUrlTemplate = candidateUrl;
          final m = decoded['method'];
          if (m is String && m.trim().isNotEmpty) {
            method = m.trim().toUpperCase();
          }
          if (decoded.containsKey('body')) {
            rawBody = decoded['body'];
          }
          final c = decoded['charset'];
          if (c is String && c.trim().isNotEmpty) {
            charset = c.trim();
          }
          final wv = decoded['webView'];
          if (wv is bool) {
            useWebView = wv;
          } else if (wv is String) {
            useWebView = wv.trim().toLowerCase() == 'true';
          }
          final rawHeaders = decoded['headers'];
          Map<dynamic, dynamic>? resolvedHeaders;
          if (rawHeaders is Map) {
            resolvedHeaders = rawHeaders;
          } else if (rawHeaders is String &&
              rawHeaders.trim().startsWith('{')) {
            try {
              final decodedHeaders = jsonDecode(rawHeaders.trim());
              if (decodedHeaders is Map) {
                resolvedHeaders = decodedHeaders;
              }
            } catch (_) {
              // Ignore malformed stringified headers JSON.
            }
          }
          if (resolvedHeaders != null) {
            for (final entry in resolvedHeaders.entries) {
              if (entry.key is String && entry.value != null) {
                final k = entry.key as String;
                final kLower = k.toLowerCase();
                headers.removeWhere((ek, _) => ek.toLowerCase() == kLower);
                headers[k] = entry.value.toString();
              }
            }
          }
        }
      } catch (_) {
        // Keep raw URL if suffix is not valid option JSON.
      }
    }

    final encodedKey = _encodeQueryWithCharset(keyword ?? '', charset);
    final urlPart = _substitutePlaceholders(
      rawUrlTemplate,
      encodedKey: encodedKey,
      page: page,
    );

    final Object? body;
    if (rawBody is String) {
      body = _substitutePlaceholders(
        rawBody,
        encodedKey: encodedKey,
        page: page,
      );
    } else if (rawBody is Map) {
      body = jsonEncode(rawBody);
    } else {
      body = rawBody;
    }

    final resolvedUrl = resolveUrl(baseUrl, urlPart);
    return NetworkRequest(
      url: resolvedUrl,
      method: method,
      headers: headers,
      body: body,
      charset: charset,
      useWebView: useWebView,
      coalescingScope: coalescingScope,
    );
  }

  static ({String url, String option}) _splitUrlAndOption(String raw) {
    final trimmed = raw.trim();
    final idx = trimmed.indexOf(',{');
    if (idx > 0) {
      final optionCandidate = trimmed.substring(idx + 1).trim();
      try {
        final decoded = jsonDecode(optionCandidate);
        if (decoded is Map) {
          return (
            url: trimmed.substring(0, idx).trim(),
            option: trimmed.substring(idx),
          );
        }
      } catch (_) {
        // Not a valid trailing option JSON; treat entire string as URL.
      }
    }
    return (url: trimmed, option: '');
  }

  static String resolveUrl(String baseUrl, String target) {
    final trimmed = target.trim();
    if (trimmed.isEmpty) {
      return '';
    }
    final splitTarget = _splitUrlAndOption(trimmed);
    final splitBase = _splitUrlAndOption(baseUrl);
    final cleanTarget = splitTarget.url;
    final cleanBase = splitBase.url;

    if (cleanTarget.isEmpty) {
      return trimmed;
    }
    if (cleanTarget.startsWith('http://') ||
        cleanTarget.startsWith('https://') ||
        cleanTarget.startsWith('http2://') ||
        cleanTarget.startsWith('https2://') ||
        cleanTarget.toLowerCase().startsWith('data:')) {
      return trimmed;
    }
    try {
      final resolved = Uri.parse(cleanBase).resolve(cleanTarget).toString();
      return splitTarget.option.isEmpty
          ? resolved
          : '$resolved${splitTarget.option}';
    } catch (_) {
      return trimmed;
    }
  }

  static List<String> _splitCombinators(String input, List<String> delimiters) {
    final parts = <String>[];
    final buf = StringBuffer();
    var bracketDepth = 0;
    var parenDepth = 0;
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
      if (ch == '[') {
        bracketDepth++;
        buf.write(ch);
        i++;
        continue;
      }
      if (ch == ']' && bracketDepth > 0) {
        bracketDepth--;
        buf.write(ch);
        i++;
        continue;
      }
      if (ch == '(') {
        parenDepth++;
        buf.write(ch);
        i++;
        continue;
      }
      if (ch == ')' && parenDepth > 0) {
        parenDepth--;
        buf.write(ch);
        i++;
        continue;
      }
      if (bracketDepth == 0 && parenDepth == 0) {
        String? matchedDelim;
        for (final delim in delimiters) {
          if (input.startsWith(delim, i)) {
            matchedDelim = delim;
            break;
          }
        }
        if (matchedDelim != null) {
          parts.add(buf.toString());
          buf.clear();
          i += matchedDelim.length;
          continue;
        }
      }
      buf.write(ch);
      i++;
    }
    parts.add(buf.toString());
    return parts;
  }

  static List<dynamic> selectElements(dynamic source, String? rule) {
    if (rule == null || rule.trim().isEmpty) {
      return const <dynamic>[];
    }
    final trimmed = rule.trim();
    _guardJsRule(trimmed);

    final alternatives = _splitCombinators(trimmed, const <String>['||']);
    for (final alt in alternatives) {
      final candidate = alt.trim();
      if (candidate.isEmpty) {
        continue;
      }
      if (candidate.contains('%%')) {
        final branches = _splitCombinators(candidate, const <String>['%%']);
        final lists = branches
            .map((b) => _evaluateAndBranchElements(source, b.trim()))
            .where((l) => l.isNotEmpty)
            .toList(growable: false);
        if (lists.isNotEmpty) {
          final maxLen = lists
              .map((l) => l.length)
              .reduce((a, b) => a > b ? a : b);
          final interleaved = <dynamic>[];
          for (var i = 0; i < maxLen; i++) {
            for (final list in lists) {
              if (i < list.length) {
                interleaved.add(list[i]);
              }
            }
          }
          return interleaved;
        }
        continue;
      }
      final results = _evaluateAndBranchElements(source, candidate);
      if (results.isNotEmpty) {
        return results;
      }
    }
    return const <dynamic>[];
  }

  static List<dynamic> _evaluateAndBranchElements(
    dynamic source,
    String branch,
  ) {
    if (branch.isEmpty) {
      return const <dynamic>[];
    }
    final parts = _splitCombinators(branch, const <String>['&&']);
    if (parts.length == 1) {
      return _evaluateElementSelector(source, parts.single.trim());
    }
    final merged = <dynamic>[];
    for (final part in parts) {
      final p = part.trim();
      if (p.isEmpty) {
        continue;
      }
      merged.addAll(_evaluateElementSelector(source, p));
    }
    return merged;
  }

  static String selectString(
    dynamic source,
    String? rule, {
    String? baseUrl,
  }) {
    if (rule == null || rule.trim().isEmpty) {
      return '';
    }
    final rawRule = rule.trim();
    _guardJsRule(rawRule);

    final alternatives = _splitCombinators(rawRule, const <String>['||']);
    for (final alt in alternatives) {
      final branch = alt.trim();
      if (branch.isEmpty) {
        continue;
      }
      if (branch.contains('%%')) {
        final lists = _splitCombinators(branch, const <String>['%%'])
            .map((part) => _evaluateSingleString(source, part.trim(), baseUrl))
            .where((text) => text.isNotEmpty)
            .map((text) => text.split('\n'))
            .toList(growable: false);
        if (lists.isNotEmpty) {
          final maxLen = lists
              .map((l) => l.length)
              .reduce((a, b) => a > b ? a : b);
          final out = <String>[];
          for (var i = 0; i < maxLen; i++) {
            for (final l in lists) {
              if (i < l.length) {
                out.add(l[i]);
              }
            }
          }
          final joined = out.join('\n').trim();
          if (joined.isNotEmpty) {
            return joined;
          }
        }
      } else if (branch.contains('&&')) {
        final joined = _splitCombinators(branch, const <String>['&&'])
            .map((part) => _evaluateSingleString(source, part.trim(), baseUrl))
            .where((text) => text.isNotEmpty)
            .join('\n');
        if (joined.isNotEmpty) {
          return joined;
        }
      } else {
        final value = _evaluateSingleString(source, branch, baseUrl);
        if (value.isNotEmpty) {
          return value;
        }
      }
    }
    return '';
  }

  static String _expandMatchReplacement(Match match, String replacement) {
    if (!replacement.contains(r'$')) {
      return replacement;
    }
    return replacement.replaceAllMapped(RegExp(r'\$(\d{1,2})'), (dollarMatch) {
      final idx = int.tryParse(dollarMatch.group(1) ?? '');
      if (idx != null && idx >= 0 && idx <= match.groupCount) {
        return match.group(idx) ?? '';
      }
      return dollarMatch.group(0)!;
    });
  }

  static String _evaluateSingleString(
    dynamic source,
    String ruleWithRegex,
    String? baseUrl,
  ) {
    var selectorPart = ruleWithRegex;
    String? regexPattern;
    String regexReplacement = '';
    var replaceFirstOnly = false;

    final hashIndex = ruleWithRegex.indexOf('##');
    if (hashIndex >= 0) {
      selectorPart = ruleWithRegex.substring(0, hashIndex).trim();
      final regexPart = ruleWithRegex.substring(hashIndex + 2);
      final segments = regexPart.split('##');
      regexPattern = segments[0];
      if (segments.length >= 2) {
        regexReplacement = segments[1];
      }
      if (segments.length >= 3 && regexPart.endsWith('###')) {
        replaceFirstOnly = true;
      }
    }

    String value;
    if (selectorPart.isEmpty) {
      value = _stringifyNode(source);
    } else if (_isJsonSelectorForSource(source, selectorPart)) {
      value = _evaluateJsonString(source, selectorPart);
    } else {
      value = _evaluateHtmlString(source, selectorPart, baseUrl);
    }

    if (regexPattern != null && regexPattern.isNotEmpty && value.isNotEmpty) {
      try {
        final regex = RegExp(regexPattern, multiLine: true);
        if (replaceFirstOnly) {
          final firstMatch = regex.firstMatch(value);
          value = firstMatch == null
              ? ''
              : _expandMatchReplacement(firstMatch, regexReplacement);
        } else {
          value = value.replaceAllMapped(
            regex,
            (match) => _expandMatchReplacement(match, regexReplacement),
          );
        }
      } catch (_) {
        if (!replaceFirstOnly) {
          value = value.replaceAll(regexPattern, regexReplacement);
        }
      }
    }

    return value.trim();
  }

  static bool _isJsonRule(String rule) {
    return rule.startsWith(r'$.') ||
        rule.startsWith(r'$[') ||
        rule.toLowerCase().startsWith('@json:');
  }

  static bool _looksLikeExplicitHtmlOrXpathRule(String rule) {
    final lower = rule.toLowerCase();
    return lower.startsWith('@css:') ||
        lower.startsWith('@xpath:') ||
        rule.startsWith('@@') ||
        rule.startsWith('//') ||
        rule.startsWith('./') ||
        lower.startsWith('class.') ||
        lower.startsWith('id.') ||
        lower.startsWith('tag.') ||
        lower.startsWith('text.') ||
        lower == 'children';
  }

  static bool _isJsonSelectorForSource(dynamic source, String rule) {
    if (_isJsonRule(rule)) {
      return true;
    }
    if (_looksLikeExplicitHtmlOrXpathRule(rule)) {
      return false;
    }
    if (source is Map || source is List) {
      return true;
    }
    if (source is String) {
      final t = source.trimLeft();
      if ((t.startsWith('{') || t.startsWith('[')) &&
          _decodeJsonIfString(source) != null &&
          !rule.contains('@')) {
        return true;
      }
    }
    return false;
  }

  static bool _isXPathRule(String rule) {
    return rule.toLowerCase().startsWith('@xpath:') ||
        rule.startsWith('//') ||
        rule.startsWith('./');
  }

  static final RegExp _xpathPredicatePattern = RegExp(r'\[([^\]]+)\]');
  static final RegExp _xpathAttrEqPattern = RegExp(
    r'''^@([a-zA-Z0-9_\-]+)\s*=\s*(?:"([^"]*)"|'([^']*)')$''',
  );
  static final RegExp _xpathAttrPresencePattern = RegExp(r'^@([a-zA-Z0-9_\-]+)$');
  static final RegExp _xpathTrailingAttrPattern = RegExp(r'/@([a-zA-Z0-9_\-]+)$');

  static List<({bool descendant, String step})> _splitXPathSteps(String path) {
    final steps = <({bool descendant, String step})>[];
    var i = 0;
    while (i < path.length) {
      var descendant = false;
      if (path.startsWith('//', i)) {
        descendant = true;
        i += 2;
      } else if (path[i] == '/') {
        i += 1;
      }

      var bracketDepth = 0;
      String? quote;
      final start = i;
      while (i < path.length) {
        final ch = path[i];
        if (quote != null) {
          if (ch == quote) {
            quote = null;
          }
        } else {
          if (ch == '"' || ch == "'") {
            quote = ch;
          } else if (ch == '[') {
            bracketDepth++;
          } else if (ch == ']' && bracketDepth > 0) {
            bracketDepth--;
          } else if (ch == '/' && bracketDepth == 0) {
            break;
          }
        }
        i++;
      }

      final segment = path.substring(start, i).trim();
      if (segment.isNotEmpty && segment != '.') {
        steps.add((descendant: descendant, step: segment));
      }
    }
    return steps;
  }

  static ({
    List<dom.Element> elements,
    String extractor,
  }) _runSimpleXPath(dynamic source, String rawRule) {
    var expr = rawRule.trim();
    if (expr.toLowerCase().startsWith('@xpath:')) {
      expr = expr.substring(7).trim();
    }

    var extractor = 'text';
    if (expr.endsWith('/text()')) {
      extractor = 'text';
      expr = expr.substring(0, expr.length - 7).trim();
    } else if (expr.endsWith('/html()')) {
      extractor = 'html';
      expr = expr.substring(0, expr.length - 7).trim();
    } else {
      final attrMatch = _xpathTrailingAttrPattern.firstMatch(expr);
      if (attrMatch != null) {
        extractor = attrMatch.group(1) ?? 'text';
        expr = expr.substring(0, attrMatch.start).trim();
      }
    }

    if (expr.isEmpty ||
        expr.contains('(') ||
        expr.contains('::') ||
        expr.contains('|') ||
        expr.contains('..')) {
      throw const UnsupportedRuleException(
        'Complex XPath expression requires remote proxy',
      );
    }

    final rootElements = _toHtmlElements(source);
    if (rootElements.isEmpty) {
      return (elements: const <dom.Element>[], extractor: extractor);
    }

    if (expr == '.' || expr == './') {
      return (elements: rootElements, extractor: extractor);
    }

    final steps = _splitXPathSteps(expr);
    if (steps.isEmpty) {
      return (elements: const <dom.Element>[], extractor: extractor);
    }

    var current = rootElements;
    for (final item in steps) {
      var rest = item.step;
      int? pickIndex;
      final cssAttrs = StringBuffer();

      for (final match in _xpathPredicatePattern.allMatches(item.step)) {
        final pred = (match.group(1) ?? '').trim();
        final intIdx = int.tryParse(pred);
        if (intIdx != null) {
          if (intIdx <= 0) {
            throw const UnsupportedRuleException(
              'Complex XPath index predicate requires remote proxy',
            );
          }
          pickIndex = intIdx - 1;
          continue;
        }

        final eqMatch = _xpathAttrEqPattern.firstMatch(pred);
        if (eqMatch != null) {
          final attr = eqMatch.group(1)!;
          final val = (eqMatch.group(2) ?? eqMatch.group(3) ?? '')
              .replaceAll('"', r'\"');
          cssAttrs.write('[$attr="$val"]');
          continue;
        }

        final presMatch = _xpathAttrPresencePattern.firstMatch(pred);
        if (presMatch != null) {
          cssAttrs.write('[${presMatch.group(1)}]');
          continue;
        }

        throw const UnsupportedRuleException(
          'Complex XPath predicate requires remote proxy',
        );
      }

      rest = rest.replaceAll(_xpathPredicatePattern, '').trim();
      final tag = rest.isEmpty ? '*' : rest;
      final stepCss = '$tag$cssAttrs';

      final next = <dom.Element>[];
      for (final base in current) {
        final candidates = _queryCssAcross(<dom.Element>[base], stepCss);
        final filtered = item.descendant
            ? candidates
            : candidates.where((e) => e.parent == base).toList(growable: false);
        if (pickIndex != null) {
          if (pickIndex >= 0 && pickIndex < filtered.length) {
            next.add(filtered[pickIndex]);
          }
        } else {
          next.addAll(filtered);
        }
      }
      current = next;
      if (current.isEmpty) {
        break;
      }
    }

    return (elements: current, extractor: extractor);
  }

  static dynamic _decodeJsonIfString(dynamic source) {
    if (source is Map || source is List) {
      return source;
    }
    if (source is String) {
      try {
        return jsonDecode(source);
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  static String _normalizeJsonPathExpr(String rawRule) {
    var expr = rawRule.trim();
    if (expr.toLowerCase().startsWith('@json:')) {
      expr = expr.substring(6).trim();
    }
    if (!expr.startsWith(r'$')) {
      expr = expr.startsWith('[') ? '\$$expr' : '\$.$expr';
    }
    return expr;
  }

  static List<dynamic> _evaluateElementSelector(dynamic source, String rule) {
    if (_isJsonSelectorForSource(source, rule)) {
      final jsonData = _decodeJsonIfString(source);
      if (jsonData == null) {
        return const <dynamic>[];
      }
      final expr = _normalizeJsonPathExpr(rule);
      try {
        final path = JsonPath(expr);
        final matches = path
            .read(jsonData)
            .map((match) => match.value)
            .where((value) => value != null)
            .toList(growable: false);
        if (matches.length == 1 && matches.first is List) {
          return (matches.first as List)
              .where((item) => item != null)
              .toList(growable: false);
        }
        return matches;
      } catch (_) {
        return const <dynamic>[];
      }
    }

    if (_isXPathRule(rule)) {
      return _runSimpleXPath(source, rule).elements;
    }

    final rootElements = _toHtmlElements(source);
    if (rootElements.isEmpty) {
      return const <dynamic>[];
    }

    var clean = rule;
    if (clean.toLowerCase().startsWith('@css:')) {
      clean = clean.substring(5).trim();
      return _queryCssAcross(rootElements, clean);
    }
    if (clean.startsWith('@@')) {
      clean = clean.substring(2).trim();
    }

    final segments = clean
        .split('@')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList(growable: false);
    if (segments.isEmpty) {
      return const <dynamic>[];
    }

    var current = rootElements;
    for (final segment in segments) {
      current = _applyLegadoSegment(current, segment);
      if (current.isEmpty) {
        return const <dynamic>[];
      }
    }
    return current;
  }

  static String _evaluateJsonString(dynamic source, String rule) {
    final jsonData = _decodeJsonIfString(source);
    if (jsonData == null) {
      return '';
    }
    final expr = _normalizeJsonPathExpr(rule);
    if (jsonData is Map && expr.startsWith(r'$.')) {
      final simpleKey = expr.substring(2);
      if (!simpleKey.contains('.') &&
          !simpleKey.contains('[') &&
          !simpleKey.contains('*') &&
          jsonData.containsKey(simpleKey)) {
        final direct = jsonData[simpleKey];
        if (direct == null) {
          return '';
        }
        if (direct is List) {
          return direct
              .where((e) => e != null)
              .map((e) => e.toString())
              .where((s) => s.isNotEmpty)
              .join('\n');
        }
        return direct.toString();
      }
    }
    try {
      final path = JsonPath(expr);
      final values = <String>[];
      for (final match in path.read(jsonData)) {
        final val = match.value;
        if (val == null) {
          continue;
        }
        if (val is List) {
          for (final item in val) {
            if (item != null && item.toString().isNotEmpty) {
              values.add(item.toString());
            }
          }
        } else {
          final str = val.toString();
          if (str.isNotEmpty) {
            values.add(str);
          }
        }
      }
      return values.join('\n');
    } catch (_) {
      return '';
    }
  }

  static bool _looksLikeSelectorSegment(String segment) {
    final lower = segment.toLowerCase();
    if (lower == 'children' ||
        lower.startsWith('class.') ||
        lower.startsWith('id.') ||
        lower.startsWith('tag.') ||
        lower.startsWith('text.')) {
      return true;
    }
    return segment.contains('.') ||
        segment.contains('#') ||
        segment.contains('[') ||
        segment.contains(']') ||
        segment.contains('>') ||
        segment.contains('+') ||
        segment.contains('~') ||
        segment.contains(':') ||
        segment.contains('*') ||
        segment.contains(' ');
  }

  static const Set<String> _commonHtmlTagNames = <String>{
    'a',
    'p',
    'div',
    'span',
    'h1',
    'h2',
    'h3',
    'h4',
    'h5',
    'h6',
    'li',
    'ul',
    'ol',
    'img',
    'em',
    'strong',
    'b',
    'i',
    'dd',
    'dt',
    'dl',
    'tr',
    'td',
    'th',
    'tbody',
    'thead',
    'table',
    'section',
    'article',
    'header',
    'footer',
    'main',
    'nav',
    'pre',
    'code',
    'blockquote',
    'small',
    'font',
    'label',
  };

  static String _evaluateHtmlString(
    dynamic source,
    String rule,
    String? baseUrl,
  ) {
    if (_isXPathRule(rule)) {
      final result = _runSimpleXPath(source, rule);
      if (result.elements.isEmpty) {
        return '';
      }
      return _extractFromElements(result.elements, result.extractor, baseUrl);
    }

    final rootElements = _toHtmlElements(source);
    if (rootElements.isEmpty) {
      return '';
    }

    var clean = rule;
    var isCssMode = false;
    if (clean.toLowerCase().startsWith('@css:')) {
      isCssMode = true;
      clean = clean.substring(5).trim();
    } else if (clean.startsWith('@@')) {
      clean = clean.substring(2).trim();
    }

    if (isCssMode) {
      final lastAt = clean.lastIndexOf('@');
      if (lastAt >= 0) {
        final cssPart = clean.substring(0, lastAt).trim();
        final extractor = clean.substring(lastAt + 1).trim();
        final selected = cssPart.isEmpty
            ? rootElements
            : _queryCssAcross(rootElements, cssPart);
        if (selected.isEmpty) {
          return '';
        }
        return _extractFromElements(
          selected,
          extractor.isEmpty ? 'text' : extractor,
          baseUrl,
        );
      }
      final selected = _queryCssAcross(rootElements, clean);
      if (selected.isEmpty) {
        return '';
      }
      return _extractFromElements(selected, 'text', baseUrl);
    }

    final segments = clean
        .split('@')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList(growable: false);
    if (segments.isEmpty) {
      return _extractFromElements(rootElements, 'text', baseUrl);
    }

    final last = segments.last;
    final lastLower = last.toLowerCase();
    final isKnownTerminal = _terminalExtractors.contains(lastLower) ||
        lastLower.startsWith('attr.');
    final isLikelyAttr = segments.length >= 2 &&
        !_looksLikeSelectorSegment(last) &&
        (isKnownTerminal ||
            lastLower.startsWith('data-') ||
            lastLower.startsWith('aria-') ||
            lastLower.startsWith('on') ||
            !_commonHtmlTagNames.contains(lastLower));

    if (isKnownTerminal || isLikelyAttr) {
      final selectorSegments = segments.sublist(0, segments.length - 1);
      var current = rootElements;
      for (final segment in selectorSegments) {
        current = _applyLegadoSegment(current, segment);
        if (current.isEmpty) {
          return '';
        }
      }
      final extracted = _extractFromElements(current, last, baseUrl);
      if (extracted.isNotEmpty ||
          isKnownTerminal ||
          !_commonHtmlTagNames.contains(lastLower)) {
        return extracted;
      }
    }

    var current = rootElements;
    for (final segment in segments) {
      current = _applyLegadoSegment(current, segment);
      if (current.isEmpty) {
        return '';
      }
    }
    return _extractFromElements(current, 'text', baseUrl);
  }

  static List<dom.Element> _toHtmlElements(dynamic source) {
    if (source is dom.Element) {
      return <dom.Element>[source];
    }
    if (source is dom.Document) {
      final body = source.body ?? source.documentElement;
      return body != null ? <dom.Element>[body] : const <dom.Element>[];
    }
    if (source is String) {
      final doc = html_parser.parse(source);
      final root = doc.documentElement ?? doc.body;
      return root != null ? <dom.Element>[root] : const <dom.Element>[];
    }
    return const <dom.Element>[];
  }

  static bool _elementMatchesSimpleSelector(dom.Element el, String selector) {
    final trimmed = selector.trim();
    if (trimmed.isEmpty) {
      return false;
    }
    if (trimmed == '*') {
      return true;
    }
    if (trimmed.contains(' ') ||
        trimmed.contains('>') ||
        trimmed.contains('+') ||
        trimmed.contains('~') ||
        trimmed.contains(':')) {
      return false;
    }
    var rest = trimmed;
    final attrMatches = RegExp(r'\[([^\]]+)\]').allMatches(rest).toList();
    for (final m in attrMatches) {
      final expr = (m.group(1) ?? '').trim();
      final eqIdx = expr.indexOf('=');
      if (eqIdx < 0) {
        if (!el.attributes.containsKey(expr)) {
          return false;
        }
      } else {
        final attrName = expr.substring(0, eqIdx).trim();
        var rawVal = expr.substring(eqIdx + 1).trim();
        if ((rawVal.startsWith('"') && rawVal.endsWith('"')) ||
            (rawVal.startsWith("'") && rawVal.endsWith("'"))) {
          rawVal = rawVal.substring(1, rawVal.length - 1);
        }
        if (attrName.endsWith('*')) {
          final actual = el.attributes[attrName.substring(0, attrName.length - 1)] ?? '';
          if (!actual.contains(rawVal)) {
            return false;
          }
        } else if (attrName.endsWith('^')) {
          final actual = el.attributes[attrName.substring(0, attrName.length - 1)] ?? '';
          if (!actual.startsWith(rawVal)) {
            return false;
          }
        } else if (attrName.endsWith(r'$')) {
          final actual = el.attributes[attrName.substring(0, attrName.length - 1)] ?? '';
          if (!actual.endsWith(rawVal)) {
            return false;
          }
        } else if (el.attributes[attrName] != rawVal) {
          return false;
        }
      }
    }
    rest = rest.replaceAll(RegExp(r'\[[^\]]+\]'), '');

    final idMatch = RegExp(r'#([A-Za-z0-9_\-]+)').allMatches(rest);
    for (final m in idMatch) {
      if (el.id != m.group(1)) {
        return false;
      }
    }
    rest = rest.replaceAll(RegExp(r'#[A-Za-z0-9_\-]+'), '');

    final classMatches = RegExp(r'\.([A-Za-z0-9_\-]+)').allMatches(rest);
    for (final m in classMatches) {
      if (!el.classes.contains(m.group(1))) {
        return false;
      }
    }
    rest = rest.replaceAll(RegExp(r'\.[A-Za-z0-9_\-]+'), '').trim();

    if (rest.isNotEmpty && el.localName?.toLowerCase() != rest.toLowerCase()) {
      return false;
    }
    return true;
  }

  static List<dom.Element> _queryCssAcross(
    List<dom.Element> bases,
    String cssSelector,
  ) {
    final result = <dom.Element>[];
    final seen = <dom.Element>{};
    final commaParts = _splitCombinators(cssSelector, const <String>[','])
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList(growable: false);
    for (final base in bases) {
      for (final part in commaParts) {
        if (_elementMatchesSimpleSelector(base, part) && seen.add(base)) {
          result.add(base);
        }
      }
      try {
        for (final el in base.querySelectorAll(cssSelector)) {
          if (seen.add(el)) {
            result.add(el);
          }
        }
      } catch (_) {
        // Ignore invalid CSS selector syntax.
      }
    }
    return result;
  }

  static String _ownText(dom.Element element) {
    final buf = StringBuffer();
    for (final node in element.nodes) {
      if (node.nodeType == dom.Node.TEXT_NODE) {
        buf.write(node.text ?? '');
      }
    }
    return buf.toString();
  }

  static List<dom.Element> _queryElementsContainingOwnText(
    List<dom.Element> bases,
    String needle,
  ) {
    final q = needle.trim().toLowerCase();
    if (q.isEmpty) {
      return const <dom.Element>[];
    }
    final result = <dom.Element>[];
    final seen = <dom.Element>{};
    void visit(dom.Element el) {
      if (_ownText(el).toLowerCase().contains(q) && seen.add(el)) {
        result.add(el);
      }
      for (final child in el.children) {
        visit(child);
      }
    }
    for (final base in bases) {
      visit(base);
    }
    return result;
  }

  static final RegExp _bracketIndexPattern = RegExp(
    r'\[(\!?[0-9,\s:\-]+)\]$',
  );
  static final RegExp _colonIndexPattern = RegExp(
    r'(!|\.)(-?\d+(?::-?\d+)*)$',
  );

  static List<int> _expandBracketTokens(String spec, int len) {
    if (len <= 0) {
      return const <int>[];
    }
    final indices = <int>[];
    for (final rawToken in spec.split(',')) {
      final token = rawToken.trim();
      if (token.isEmpty) {
        continue;
      }
      if (!token.contains(':')) {
        final single = int.tryParse(token);
        if (single == null) {
          continue;
        }
        final resolved = single < 0 ? len + single : single;
        if (resolved >= 0 && resolved < len) {
          indices.add(resolved);
        }
        continue;
      }
      final parts = token.split(':').map((p) => p.trim()).toList();
      final startX = parts[0].isEmpty ? null : int.tryParse(parts[0]);
      final endX = parts.length > 1 && parts[1].isNotEmpty
          ? int.tryParse(parts[1])
          : null;
      final stepX = parts.length > 2 && parts[2].isNotEmpty
          ? (int.tryParse(parts[2]) ?? 1)
          : 1;

      var start = startX ?? 0;
      if (start < 0) {
        start += len;
      }
      var end = endX ?? (len - 1);
      if (end < 0) {
        end += len;
      }
      if ((start < 0 && end < 0) || (start >= len && end >= len)) {
        continue;
      }
      start = start.clamp(0, len - 1);
      end = end.clamp(0, len - 1);
      if (start == end || stepX.abs() >= len) {
        indices.add(start);
        continue;
      }
      final step = stepX == 0 ? 1 : stepX.abs();
      if (end > start) {
        for (var i = start; i <= end; i += step) {
          indices.add(i);
        }
      } else {
        for (var i = start; i >= end; i -= step) {
          indices.add(i);
        }
      }
    }
    return indices;
  }

  static List<dom.Element> _applyLegadoSegment(
    List<dom.Element> bases,
    String segment,
  ) {
    if (segment == 'children') {
      return bases.expand((e) => e.children).toList(growable: false);
    }

    var selector = segment.trim();
    bool excludeMode = false;
    String? bracketSpec;
    List<int>? dotIndices;

    final bracketMatch = _bracketIndexPattern.firstMatch(selector);
    if (bracketMatch != null) {
      var spec = (bracketMatch.group(1) ?? '').trim();
      if (spec.startsWith('!')) {
        excludeMode = true;
        spec = spec.substring(1).trim();
      }
      bracketSpec = spec;
      selector = selector.substring(0, bracketMatch.start).trim();
    } else {
      final colonMatch = _colonIndexPattern.firstMatch(selector);
      if (colonMatch != null) {
        excludeMode = colonMatch.group(1) == '!';
        dotIndices = <int>[];
        for (final raw in (colonMatch.group(2) ?? '').split(':')) {
          final idx = int.tryParse(raw.trim());
          if (idx != null) {
            dotIndices.add(idx);
          }
        }
        selector = selector.substring(0, colonMatch.start).trim();
      }
    }

    final List<dom.Element> matched;
    if (selector.isEmpty) {
      matched = bases.expand((e) => e.children).toList(growable: false);
    } else if (selector.toLowerCase().startsWith('text.')) {
      matched = _queryElementsContainingOwnText(
        bases,
        selector.substring(5),
      );
    } else {
      final cssSelector = _toCssSelector(selector);
      matched = _queryCssAcross(bases, cssSelector);
    }

    if (matched.isEmpty) {
      return const <dom.Element>[];
    }

    if (bracketSpec != null) {
      final resolved = _expandBracketTokens(bracketSpec, matched.length);
      if (excludeMode) {
        final excludedSet = resolved.toSet();
        final filtered = <dom.Element>[];
        for (var i = 0; i < matched.length; i++) {
          if (!excludedSet.contains(i)) {
            filtered.add(matched[i]);
          }
        }
        return filtered;
      }
      return resolved.map((i) => matched[i]).toList(growable: false);
    }

    if (dotIndices != null && dotIndices.isNotEmpty) {
      if (excludeMode) {
        final excludedSet = dotIndices
            .map((idx) => idx < 0 ? matched.length + idx : idx)
            .toSet();
        final filtered = <dom.Element>[];
        for (var i = 0; i < matched.length; i++) {
          if (!excludedSet.contains(i)) {
            filtered.add(matched[i]);
          }
        }
        return filtered;
      }
      final picked = <dom.Element>[];
      final seen = <int>{};
      for (final idx in dotIndices) {
        final normalized = idx < 0 ? matched.length + idx : idx;
        if (normalized >= 0 &&
            normalized < matched.length &&
            seen.add(normalized)) {
          picked.add(matched[normalized]);
        }
      }
      return picked;
    }

    return matched;
  }

  static String _toCssSelector(String selector) {
    final trimmed = selector.trim();
    if (trimmed.startsWith('class.')) {
      final classes = trimmed
          .substring(6)
          .trim()
          .split(RegExp(r'\s+'))
          .where((c) => c.isNotEmpty)
          .map((c) => '.$c')
          .join();
      return classes.isEmpty ? '*' : classes;
    }
    if (trimmed.startsWith('id.')) {
      final id = trimmed.substring(3).trim();
      return id.isEmpty ? '*' : '#$id';
    }
    if (trimmed.startsWith('tag.')) {
      final tag = trimmed.substring(4).trim();
      return tag.isEmpty ? '*' : tag;
    }
    return trimmed;
  }

  static String _extractFromElements(
    List<dom.Element> elements,
    String extractor,
    String? baseUrl,
  ) {
    final lower = extractor.toLowerCase();
    if (lower == 'html' || lower == 'all' || lower == 'outerhtml') {
      return elements
          .map((e) => lower == 'html' ? e.innerHtml : e.outerHtml)
          .join('\n')
          .trim();
    }
    if (lower == 'text') {
      return elements.map((e) => e.text.trim()).where((s) => s.isNotEmpty).join('\n');
    }
    if (lower == 'owntext' || lower == 'textnodes') {
      final parts = <String>[];
      for (final element in elements) {
        for (final node in element.nodes) {
          if (node.nodeType == dom.Node.TEXT_NODE) {
            final t = (node.text ?? '').trim();
            if (t.isNotEmpty) {
              parts.add(t);
            }
          }
        }
      }
      return parts.join('\n');
    }

    final attrName = lower.startsWith('attr.')
        ? extractor.substring(5)
        : extractor;
    final attrLower = attrName.toLowerCase();
    for (final element in elements) {
      final rawAttr = element.attributes[attrName] ??
          element.attributes[attrLower];
      if (rawAttr != null && rawAttr.trim().isNotEmpty) {
        final trimmed = rawAttr.trim();
        if ((attrLower == 'href' ||
                attrLower == 'src' ||
                attrLower == 'data-src' ||
                attrLower == 'data-original' ||
                attrLower == 'data-url' ||
                attrLower == 'data-lazy-src') &&
            baseUrl != null &&
            baseUrl.isNotEmpty) {
          return resolveUrl(baseUrl, trimmed);
        }
        return trimmed;
      }
    }
    return '';
  }

  static bool hasTemplateOrPutGet(String rule) {
    return rule.contains('{{') ||
        RegExp(r'@(?:put|get):\{', caseSensitive: false).hasMatch(rule);
  }

  static List<String> splitTopLevelCombinators(
    String input,
    List<String> delimiters,
  ) {
    final parts = <String>[];
    final buf = StringBuffer();
    var braceDepth = 0;
    var bracketDepth = 0;
    var parenDepth = 0;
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
      } else if (ch == '}' && braceDepth > 0) {
        braceDepth--;
      } else if (ch == '[') {
        bracketDepth++;
      } else if (ch == ']' && bracketDepth > 0) {
        bracketDepth--;
      } else if (ch == '(') {
        parenDepth++;
      } else if (ch == ')' && parenDepth > 0) {
        parenDepth--;
      } else if (braceDepth == 0 && bracketDepth == 0 && parenDepth == 0) {
        String? matchedDelim;
        for (final delim in delimiters) {
          if (input.startsWith(delim, i)) {
            matchedDelim = delim;
            break;
          }
        }
        if (matchedDelim != null) {
          parts.add(buf.toString());
          buf.clear();
          i += matchedDelim.length;
          continue;
        }
      }
      buf.write(ch);
      i++;
    }
    parts.add(buf.toString());
    return parts;
  }

  static int _findMatchingBraceEnd(String input, int openBraceIndex) {
    var depth = 0;
    String? quote;
    var i = openBraceIndex;
    while (i < input.length) {
      final ch = input[i];
      if (quote != null) {
        if (ch == r'\' && i + 1 < input.length) {
          i += 2;
          continue;
        }
        if (ch == quote) {
          quote = null;
        }
        i++;
        continue;
      }
      if (ch == '"' || ch == "'") {
        quote = ch;
      } else if (ch == '{') {
        depth++;
      } else if (ch == '}') {
        depth--;
        if (depth == 0) {
          return i;
        }
      }
      i++;
    }
    return -1;
  }

  static ({String cleanedRule, Map<String, String> putRules}) extractPutRules(
    String rule,
  ) {
    final putMap = <String, String>{};
    final out = StringBuffer();
    final putPrefix = RegExp(r'@put:\s*\{', caseSensitive: false);
    var cursor = 0;
    while (cursor < rule.length) {
      final match = putPrefix.firstMatch(rule.substring(cursor));
      if (match == null) {
        out.write(rule.substring(cursor));
        break;
      }
      final absStart = cursor + match.start;
      final openBrace = cursor + match.end - 1;
      final closeBrace = _findMatchingBraceEnd(rule, openBrace);
      if (closeBrace < 0) {
        out.write(rule.substring(cursor));
        break;
      }
      out.write(rule.substring(cursor, absStart));
      final rawMap = rule.substring(openBrace, closeBrace + 1).trim();
      var decodedOk = false;
      try {
        final decoded = jsonDecode(rawMap);
        if (decoded is Map) {
          for (final entry in decoded.entries) {
            if (entry.key != null && entry.value != null) {
              putMap[entry.key.toString()] = entry.value.toString();
            }
          }
          decodedOk = true;
        }
      } catch (_) {}

      if (!decodedOk && rawMap.length >= 2) {
        final inner = rawMap.substring(1, rawMap.length - 1);
        for (final pair in splitTopLevelCombinators(inner, const <String>[','])) {
          final colonIdx = pair.indexOf(':');
          if (colonIdx > 0) {
            var k = pair.substring(0, colonIdx).trim();
            var v = pair.substring(colonIdx + 1).trim();
            if ((k.startsWith('"') && k.endsWith('"')) ||
                (k.startsWith("'") && k.endsWith("'"))) {
              k = k.substring(1, k.length - 1);
            }
            if ((v.startsWith('"') && v.endsWith('"')) ||
                (v.startsWith("'") && v.endsWith("'"))) {
              v = v.substring(1, v.length - 1);
            }
            if (k.isNotEmpty) {
              putMap[k] = v;
            }
          }
        }
      }
      cursor = closeBrace + 1;
    }
    return (cleanedRule: out.toString().trim(), putRules: putMap);
  }

  static String _stringifyNode(dynamic source) {
    if (source == null) {
      return '';
    }
    if (source is String) {
      return source;
    }
    if (source is dom.Element) {
      return source.outerHtml;
    }
    if (source is dom.Document) {
      return source.outerHtml;
    }
    return source.toString();
  }

  static String cleanContentHtml(String rawHtmlOrText) {
    if (rawHtmlOrText.trim().isEmpty) {
      return '';
    }
    var cleaned = rawHtmlOrText
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .replaceAll(_scriptStyleRegex, '\n')
        .replaceAll(_brRegex, '\n')
        .replaceAll(_blockBreakRegex, '\n\n')
        .replaceAll(_anyTagRegex, '');

    cleaned = cleaned
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&apos;', "'")
        .replaceAll('&#39;', "'")
        .replaceAll('&ldquo;', '“')
        .replaceAll('&rdquo;', '”')
        .replaceAll('&hellip;', '……')
        .replaceAll('&mdash;', '—');

    cleaned = cleaned.replaceAllMapped(RegExp(r'&#(\d+);'), (match) {
      final code = int.tryParse(match.group(1) ?? '');
      if (code == null || code <= 0 || code > 0x10FFFF) {
        return match.group(0)!;
      }
      return String.fromCharCode(code);
    });

    final lines = cleaned.split('\n');
    final paragraphs = <String>[];
    for (final rawLine in lines) {
      final line = rawLine.replaceAll(RegExp(r'[ \t\u00A0]+'), ' ').trim();
      if (line.isNotEmpty) {
        paragraphs.add(line);
      }
    }
    return paragraphs.join('\n\n');
  }
}
