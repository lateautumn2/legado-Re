import 'dart:convert';

import 'package:charset/charset.dart';
import 'package:core_domain/core_domain.dart';
import 'package:html/parser.dart' as html_parser;
import 'package:rule_engine/src/rule_analyzer.dart';
import 'package:rule_engine/src/source_executor.dart';

class QysgActionResult {
  const QysgActionResult({
    this.value,
    this.refreshExplore = false,
    this.toasts = const <String>[],
  });

  final dynamic value;
  final bool refreshExplore;
  final List<String> toasts;
}

abstract interface class QysgSourceExecutorPort {
  Future<List<ExploreKind>> getFinds(BookSource source);

  Future<List<SearchResultItem>> find(
    BookSource source,
    String url, {
    int page = 1,
  });

  Future<List<SearchResultItem>> search(
    BookSource source,
    String keyword, {
    int page = 1,
  });

  Future<Book> getBookInfo(BookSource source, String bookUrl);

  Future<List<BookChapter>> getChapterList(BookSource source, Book book);

  Future<String> getContent(
    BookSource source,
    Book book,
    BookChapter chapter,
  );

  Future<String?> getLoginUrl(BookSource source);

  Future<dynamic> evalJs(BookSource source, String js);

  Future<QysgActionResult> runAction(
    BookSource source,
    String js, {
    Map<String, String> cacheUpdates = const <String, String>{},
    Map<String, String>? loginInfo,
  });

  Future<void> dispose();
}

class QysgBridgeHelpers {
  const QysgBridgeHelpers._();

  static String normalizeQysgUrl(String rawUrl) {
    final trimmed = rawUrl.trim();
    if (trimmed.startsWith('http2://')) {
      return 'https://${trimmed.substring(8)}';
    }
    if (trimmed.startsWith('https2://')) {
      return 'https://${trimmed.substring(9)}';
    }
    return trimmed;
  }

  static String stripQysgUrlOptions(String rawUrl) {
    var clean = rawUrl.trim();
    final idx = clean.indexOf(',{');
    if (idx > 0) {
      clean = clean.substring(0, idx).trim();
    }
    return normalizeQysgUrl(clean);
  }

  static Map<String, String> unwrapHeadersJson(Object? raw) {
    dynamic current = raw;
    for (var depth = 0; depth < 3; depth++) {
      if (current is Map) {
        final out = <String, String>{};
        for (final entry in current.entries) {
          if (entry.key != null && entry.value != null) {
            out[entry.key.toString()] = entry.value.toString();
          }
        }
        return out;
      }
      if (current is String) {
        final trimmed = current.trim();
        if (trimmed.isEmpty || trimmed == 'null' || trimmed == 'undefined') {
          return const <String, String>{};
        }
        try {
          current = jsonDecode(trimmed);
          continue;
        } catch (_) {
          return const <String, String>{};
        }
      }
      break;
    }
    return const <String, String>{};
  }

