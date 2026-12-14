import 'dart:convert';

class MediaStreamTarget {
  const MediaStreamTarget({
    required this.url,
    this.headers = const <String, String>{},
  });

  final String url;
  final Map<String, String> headers;

  bool get isHls {
    final clean = url.toLowerCase().split('#').first.split('?').first;
    return clean.endsWith('.m3u8') || url.toLowerCase().contains('.m3u8');
  }

  /// Parses a Legado/QYSG media URL that may carry trailing `,{"headers":{...}}`
  /// options or HTML-escaped `&amp;` entities.
  static MediaStreamTarget parse(
    String raw, {
    Map<String, String> baseHeaders = const <String, String>{},
    bool stripFragment = false,
  }) {
    var working = raw.trim();
    if (working.startsWith('[IMG:') && working.endsWith(']')) {
      working = working.substring(5, working.length - 1).trim();
    }

    final parsedHeaders = <String, String>{};
    final optionIdx = _findOptionJsonStart(working);
    if (optionIdx > 0) {
      final optionStr = working.substring(optionIdx + 1).trim();
      working = working.substring(0, optionIdx).trim();
      parsedHeaders.addAll(_extractHeadersFromOptionJson(optionStr));
    }

    if (working.startsWith('http2://')) {
      working = 'https://${working.substring(8)}';
    } else if (working.startsWith('https2://')) {
      working = 'https://${working.substring(9)}';
    }
    if (working.contains('&amp;')) {
      working = working.replaceAll('&amp;', '&');
    }
    if (stripFragment) {
      final hashIdx = working.indexOf('#');
      if (hashIdx > 0) {
        working = working.substring(0, hashIdx).trim();
      }
    }

    final merged = mergeHeaders(baseHeaders, parsedHeaders);
    return MediaStreamTarget(url: working, headers: merged);
  }

  static Map<String, String> mergeHeaders(
    Map<String, String> base,
    Map<String, String> override,
  ) {
    if (base.isEmpty && override.isEmpty) {
      return const <String, String>{};
    }
    final out = <String, String>{};
    void putAll(Map<String, String> source) {
      for (final entry in source.entries) {
        final key = entry.key.trim();
        if (key.isEmpty) continue;
        final lower = key.toLowerCase();
        out.removeWhere((k, _) => k.toLowerCase() == lower);
        out[key] = entry.value;
      }
    }

    putAll(base);
    putAll(override);
    return Map<String, String>.unmodifiable(out);
  }

  static int _findOptionJsonStart(String input) {
    var searchFrom = 0;
    while (searchFrom < input.length) {
      final commaIdx = input.indexOf(',', searchFrom);
      if (commaIdx <= 0) {
        return -1;
      }
      var next = commaIdx + 1;
      while (next < input.length &&
          (input[next] == ' ' ||
              input[next] == '\t' ||
              input[next] == '\r' ||
              input[next] == '\n')) {
        next++;
      }
      if (next < input.length && input[next] == '{') {
        final candidate = input.substring(next).trim();
        if (_looksLikeOptionJson(candidate)) {
          return commaIdx;
        }
      }
      searchFrom = commaIdx + 1;
    }
    return -1;
  }

  static bool _looksLikeOptionJson(String candidate) {
    if (!candidate.startsWith('{') || !candidate.endsWith('}')) {
      return false;
    }
    try {
      return jsonDecode(candidate) is Map;
    } catch (_) {
      return candidate.contains('"headers"') || candidate.contains("'headers'");
    }
  }

  static Map<String, String> _extractHeadersFromOptionJson(String optionJson) {
    try {
      final decoded = jsonDecode(optionJson);
      if (decoded is Map) {
        final rawHeaders = decoded['headers'];
        if (rawHeaders is Map) {
          return <String, String>{
            for (final entry in rawHeaders.entries)
              if (entry.key != null && entry.value != null)
                entry.key.toString(): entry.value.toString(),
          };
        }
        if (rawHeaders is String && rawHeaders.trim().startsWith('{')) {
          final inner = jsonDecode(rawHeaders);
          if (inner is Map) {
            return <String, String>{
              for (final entry in inner.entries)
                if (entry.key != null && entry.value != null)
                  entry.key.toString(): entry.value.toString(),
            };
          }
        }
      }
    } catch (_) {
      // Ignore malformed trailing options.
    }
    return const <String, String>{};
  }
}
