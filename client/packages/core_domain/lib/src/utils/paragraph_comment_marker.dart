import 'dart:convert';

import 'package:core_domain/src/utils/data_image_uri.dart';

/// Lossless inline marker representing a paragraph comment ("段评") bubble
/// extracted from book source HTML (e.g. `<img src="dp:99+,{\"js\":\"showCmt(...)\"}"/>`).
///
/// Encoded as `[DP:<label>|<base64url(action)>]` so it survives HTML cleanup,
/// SQLite caching, pagination, and Traditional/Simplified conversion untouched.
class ParagraphCommentMarker {
  const ParagraphCommentMarker({
    required this.label,
    required this.action,
  });

  final String label;
  final String action;

  static final RegExp markerPattern = RegExp(
    r'\[DP:([^|\]]*)\|([A-Za-z0-9\-_=]*)\]',
  );

  static final RegExp _imgOpenPattern = RegExp(r'<img\b', caseSensitive: false);
  static final RegExp _srcAttrPattern = RegExp(
    r'''\b(?:data-original|data-src|src)\s*=\s*''',
    caseSensitive: false,
  );
  static final RegExp _dpJsonSeparator = RegExp(r',\s*\{');
  static final RegExp _showCmtPattern = RegExp(
    r'''showCmt\s*\(\s*(['"])(.*?)\1(?:\s*,\s*(['"])(.*?)\3)?(?:\s*,\s*(['"])(.*?)\5)?''',
    caseSensitive: false,
  );
  static final RegExp _showParaChapterPattern = RegExp(
    r'''(showPara|showChapter)\s*\(\s*(['"])(.*?)\2''',
    caseSensitive: false,
  );
  static final RegExp _browserCallPattern = RegExp(
    r'''(?:java\s*\.\s*)?(?:startBrowserDp|startBrowser|startUrl|openUrl)\s*\(\s*(['"])(.*?)\1(?:\s*,\s*(['"])(.*?)\3)?''',
    caseSensitive: false,
  );

  static String _unescapeHtmlEntities(String input) {
    if (!input.contains('&')) return input;
    return input
        .replaceAll('&quot;', '"')
        .replaceAll('&#34;', '"')
        .replaceAll('&apos;', "'")
        .replaceAll('&#39;', "'")
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&amp;', '&');
  }

  String encode() {
    final safeLabel = label
        .replaceAll('|', '')
        .replaceAll('[', '')
        .replaceAll(']', '')
        .trim();
    final encodedAction = base64Url.encode(utf8.encode(action));
    return '[DP:$safeLabel|$encodedAction]';
  }

  static ParagraphCommentMarker? tryParseDpSrc(String rawSrc) {
    final trimmed = _unescapeHtmlEntities(rawSrc.trim());
    if (!trimmed.toLowerCase().startsWith('dp:')) return null;
    final body = trimmed.substring(3).trim();
    if (body.isEmpty) return null;

    final jsonMatch = _dpJsonSeparator.firstMatch(body);
    final jsonIdx = jsonMatch?.start ?? -1;
    final rawLabel = (jsonIdx >= 0 ? body.substring(0, jsonIdx) : body).trim();
    final rawAction = jsonIdx >= 0 ? body.substring(jsonMatch!.end - 1).trim() : '';

    if (rawLabel.isEmpty || rawLabel == '0') return null;
    return ParagraphCommentMarker(
      label: rawLabel,
      action: rawAction,
    );
  }

  /// Parses Legado reading-source SVG paragraph-comment bubbles such as:
  /// `data:image/svg+xml;base64,...,{"click":"showCmt('https://.../get_para_review?...','番茄','段评')"}`.
  ///
  /// Distinguishes paragraph comments from chapter-end review ("本章说") buttons
  /// so callers can keep the former and strip the latter.
  static bool isChapterReviewSrc(String rawSrc) {
    final lower = _unescapeHtmlEntities(rawSrc).toLowerCase();
    if (lower.contains('showchapter(')) {
      return true;
    }
    if (!lower.contains('showcmt(') && !lower.contains('get_review')) {
      return false;
    }
    if (lower.contains('get_para_review') || lower.contains('para=')) {
      return false;
    }
    return rawSrc.contains('本章说') || lower.contains('/get_review');
  }