  static String utf8ToGbkUrlEncoded(String value) {
    if (value.isEmpty) {
      return '';
    }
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

  static final RegExp _introHtmlTagPattern = RegExp(r'<[a-zA-Z/][^>]*>');
  static final RegExp _introHtmlEntityPattern = RegExp(
    r'&(?:nbsp|amp|lt|gt|quot|apos|ldquo|rdquo|hellip|mdash|#\d+|#x[0-9a-fA-F]+);',
    caseSensitive: false,
  );
  static final RegExp _escapedIntroTagPattern = RegExp(
    r'&lt;\s*/?\s*(?:p|br|div|span|b|strong|i|em|font|a|li|ul|ol|h[1-6])\b',
    caseSensitive: false,
  );

  static String _cleanIntroLines(String input) {
    final normalized = input
        .replaceAll('\u00A0', ' ')
        .replaceAll('\u200B', '')
        .replaceAll('\uFEFF', '')
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n');
    final lines = <String>[];
    var lastWasBlank = false;
    for (final rawLine in normalized.split('\n')) {
      final line = rawLine
          .replaceAll(RegExp(r'^[ \t\u3000]+|[ \t\u3000]+$'), '')
          .replaceAll(RegExp(r'[ \t]+'), ' ');
      if (line.isEmpty) {
        if (lines.isNotEmpty && !lastWasBlank) {
          lines.add('');
          lastWasBlank = true;
        }
      } else {
        lines.add(line);
        lastWasBlank = false;
      }
    }
    while (lines.isNotEmpty && lines.last.isEmpty) {
      lines.removeLast();
    }
    return lines.join('\n');
  }

  static String normalizeIntro(String raw) {
    var text = raw.trim();
    if (text.isEmpty) {
      return '';
    }
    var forceHtml = false;
    if (text.toLowerCase().startsWith('@html:')) {
      text = text.substring(6).trim();
      forceHtml = true;
    }
    // Some QYSG sources double-escape newlines as literal `\n`.
    if (text.contains(r'\n') || text.contains(r'\r\n')) {
      text = text.replaceAll(r'\r\n', '\n').replaceAll(r'\n', '\n');
    }
    if (_escapedIntroTagPattern.hasMatch(text)) {
      text = text
          .replaceAll('&lt;', '<')
          .replaceAll('&gt;', '>')
          .replaceAll('&quot;', '"')
          .replaceAll('&#39;', "'")
          .replaceAll('&apos;', "'")
          .replaceAll('&amp;', '&');
      forceHtml = true;
    }
    if (forceHtml ||
        _introHtmlTagPattern.hasMatch(text) ||
        _introHtmlEntityPattern.hasMatch(text)) {
      return htmlToText(text);
    }
    return _cleanIntroLines(text);
  }

  static String htmlToText(String html) {
    final trimmed = html.trim();
    if (trimmed.isEmpty) {
      return '';
    }
    final sanitized = trimmed
        .replaceAll(
          RegExp(r'<script\b[^>]*>[\s\S]*?</script>', caseSensitive: false),
          '',
        )
        .replaceAll(
          RegExp(r'<style\b[^>]*>[\s\S]*?</style>', caseSensitive: false),
          '',
        )
        .replaceAll(RegExp(r'<img\b[^>]*>', caseSensitive: false), '');
    final withLineBreaks = sanitized
        .replaceAll(RegExp(r'<br\s*/?>[ \t\r\n]*', caseSensitive: false), '\n')
        .replaceAll(
          RegExp(r'</(?:p|div|li|h[1-6]|tr)>[ \t\r\n]*', caseSensitive: false),
          '\n\n',
        )
        .replaceAll(
          RegExp(
            r'<(?:p|div|li|h[1-6]|tr)\b[^>]*>[ \t\r\n]*',
            caseSensitive: false,
          ),
          '\n',
        );
    final doc = html_parser.parseFragment(withLineBreaks);
    return _cleanIntroLines(doc.text ?? '');
  }

  static final RegExp _titleTagRegex = RegExp(
    r'<title[^>]*>([\s\S]*?)</title>',
    caseSensitive: false,
  );

  static final RegExp _jsdBeaconRegex = RegExp(
    r'/cdn-cgi/challenge-platform/(?:h/[^/]+/)?scripts/jsd/[^\s"\x27<>]*',
    caseSensitive: false,
  );

  /// Classifies the HTML `<title>` into a safe diagnostic token without ever
  /// leaking actual book or page titles.
  static String classifyTitleForDiagnostics(String body) {
    final prefix = body.length > 16384 ? body.substring(0, 16384) : body;
    final titleLower =
        (_titleTagRegex.firstMatch(prefix.toLowerCase())?.group(1) ?? '').trim();
    if (titleLower.isEmpty) return 'empty';
    if (titleLower.contains('just a moment') ||
        titleLower.contains('verify yourself') ||
        titleLower.contains('checking your browser') ||
        titleLower.contains('attention required! | cloudflare') ||
        titleLower.contains('please wait... | cloudflare') ||
        titleLower == 'ddos-guard') {
      return 'cf_en';
    }
    if (titleLower.contains('请稍候') ||
        titleLower.contains('正在验证') ||
        titleLower.contains('安全验证') ||
        titleLower.contains('安全检查')) {
      return 'cf_zh';
    }
    return 'normal';
  }

  /// Returns `null` when the response is not an anti-bot challenge, or a short
  /// sanitized rule tag explaining why it was classified as one (safe for logs).
  static String? antiBotChallengeReason({
    required int statusCode,
    Map<String, String> headers = const <String, String>{},
    required String body,
  }) {
    final lowerHeaders = <String, String>{
      for (final entry in headers.entries)
        entry.key.toLowerCase(): entry.value.toLowerCase(),
    };
    final cfMitigated = lowerHeaders['cf-mitigated'] ?? '';
    if (cfMitigated.contains('challenge')) {
      return 'cf_mitigated';
    }

    final prefix = body.length > 65536 ? body.substring(0, 65536) : body;
    final lower = prefix.toLowerCase();
    final titleMatch = _titleTagRegex.firstMatch(lower);
    final titleLower = (titleMatch?.group(1) ?? '').trim();
    final isChallengeTitle = titleLower.contains('just a moment') ||
        titleLower.contains('verify yourself') ||
        titleLower.contains('checking your browser') ||
        titleLower.contains('attention required! | cloudflare') ||
        titleLower.contains('please wait... | cloudflare') ||
        titleLower.contains('请稍候') ||
        titleLower.contains('正在验证') ||
        titleLower.contains('安全验证') ||
        titleLower.contains('安全检查') ||
        titleLower == 'ddos-guard';

    final withoutJsd = lower.replaceAll(_jsdBeaconRegex, '');
    final hasActivePlatform = withoutJsd.contains('/cdn-cgi/challenge-platform/');

    String? strictDomReason() {
      if (lower.contains('_cf_chl_opt')) return 'chl_opt';
      if (lower.contains('cf-browser-verification')) return 'browser_verif';
      if (lower.contains('id="cf-challenge-running"') ||
          lower.contains("id='cf-challenge-running'")) {
        return 'challenge_running';
      }
      if (lower.contains('checking your browser before accessing')) {
        return 'checking_browser';
      }
      return null;
    }

    final strictReason = strictDomReason();
    final hasForm = lower.contains('id="challenge-form"') ||
        lower.contains("id='challenge-form'");
    final hasTurnstile = lower.contains('class="cf-turnstile"') ||
        lower.contains("class='cf-turnstile'") ||
        lower.contains('challenges.cloudflare.com/turnstile');

    final server = lowerHeaders['server'] ?? '';
    final isChallengeStatus = statusCode == 403 ||
        statusCode == 503 ||
        statusCode == 429 ||
        statusCode == 202;

    if (isChallengeStatus) {
      if (isChallengeTitle) return 'title';
      if (strictReason != null) return strictReason;
      if (hasActivePlatform) return 'platform';
      if (hasForm) return 'form';
      if (hasTurnstile) return 'turnstile';
      if (server.contains('cloudflare') &&
          (lower.contains('enable javascript and cookies to continue') ||
              lower.contains('cf-challenge') ||
              lower.contains('turnstile/v0/api.js'))) {
        return 'cf_js';
      }
      return null;
    }

    if (statusCode == 200) {
      if (isChallengeTitle) return 'title';
      if (strictReason != null) return strictReason;
      // Only treat `/cdn-cgi/challenge-platform/` (excluding harmless JSD
      // telemetry beacons) as a challenge on HTTP 200 when the page does not
      // already carry a normal non-challenge document title.
      if (hasActivePlatform && titleLower.isEmpty) return 'platform';
      if (hasActivePlatform && withoutJsd.contains('/orchestrate/chl_page')) {
        return 'chl_page';
      }
      return null;
    }

    return null;
  }

  static bool isAntiBotChallenge({
    required int statusCode,
    Map<String, String> headers = const <String, String>{},
    required String body,
  }) =>
      antiBotChallengeReason(
        statusCode: statusCode,
        headers: headers,
        body: body,
      ) !=
      null;
}

class QysgResultMapper {
  const QysgResultMapper._();

