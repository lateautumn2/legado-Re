import 'dart:convert';

import 'package:charset/charset.dart';
import 'package:core_domain/core_domain.dart';
import 'package:html/parser.dart' as html_parser;
import 'package:rule_engine/src/rule_analyzer.dart';
import 'package:rule_engine/src/source_executor.dart';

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

  static String htmlToText(String html) {
    final trimmed = html.trim();
    if (trimmed.isEmpty) {
      return '';
    }
    final withLineBreaks = trimmed
        .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
        .replaceAll(
          RegExp(r'</?(?:p|div|li|h[1-6]|tr)\b[^>]*>', caseSensitive: false),
          '\n',
        );
    final doc = html_parser.parseFragment(withLineBreaks);
    final rawText = doc.text ?? '';
    return rawText
        .replaceAll('\u00A0', ' ')
        .replaceAll(RegExp(r'\r\n?'), '\n')
        .replaceAll(RegExp(r'[ \t]+\n'), '\n')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();
  }

  static bool isAntiBotChallenge({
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
      return true;
    }
    final server = lowerHeaders['server'] ?? '';
    final lower = body.toLowerCase();
    if ((statusCode == 403 || statusCode == 503 || statusCode == 429) &&
        server.contains('cloudflare') &&
        (lower.contains('just a moment') ||
            lower.contains('challenge') ||
            lower.contains('cf-ray') ||
            lower.contains('turnstile') ||
            lower.contains('enable javascript'))) {
      return true;
    }
    return lower.contains('just a moment...') ||
        lower.contains('<title>just a moment') ||
        lower.contains('cf-browser-verification') ||
        lower.contains('attention required! | cloudflare') ||
        lower.contains('challenge-platform') ||
        lower.contains('challenges.cloudflare.com') ||
        lower.contains('<title>verify yourself</title>') ||
        lower.contains('checking your browser before accessing') ||
        lower.contains('enable javascript and cookies to continue') ||
        (lower.contains('cloudflare') && lower.contains('ray id')) ||
        lower.contains('hcaptcha') ||
        lower.contains('g-recaptcha');
  }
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

  static List<ExploreKind> parseExploreKinds(dynamic raw) {
    final decoded = _decodeMaybeJson(raw);
    if (decoded is! List) {
      return const <ExploreKind>[];
    }
    final kinds = <ExploreKind>[];
    for (final entry in decoded) {
      if (entry is Map) {
        final title = _asStr(entry['title']);
        if (title.isEmpty) {
          continue;
        }
        final url = _asStr(entry['url']);
        final js = _asStr(entry['js']);
        kinds.add(
          ExploreKind(
            title: title,
            url: url.isEmpty ? null : url,
            js: js.isEmpty ? null : js,
            type: _asInt(entry['type']),
            width: _asInt(entry['width']),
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
      final resolvedUrl = LegadoRuleAnalyzer.resolveUrl(
        baseOrigin,
        QysgBridgeHelpers.stripQysgUrlOptions(rawUrl),
      );
      final rawCover = QysgBridgeHelpers.stripQysgUrlOptions(
        _asStr(entry['coverUrl']),
      );
      final resolvedCover = rawCover.isEmpty
          ? null
          : LegadoRuleAnalyzer.resolveUrl(baseOrigin, rawCover);
      final author = _asStr(entry['author']);
      var intro = _asStr(entry['intro']);
      if (intro.startsWith('@html:')) {
        intro = QysgBridgeHelpers.htmlToText(intro.substring(6));
      }
      results.add(
        SearchResultItem(
          title: name,
          author: author.isEmpty ? '未知作者' : author,
          bookUrl: resolvedUrl,
          sourceUrl: source.url,
          coverUrl: resolvedCover,
          latestChapter: _asStr(entry['latestChapterTitle']),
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
    final rawBookUrl = _asStr(map['bookUrl']);
    final bookUrl = rawBookUrl.isNotEmpty
        ? LegadoRuleAnalyzer.resolveUrl(
            baseOrigin,
            QysgBridgeHelpers.stripQysgUrlOptions(rawBookUrl),
          )
        : fallbackBookUrl;
    final rawTocUrl = _asStr(map['tocUrl']);
    final tocUrl = rawTocUrl.isNotEmpty
        ? LegadoRuleAnalyzer.resolveUrl(
            bookUrl,
            QysgBridgeHelpers.stripQysgUrlOptions(rawTocUrl),
          )
        : bookUrl;

    final rawCover = QysgBridgeHelpers.stripQysgUrlOptions(
      _asStr(map['coverUrl']),
    );
    final coverUrl = rawCover.isEmpty
        ? null
        : LegadoRuleAnalyzer.resolveUrl(bookUrl, rawCover);

    var intro = _asStr(map['intro']);
    if (intro.startsWith('@html:')) {
      intro = QysgBridgeHelpers.htmlToText(intro.substring(6));
    }

    final title = _asStr(map['name']).isNotEmpty
        ? _asStr(map['name'])
        : _asStr(map['title']);
    final author = _asStr(map['author']);
    final mediaType = _mediaTypeFromCode(map['type'], source);

    return Book(
      id: _stableOnlineBookId(source.url, bookUrl),
      title: title.isEmpty ? '未命名书籍' : title,
      author: author.isEmpty ? '未知作者' : author,
      mediaType: mediaType,
      coverUrl: coverUrl,
      originUrl: tocUrl,
      originName: source.name,
      latestChapterTitle: _asStr(map['latestChapterTitle']),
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
      final cleanedUrl = QysgBridgeHelpers.stripQysgUrlOptions(rawUrl);
      final resolvedUrl = baseUrl.isNotEmpty && cleanedUrl.isNotEmpty
          ? LegadoRuleAnalyzer.resolveUrl(baseUrl, cleanedUrl)
          : cleanedUrl;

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

    // Preserve real <img> elements as [IMG:url] while stripping QYSG inline comment badges (dp:N).
    final replacedImgs = rawText.replaceAllMapped(
      RegExp(
        r'''<img\b[^>]*src\s*=\s*(?:"([^"]*)"|'([^']*)')[^>]*/?>''',
        caseSensitive: false,
      ),
      (match) {
        final rawSrc = (match.group(1) ?? match.group(2) ?? '').trim();
        if (rawSrc.isEmpty || rawSrc.startsWith('dp:')) {
          return '';
        }
        final cleanSrc = QysgBridgeHelpers.stripQysgUrlOptions(rawSrc);
        if (cleanSrc.isEmpty) {
          return '';
        }
        final resolved = cleanSrc.startsWith('data:')
            ? cleanSrc
            : LegadoRuleAnalyzer.resolveUrl(resolveBase, cleanSrc);
        return '\n[IMG:$resolved]\n';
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

    return replacedImgs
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
        .replaceAll('&gt;', '>')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();
  }
}