  static ParagraphCommentMarker? tryParseSvgCommentSrc(String rawSrc) {
    final trimmed = _unescapeHtmlEntities(rawSrc.trim());
    if (!DataImageUri.isSvgDataImage(trimmed)) return null;
    final jsonMatch = _dpJsonSeparator.firstMatch(trimmed);
    if (jsonMatch == null) return null;

    final rawAction = trimmed.substring(jsonMatch.end - 1).trim();
    final parsed = parseShowCmt(rawAction);
    if (parsed == null) return null;

    final isChapterReview = isChapterReviewSrc(trimmed);
    final svgUri = trimmed.substring(0, jsonMatch.start).trim();
    final rawText = (DataImageUri.extractSvgText(svgUri) ?? '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    String label;
    if (isChapterReview) {
      label = '本章说';
    } else if (rawText.startsWith('神评论')) {
      label = '神评论';
    } else {
      label = (rawText.isEmpty || rawText == '0')
          ? ''
          : (rawText.length <= 12 ? rawText : '段评');
    }
    if (label.isEmpty) return null;

    return ParagraphCommentMarker(
      label: label,
      action: rawAction,
    );
  }

  /// Parses HTTP-hosted chapter-review ("本章说") image action tags such as:
  /// `https://v1.example.com/chapter_review_svg?...,{'type':'qtbzs',"click":"showCmt('https://...','番茄','本章说')",'style':'FULL'}`.
  static ParagraphCommentMarker? tryParseChapterReviewSrc(String rawSrc) {
    final trimmed = _unescapeHtmlEntities(rawSrc.trim());
    if (!isChapterReviewSrc(trimmed)) return null;
    final jsonMatch = _dpJsonSeparator.firstMatch(trimmed);
    if (jsonMatch == null) return null;

    final rawAction = trimmed.substring(jsonMatch.end - 1).trim();
    final parsed = parseShowCmt(rawAction);
    if (parsed == null) return null;

    return ParagraphCommentMarker(
      label: '本章说',
      action: rawAction,
    );
  }

  /// Extracts `(url, source, title)` from common QYSG and Legado ("阅读")
  /// paragraph-comment payloads:
  /// - `{"js":"showCmt('url','source','title')"}` or raw `showCmt(...)`
  /// - `{"js":"java.startBrowserDp('url','title')"}` / `startBrowser` / `startUrl`
  /// - `{"url":"...","title":"..."}` / `dpUrl` / `href`
  /// - Direct `http(s)://...` or `/get_para_review...` URL string.
  static ({String url, String source, String title})? parseShowCmt(
    String rawAction,
  ) {
    final unescaped = _unescapeHtmlEntities(rawAction.trim());
    if (unescaped.isEmpty) return null;

    var js = unescaped;
    var jsonTitle = '';
    var jsonSource = '';
    if (unescaped.startsWith('{')) {
      try {
        final decoded = jsonDecode(unescaped);
        if (decoded is Map) {
          jsonTitle = (decoded['title'] ?? decoded['name'] ?? '').toString().trim();
          jsonSource = (decoded['source'] ?? '').toString().trim();
          final directUrl = (decoded['url'] ??
                  decoded['dpUrl'] ??
                  decoded['href'] ??
                  '')
              .toString()
              .trim();
          if (directUrl.isNotEmpty) {
            return (
              url: directUrl,
              source: jsonSource,
              title: jsonTitle.isEmpty ? '段评' : jsonTitle,
            );
          }
          final scriptVal = decoded['js'] ?? decoded['click'];
          if (scriptVal != null) {
            js = scriptVal.toString().trim();
          }
        }
      } catch (_) {
        // Fallback to regex matching directly on raw text.
      }
    }

    final showCmtMatch = _showCmtPattern.firstMatch(js);
    if (showCmtMatch != null) {
      final url = (showCmtMatch.group(2) ?? '').trim();
      if (url.isNotEmpty) {
        final source = (showCmtMatch.group(4) ?? jsonSource).trim();
        final title = (showCmtMatch.group(6) ?? jsonTitle).trim();
        return (url: url, source: source, title: title.isEmpty ? '段评' : title);
      }
    }

    final paraChapterMatch = _showParaChapterPattern.firstMatch(js);
    if (paraChapterMatch != null) {
      final fn = (paraChapterMatch.group(1) ?? '').toLowerCase();
      final url = (paraChapterMatch.group(3) ?? '').trim();
      if (url.isNotEmpty) {
        final defaultTitle = fn == 'showchapter' ? '本章说' : '段评';
        return (
          url: url,
          source: jsonSource,
          title: jsonTitle.isEmpty ? defaultTitle : jsonTitle,
        );
      }
    }

    final browserMatch = _browserCallPattern.firstMatch(js);
    if (browserMatch != null) {
      final url = (browserMatch.group(2) ?? '').trim();
      if (url.isNotEmpty) {
        final title = (browserMatch.group(4) ?? jsonTitle).trim();
        return (
          url: url,
          source: jsonSource,
          title: title.isEmpty ? '段评' : title,
        );
      }
    }

    if (js.startsWith('http://') ||
        js.startsWith('https://') ||
        js.startsWith('/')) {
      return (
        url: js,
        source: jsonSource,
        title: jsonTitle.isEmpty ? '段评' : jsonTitle,
      );
    }

    return null;
  }

  static String stripMarkers(String input) {
    if (!input.contains('[DP:')) return input;
    return input.replaceAll(markerPattern, '');
  }

  static ({String text, List<ParagraphCommentMarker> markers}) extractMarkers(
    String input,
  ) {
    if (!input.contains('[DP:')) {
      return (text: input, markers: const <ParagraphCommentMarker>[]);
    }
    final markers = <ParagraphCommentMarker>[];
    final cleaned = input.replaceAllMapped(markerPattern, (match) {
      final label = (match.group(1) ?? '').trim();
      final b64 = match.group(2) ?? '';
      var action = '';
      if (b64.isNotEmpty) {
        try {
          action = utf8.decode(base64Url.decode(base64Url.normalize(b64)));
        } catch (_) {
          action = '';
        }
      }
      if (label.isNotEmpty) {
        markers.add(ParagraphCommentMarker(label: label, action: action));
      }
      return '';
    });
    return (text: cleaned, markers: markers);
  }

  /// Scans `<img ...>` tags while tracking JSON `{...}` brace depth and quoted
  /// strings so nested unescaped JSON attributes (`src="dp:99+,{"js":...}"`)
  /// cannot break tag parsing or swallow subsequent chapter body text.
  static String replaceImgTagsBraceAware(
    String input,
    String Function(String rawSrc) replacer,
  ) {
    if (!input.contains('<img') && !input.contains('<IMG')) {
      if (!input.toLowerCase().contains('<img')) return input;
    }

    final out = StringBuffer();
    var cursor = 0;

    while (cursor < input.length) {
      final match =
          _imgOpenPattern.matchAsPrefix(input, cursor) ??
          _imgOpenPattern.allMatches(input, cursor).firstOrNull;
      if (match == null) {
        out.write(input.substring(cursor));
        break;
      }

      out.write(input.substring(cursor, match.start));
      final tagStart = match.start;
      final tagEnd = _findImgTagEnd(input, match.end);
      if (tagEnd == -1) {
        // Malformed unclosed tag; emit literally to avoid swallowing text.
        out.write(input.substring(tagStart, match.end));
        cursor = match.end;
        continue;
      }

      final tagInner = input.substring(match.end, tagEnd);
      final src = _extractImgSrc(tagInner);
      out.write(replacer(src));
      cursor = tagEnd + 1;
    }
    return out.toString();
  }

  static int _findImgTagEnd(String input, int start) {
    var i = start;
    var braceDepth = 0;
    String? quote;
    while (i < input.length) {
      final ch = input[i];
      if (braceDepth > 0) {
        if (quote != null) {
          if (ch == r'\' && i + 1 < input.length) {
            i += 2;
            continue;
          }
          if (ch == quote) {
            quote = null;
          }
        } else if (ch == "'" || ch == '"') {
          quote = ch;
        } else if (ch == '{') {
          braceDepth++;
        } else if (ch == '}') {
          braceDepth--;
        }
        i++;
        continue;
      }

      if (ch == '{') {
        braceDepth++;
        i++;
        continue;
      }
      if (ch == '>') {
        return i;
      }
      i++;
    }
    return -1;
  }

  static String _extractImgSrc(String tagInner) {
    final cleaned = tagInner.trim().replaceFirst(RegExp(r'/\s*$'), '').trim();
    final match = _srcAttrPattern.firstMatch(cleaned);
    if (match == null) return '';
    final rest = cleaned.substring(match.end).trimLeft();
    if (rest.isEmpty) return '';

    final first = rest[0];
    if (first == '"' || first == "'") {
      // Handle nested JSON suffix: src="dp:99+,{"js":"..."}" without crossing
      // past a closing quote into another attribute.
      final jsonMatch = _dpJsonSeparator.firstMatch(rest);
      final endQuoteBeforeJson = rest.indexOf(first, 1);
      if (jsonMatch != null &&
          (endQuoteBeforeJson == -1 || jsonMatch.start < endQuoteBeforeJson)) {
        var braceDepth = 0;
        String? q;
        var j = jsonMatch.end - 1;
        while (j < rest.length) {
          final ch = rest[j];
          if (q != null) {
            if (ch == r'\' && j + 1 < rest.length) {
              j += 2;
              continue;
            }
            if (ch == q) q = null;
          } else if (ch == '"' || ch == "'") {
            q = ch;
          } else if (ch == '{') {
            braceDepth++;
          } else if (ch == '}') {
            braceDepth--;
            if (braceDepth == 0) {
              return rest.substring(1, j + 1).trim();
            }
          }
          j++;
        }
      }
      if (endQuoteBeforeJson > 0) {
        return rest.substring(1, endQuoteBeforeJson).trim();
      }
      return rest.substring(1).trim();
    }

    final ws = rest.indexOf(RegExp(r'\s'));
    return (ws == -1 ? rest : rest.substring(0, ws)).trim();
  }
}