  static dynamic _decodeMaybeJson(dynamic raw) {
    if (raw == null) {
      return null;
    }
    if (raw is String) {
      final t = raw.trim();
      if (t.isEmpty || t == 'null' || t == 'undefined') {
        return null;
      }
      if (t.startsWith('[') || t.startsWith('{')) {
        try {
          return jsonDecode(t);
        } catch (_) {
          return raw;
        }
      }
      return raw;
    }
    return raw;
  }

  static String _asStr(Object? v) => v == null ? '' : v.toString().trim();

  static int _asInt(Object? v, {int fallback = 0}) {
    if (v is num) {
      return v.toInt();
    }
    if (v is String) {
      return int.tryParse(v.trim()) ?? fallback;
    }
    return fallback;
  }

  static bool _asBool(Object? v) {
    if (v is bool) {
      return v;
    }
    if (v is num) {
      return v != 0;
    }
    if (v is String) {
      final lower = v.trim().toLowerCase();
      return lower == 'true' || lower == '1';
    }
    return false;
  }

  static BookMediaType _mediaTypeFromCode(Object? rawCode, BookSource source) {
    final fallback = switch (source.type) {
      BookSourceType.audio => BookMediaType.audio,
      BookSourceType.manga => BookMediaType.manga,
      BookSourceType.video => BookMediaType.video,
      BookSourceType.text => BookMediaType.text,
    };
    if (rawCode == null || rawCode.toString().trim().isEmpty) {
      return fallback;
    }
    final code = _asInt(rawCode, fallback: -1);
    return switch (code) {
      0 => BookMediaType.text,
      1 => BookMediaType.audio,
      2 => BookMediaType.manga,
      4 => BookMediaType.video,
      _ => fallback,
    };
  }

