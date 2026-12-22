import 'dart:convert';
import 'dart:typed_data';

/// Utilities for decoding inline `data:image/...` URIs returned by book sources
/// without pulling in heavy SVG rendering dependencies.
abstract final class DataImageUri {
  static final RegExp _dataImagePattern = RegExp(
    r'data:image/[a-zA-Z0-9+.-]+(?:;[a-zA-Z0-9=._-]+)*,[^\s<>"\x27\]]+',
    caseSensitive: false,
  );

  static final RegExp _svgTextNodePattern = RegExp(
    r'<text\b([^>]*)>([\s\S]*?)</text>',
    caseSensitive: false,
  );

  static final RegExp _yAttrPattern = RegExp(
    r'''\by\s*=\s*["\x27](-?\d+(?:\.\d+)?)''',
    caseSensitive: false,
  );

  static final RegExp _xmlTagPattern = RegExp(r'<[^>]+>');

  static bool isDataImage(String value) =>
      value.trimLeft().toLowerCase().startsWith('data:image/');

  static bool isSvgDataImage(String value) =>
      value.trimLeft().toLowerCase().startsWith('data:image/svg+xml');

  static bool containsDataImage(String value) =>
      _dataImagePattern.hasMatch(value);

  /// Decodes a `data:image/...;base64,...` URI into raw bytes.
  /// Returns `null` for non-base64, malformed, or excessively large (>6MB) URIs.
  static Uint8List? decodeBase64Bytes(String uri) {
    final trimmed = uri.trim();
    if (!isDataImage(trimmed)) return null;
    final commaIdx = trimmed.indexOf(',');
    if (commaIdx <= 0) return null;
    final header = trimmed.substring(0, commaIdx).toLowerCase();
    if (!header.contains(';base64')) return null;
    final payload = trimmed
        .substring(commaIdx + 1)
        .replaceAll(RegExp(r'\s+'), '');
    if (payload.isEmpty || payload.length > 8 * 1024 * 1024) return null;
    try {
      return base64Decode(base64.normalize(payload));
    } catch (_) {
      return null;
    }
  }

  /// Decodes an SVG `data:image/svg+xml` URI to its raw XML string.
  static String? decodeSvgXml(String uri) {
    final trimmed = uri.trim();
    if (!isSvgDataImage(trimmed)) return null;
    final commaIdx = trimmed.indexOf(',');
    if (commaIdx <= 0) return null;
    final header = trimmed.substring(0, commaIdx).toLowerCase();
    final payload = trimmed.substring(commaIdx + 1);
    if (payload.isEmpty) return null;
    try {
      if (header.contains(';base64')) {
        final cleaned = payload.replaceAll(RegExp(r'\s+'), '');
        return utf8.decode(
          base64Decode(base64.normalize(cleaned)),
          allowMalformed: true,
        );
      }
      return Uri.decodeComponent(payload);
    } catch (_) {
      return null;
    }
  }

  /// Extracts readable text lines from `<text>` / `<tspan>` elements inside an
  /// SVG XML payload. Returns `null` if the SVG has no readable text nodes
  /// (for example pure vector `<path>` outlines).
  static String? extractSvgText(String svgUriOrXml) {
    final xml = isSvgDataImage(svgUriOrXml)
        ? decodeSvgXml(svgUriOrXml)
        : svgUriOrXml;
    if (xml == null || xml.isEmpty) return null;

    final matches = _svgTextNodePattern.allMatches(xml).toList();
    if (matches.isEmpty) return null;

    final lines = <String>[];
    final currentLine = StringBuffer();
    double? lastY;

    void flushLine() {
      final text = currentLine.toString().trim();
      if (text.isNotEmpty) {
        lines.add(text);
      }
      currentLine.clear();
    }

    for (final match in matches) {
      final attrs = match.group(1) ?? '';
      final inner = match.group(2) ?? '';
      final decoded = _decodeXmlEntities(
        inner.replaceAll(_xmlTagPattern, ''),
      );
      if (decoded.trim().isEmpty) continue;

      final yMatch = _yAttrPattern.firstMatch(attrs);
      final y = yMatch == null ? null : double.tryParse(yMatch.group(1)!);

      if (y != null && lastY != null) {
        if ((y - lastY).abs() > 4.0) {
          flushLine();
        }
      } else if (currentLine.isNotEmpty) {
        flushLine();
      }
      currentLine.write(decoded);
      lastY = y;
    }
    flushLine();

    return lines.isEmpty ? null : lines.join('\n');
  }

  /// Replaces bare `data:image/...` strings inside [rawText] with either
  /// extracted SVG text (when readable `<text>` nodes exist) or `[IMG:...]`
  /// tags so raw base64 payloads never pollute the reading canvas.
  static String normalizeBareDataImages(String rawText) {
    if (!rawText.contains('data:image/')) return rawText;
    return rawText.replaceAllMapped(_dataImagePattern, (match) {
      final uri = match.group(0)!;
      if (isSvgDataImage(uri)) {
        final extracted = extractSvgText(uri);
        if (extracted != null && extracted.trim().isNotEmpty) {
          return '\n$extracted\n';
        }
      }
      return '\n[IMG:$uri]\n';
    });
  }

  static String _decodeXmlEntities(String input) => input
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&quot;', '"')
      .replaceAll('&apos;', "'")
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAllMapped(RegExp(r'&#x([0-9a-fA-F]+);'), (m) {
        final code = int.tryParse(m.group(1)!, radix: 16);
        return code == null ? m.group(0)! : String.fromCharCode(code);
      })
      .replaceAllMapped(RegExp(r'&#(\d+);'), (m) {
        final code = int.tryParse(m.group(1)!);
        return code == null ? m.group(0)! : String.fromCharCode(code);
      })
      .replaceAll('&amp;', '&');
}
