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
          if (rawHeaders is Map) {
            for (final entry in rawHeaders.entries) {
              if (entry.key is String && entry.value != null) {
                headers[entry.key as String] = entry.value.toString();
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
    );
  }

  static String resolveUrl(String baseUrl, String target) {
    final trimmed = target.trim();
    if (trimmed.isEmpty) {
      return '';
    }
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }
    try {
      return Uri.parse(baseUrl).resolve(trimmed).toString();
    } catch (_) {
      return trimmed;
    }
  }

  static List<dynamic> selectElements(dynamic source, String? rule) {
    if (rule == null || rule.trim().isEmpty) {
      return const <dynamic>[];
    }
    final trimmed = rule.trim();
    _guardJsRule(trimmed);

    final alternatives = trimmed.split('||');
    for (final alt in alternatives) {
      final candidate = alt.trim();
      if (candidate.isEmpty) {
        continue;
      }
      final results = _evaluateElementSelector(source, candidate);
      if (results.isNotEmpty) {
        return results;
      }
    }
    return const <dynamic>[];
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

    final alternatives = rawRule.split('||');
    for (final alt in alternatives) {
      final branch = alt.trim();
      if (branch.isEmpty) {
        continue;
      }
      if (branch.contains('&&')) {
        final joined = branch
            .split('&&')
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
    } else if (_isJsonRule(selectorPart)) {
      value = _evaluateJsonString(source, selectorPart);
    } else {
      value = _evaluateHtmlString(source, selectorPart, baseUrl);
    }

    if (regexPattern != null && regexPattern.isNotEmpty && value.isNotEmpty) {
      try {
        final regex = RegExp(regexPattern, multiLine: true);
        value = replaceFirstOnly
            ? value.replaceFirst(regex, regexReplacement)
            : value.replaceAll(regex, regexReplacement);
      } catch (_) {
        // Ignore invalid regex patterns gracefully.
      }
    }

    return value.trim();
  }

  static bool _isJsonRule(String rule) {
    return rule.startsWith(r'$.') ||
        rule.startsWith(r'$[') ||
        rule.toLowerCase().startsWith('@json:');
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

  static List<dynamic> _evaluateElementSelector(dynamic source, String rule) {
    if (_isJsonRule(rule)) {
      final jsonData = _decodeJsonIfString(source);
      if (jsonData == null) {
        return const <dynamic>[];
      }
      final expr = rule.toLowerCase().startsWith('@json:')
          ? rule.substring(6).trim()
          : rule;
      try {
        final path = JsonPath(expr);
        return path
            .read(jsonData)
            .map((match) => match.value)
            .where((value) => value != null)
            .toList(growable: false);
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
    final expr = rule.toLowerCase().startsWith('@json:')
        ? rule.substring(6).trim()
        : rule;
    try {
      final path = JsonPath(expr);
      final values = path
          .read(jsonData)
          .map((match) => match.value)
          .where((value) => value != null)
          .map((value) => value.toString())
          .where((s) => s.isNotEmpty)
          .toList(growable: false);
      return values.join('\n');
    } catch (_) {
      return '';
    }
  }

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
    if (clean.toLowerCase().startsWith('@css:')) {
      clean = clean.substring(5).trim();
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
    final isTerminalExtractor = _terminalExtractors.contains(lastLower) ||
        lastLower.startsWith('attr.');

    final selectorSegments = isTerminalExtractor
        ? segments.sublist(0, segments.length - 1)
        : segments;
    final extractor = isTerminalExtractor ? last : 'text';

    var current = rootElements;
    for (final segment in selectorSegments) {
      current = _applyLegadoSegment(current, segment);
      if (current.isEmpty) {
        return '';
      }
    }

    return _extractFromElements(current, extractor, baseUrl);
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

  static List<dom.Element> _queryCssAcross(
    List<dom.Element> bases,
    String cssSelector,
  ) {
    final result = <dom.Element>[];
    for (final base in bases) {
      try {
        result.addAll(base.querySelectorAll(cssSelector));
      } catch (_) {
        // Ignore invalid CSS selector syntax.
      }
    }
    return result;
  }

  static List<dom.Element> _applyLegadoSegment(
    List<dom.Element> bases,
    String segment,
  ) {
    if (segment == 'children') {
      return bases.expand((e) => e.children).toList(growable: false);
    }

    // Extract optional trailing exclusion (!0:1) or index (.0, .-1).
    var selector = segment;
    final List<int> excludedIndices = <int>[];
    int? pickIndex;

    final excludeMatch = RegExp(r'!([\d:\-]+)$').firstMatch(selector);
    if (excludeMatch != null) {
      selector = selector.substring(0, excludeMatch.start);
      for (final raw in (excludeMatch.group(1) ?? '').split(':')) {
        final idx = int.tryParse(raw);
        if (idx != null) {
          excludedIndices.add(idx);
        }
      }
    } else {
      final indexMatch = RegExp(r'\.(-?\d+)$').firstMatch(selector);
      if (indexMatch != null) {
        selector = selector.substring(0, indexMatch.start);
        pickIndex = int.tryParse(indexMatch.group(1) ?? '');
      }
    }

    final cssSelector = _toCssSelector(selector);
    final matched = _queryCssAcross(bases, cssSelector);
    if (matched.isEmpty) {
      return const <dom.Element>[];
    }

    if (pickIndex != null) {
      final normalized =
          pickIndex < 0 ? matched.length + pickIndex : pickIndex;
      if (normalized >= 0 && normalized < matched.length) {
        return <dom.Element>[matched[normalized]];
      }
      return const <dom.Element>[];
    }

    if (excludedIndices.isNotEmpty) {
      final resolvedExcluded = excludedIndices
          .map((idx) => idx < 0 ? matched.length + idx : idx)
          .toSet();
      final filtered = <dom.Element>[];
      for (var i = 0; i < matched.length; i++) {
        if (!resolvedExcluded.contains(i)) {
          filtered.add(matched[i]);
        }
      }
      return filtered;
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
    for (final element in elements) {
      final rawAttr = element.attributes[attrName];
      if (rawAttr != null && rawAttr.trim().isNotEmpty) {
        final trimmed = rawAttr.trim();
        if ((attrName == 'href' ||
                attrName == 'src' ||
                attrName == 'data-src' ||
                attrName == 'data-original') &&
            baseUrl != null &&
            baseUrl.isNotEmpty) {
          return resolveUrl(baseUrl, trimmed);
        }
        return trimmed;
      }
    }
    return '';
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