  static String _stableOnlineBookId(String sourceUrl, String bookUrl) {
    final input = '$sourceUrl|$bookUrl';
    var hash = 0x811C9DC5;
    for (final unit in input.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0x7FFFFFFF;
    }
    return 'net-${hash.toRadixString(16)}';
  }

  static bool _looksLikeUrlOrPath(String value) {
    final t = value.trim();
    if (t.isEmpty) {
      return false;
    }
    final lower = t.toLowerCase();
    return lower.startsWith('http://') ||
        lower.startsWith('https://') ||
        lower.startsWith('http2://') ||
        lower.startsWith('https2://') ||
        t.startsWith('//') ||
        t.startsWith('/') ||
        t.startsWith('./') ||
        t.startsWith('../');
  }

  static String _resolveUrlIfPath(String base, String raw) {
    final cleaned = QysgBridgeHelpers.stripQysgUrlOptions(raw);
    if (cleaned.isEmpty) {
      return '';
    }
    if (!_looksLikeUrlOrPath(cleaned)) {
      return cleaned;
    }
    if (cleaned.startsWith('//')) {
      final baseUri = Uri.tryParse(base);
      final scheme =
          (baseUri != null && baseUri.hasScheme) ? baseUri.scheme : 'https';
      return '$scheme:$cleaned';
    }
    if (base.isEmpty || !base.toLowerCase().startsWith('http')) {
      return cleaned;
    }
    return LegadoRuleAnalyzer.resolveUrl(base, cleaned);
  }

  static double? _asDouble(Object? v) {
    if (v is num) {
      return v.toDouble();
    }
    if (v is String) {
      return double.tryParse(v.trim());
    }
    return null;
  }

  static List<String> _asStringList(Object? v) {
    if (v is List) {
      return v.where((e) => e != null).map((e) => e.toString()).toList();
    }
    return const <String>[];
  }

  static List<ExploreKind> parseExploreKinds(dynamic raw) {
    final decoded = _decodeMaybeJson(raw);
    if (decoded is! List) {
      return const <ExploreKind>[];
    }
    final kinds = <ExploreKind>[];
    for (final entry in decoded) {
      if (entry is Map) {
        final title = _asStr(entry['title']).isNotEmpty
            ? _asStr(entry['title'])
            : (_asStr(entry['name']).isNotEmpty
                ? _asStr(entry['name'])
                : _asStr(entry['viewName']));
        if (title.isEmpty) {
          continue;
        }
        final url = _asStr(entry['url']);
        final js = _asStr(entry['js']);
        final action = _asStr(entry['action']);
        final rawType = entry['type'];
        final intType = _asInt(rawType);
        final strType = rawType is String &&
                rawType.trim().isNotEmpty &&
                int.tryParse(rawType.trim()) == null
            ? rawType.trim().toLowerCase()
            : 'url';
        final style = entry['style'] is Map ? entry['style'] as Map : null;
        final defRaw = entry['default'];
        final defStr = defRaw == null ? '' : defRaw.toString().trim();
        final viewName = _asStr(entry['viewName']);
        kinds.add(
          ExploreKind(
            title: title,
            url: url.isEmpty ? null : url,
            js: js.isEmpty ? null : js,
            type: intType,
            width: _asInt(entry['width']),
            kindType: strType,
            action: action.isEmpty ? null : action,
            chars: _asStringList(entry['chars']),
            defaultValue: defStr.isEmpty ? null : defStr,
            viewName: viewName.isEmpty ? null : viewName,
            flexBasisPercent: _asDouble(style?['layout_flexBasisPercent']),
            flexGrow: _asDouble(style?['layout_flexGrow']),
          ),
        );
      }
    }
    return kinds;
  }

  static List<SearchResultItem> parseBookList(dynamic raw, BookSource source) {
    final decoded = _decodeMaybeJson(raw);
    if (decoded is! List) {
      return const <SearchResultItem>[];
    }
    final results = <SearchResultItem>[];
    final baseOrigin = QysgBridgeHelpers.normalizeQysgUrl(source.url);
    for (final entry in decoded) {
      if (entry is! Map) {
        continue;
      }
      final name = _asStr(entry['name']).isNotEmpty
          ? _asStr(entry['name'])
          : _asStr(entry['title']);
      final rawUrl = _asStr(entry['bookUrl']).isNotEmpty
          ? _asStr(entry['bookUrl'])
          : _asStr(entry['url']);
      if (name.isEmpty || rawUrl.isEmpty) {
        continue;
      }
      final resolvedUrl = rawUrl;
      final rawCover = _asStr(entry['coverUrl']);
      final resolvedCover =
          rawCover.isEmpty ? null : _resolveUrlIfPath(baseOrigin, rawCover);
      final author = _asStr(entry['author']);
      final intro = QysgBridgeHelpers.normalizeIntro(_asStr(entry['intro']));
      final latestChapter = _asStr(entry['latestChapterTitle']).isNotEmpty
          ? _asStr(entry['latestChapterTitle'])
          : _asStr(entry['lastChapter']);
      results.add(
        SearchResultItem(
          title: name,
          author: author.isEmpty ? '未知作者' : author,
          bookUrl: resolvedUrl,
          sourceUrl: source.url,
          coverUrl: resolvedCover,
          latestChapter: latestChapter,
          intro: intro,
          kind: _asStr(entry['kind']),
          wordCount: _asStr(entry['wordCount']),
        ),
      );
    }
    return results;
  }

  static Book parseBookInfo(
    dynamic raw,
    BookSource source,
    String fallbackBookUrl,
  ) {
    final decoded = _decodeMaybeJson(raw);
    final map = decoded is Map ? decoded : const <Object?, Object?>{};
    final baseOrigin = QysgBridgeHelpers.normalizeQysgUrl(source.url);
    final rawBookUrl = _asStr(map['bookUrl']).isNotEmpty
        ? _asStr(map['bookUrl'])
        : _asStr(map['url']);
    final bookUrl = rawBookUrl.isNotEmpty ? rawBookUrl : fallbackBookUrl;
    final rawTocUrl = _asStr(map['tocUrl']);
    final tocBase = _looksLikeUrlOrPath(bookUrl) ? bookUrl : baseOrigin;
    final tocUrl = rawTocUrl.isNotEmpty ? rawTocUrl : bookUrl;

    final rawCover = _asStr(map['coverUrl']);
    final coverUrl = rawCover.isEmpty
        ? null
        : _resolveUrlIfPath(tocBase, rawCover);

    final intro = QysgBridgeHelpers.normalizeIntro(_asStr(map['intro']));

    final title = _asStr(map['name']).isNotEmpty
        ? _asStr(map['name'])
        : _asStr(map['title']);
    final author = _asStr(map['author']);
    final mediaType = _mediaTypeFromCode(map['type'], source);
    final latestChapter = _asStr(map['latestChapterTitle']).isNotEmpty
        ? _asStr(map['latestChapterTitle'])
        : _asStr(map['lastChapter']);

    return Book(
      id: _stableOnlineBookId(source.url, bookUrl),
      title: title.isEmpty ? '未命名书籍' : title,
      author: author.isEmpty ? '未知作者' : author,
      mediaType: mediaType,
      coverUrl: coverUrl,
      originUrl: tocUrl,
      originName: source.name,
      latestChapterTitle: latestChapter,
      lastReadAtEpochMs: DateTime.now().millisecondsSinceEpoch,
      isLocal: false,
      intro: intro,
      kind: _asStr(map['kind']),
      bookUrl: bookUrl,
      sourceUrl: source.url,
      tocUrl: tocUrl,
    );
  }

  static List<BookChapter> parseChapters(
    dynamic raw,
    String bookId, {
    String baseUrl = '',
  }) {
    final decoded = _decodeMaybeJson(raw);
    if (decoded is! List) {
      return const <BookChapter>[];
    }
    final chapters = <BookChapter>[];
    for (final entry in decoded) {
      if (entry is! Map) {
        continue;
      }
      final name = _asStr(entry['name']).isNotEmpty
          ? _asStr(entry['name'])
          : _asStr(entry['title']);
      if (name.isEmpty) {
        continue;
      }
      final rawUrl = _asStr(entry['chapterId']).isNotEmpty
          ? _asStr(entry['chapterId'])
          : _asStr(entry['url']);
      final resolvedUrl = rawUrl;

      final index = chapters.length;
      chapters.add(
        BookChapter(
          id: '$bookId:$index',
          bookId: bookId,
          index: index,
          title: name,
          url: resolvedUrl,
          isVolume: _asBool(entry['isVolume']),
        ),
      );
    }
    return chapters;
  }

  static String parseContent(
    dynamic raw,
    BookSource source, {
    String baseUrl = '',
  }) {
    if (raw == null) {
      return '';
    }
    final rawText = raw is String ? raw : jsonEncode(raw);
    if (rawText.trim().isEmpty) {
      return '';
    }

    final resolveBase = baseUrl.isNotEmpty
        ? baseUrl
        : QysgBridgeHelpers.normalizeQysgUrl(source.url);

    if (source.type == BookSourceType.audio ||
        source.type == BookSourceType.video) {
      final mediaTag = RegExp(
        r'''<(?:video|audio|source|iframe)\b[^>]*src\s*=\s*(?:"([^"]*)"|'([^']*)')''',
        caseSensitive: false,
      ).firstMatch(rawText);
      if (mediaTag != null) {
        final rawSrc = (mediaTag.group(1) ?? mediaTag.group(2) ?? '').trim();
        if (rawSrc.isNotEmpty) {
          final target = MediaStreamTarget.parse(rawSrc);
          final resolved = target.url.startsWith('data:')
              ? target.url
              : LegadoRuleAnalyzer.resolveUrl(resolveBase, target.url);
          final commaIdx = rawSrc.indexOf(',{');
          return commaIdx > 0 ? '$resolved${rawSrc.substring(commaIdx)}' : resolved;
        }
      }
      final directHttp = RegExp(
        r'https?://[^\s"\x27<>]+(?:,\s*\{[^\r\n<>]*\})?',
      ).firstMatch(rawText);
      if (directHttp != null) {
        return directHttp.group(0)!.trim();
      }
    }

    // Replace <img> elements via the shared brace-aware scanner so nested
    // unescaped JSON attributes (`src="dp:99+,{"js":"showCmt(...)"}"/>`) cannot
    // break tag matching or swallow chapter body text.
    final replacedImgs = ParagraphCommentMarker.replaceImgTagsBraceAware(
      rawText,
      (rawSrc) {
        final trimmedSrc = rawSrc.trim();
        if (trimmedSrc.isEmpty) {
          return '';
        }
        final dp = ParagraphCommentMarker.tryParseDpSrc(trimmedSrc) ??
            ParagraphCommentMarker.tryParseSvgCommentSrc(trimmedSrc) ??
            ParagraphCommentMarker.tryParseChapterReviewSrc(trimmedSrc);
        if (dp != null) {
          return dp.encode();
        }
        if (trimmedSrc.toLowerCase().startsWith('dp:') ||
            ParagraphCommentMarker.isChapterReviewSrc(trimmedSrc) ||
            (trimmedSrc.contains('showCmt(') &&
                DataImageUri.isSvgDataImage(trimmedSrc))) {
          return '';
        }
        final target = MediaStreamTarget.parse(trimmedSrc);
        if (target.url.isEmpty) {
          return '';
        }
        final resolved = target.url.startsWith('data:')
            ? target.url
            : LegadoRuleAnalyzer.resolveUrl(resolveBase, target.url);
        final commaIdx = trimmedSrc.indexOf(',{');
        final preserved =
            source.type == BookSourceType.manga && commaIdx > 0
                ? '$resolved${trimmedSrc.substring(commaIdx)}'
                : resolved;
        if (source.type != BookSourceType.manga &&
            DataImageUri.isSvgDataImage(resolved)) {
          final svgText = DataImageUri.extractSvgText(resolved);
          if (svgText != null && svgText.trim().isNotEmpty) {
            return '\n$svgText\n';
          }
        }
        return '\n[IMG:$preserved]\n';
      },
    );

    if (source.type == BookSourceType.manga) {
      final urls = <String>[];
      for (final match in RegExp(r'\[IMG:([^\]]+)\]').allMatches(replacedImgs)) {
        final url = (match.group(1) ?? '').trim();
        if (url.isNotEmpty) {
          urls.add(url);
        }
      }
      if (urls.isNotEmpty) {
        return urls.join('\n');
      }
    }

    final normalizedDataImages = replacedImgs
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
        .replaceAll(
          RegExp(r'</?(?:p|div)\b[^>]*>', caseSensitive: false),
          '\n',
        )
        .replaceAll(RegExp(r'<[^>]+>'), '')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>');

    // Convert any bare `data:image/...` strings (e.g. QYSG SVG text payloads)
    // into readable text or [IMG:...] tags instead of raw base64 blobs.
    final resolvedBare = normalizedDataImages
        .split('\n')
        .map((line) {
          final t = line.trim();
          if (t.startsWith('[IMG:') && t.endsWith(']')) {
            return line;
          }
          return DataImageUri.normalizeBareDataImages(line);
        })
        .join('\n');

    return resolvedBare
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();
  }
}
