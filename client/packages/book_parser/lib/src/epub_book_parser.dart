import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:book_parser/src/book_parser.dart';
import 'package:book_parser/src/text_decoder.dart';
import 'package:core_domain/core_domain.dart';
import 'package:path/path.dart' as p;
import 'package:xml/xml.dart';

class _ManifestItem {
  const _ManifestItem({
    required this.id,
    required this.href,
    required this.mediaType,
    required this.properties,
  });

  final String id;
  final String href;
  final String mediaType;
  final String properties;
}

class _ArchiveIndex {
  const _ArchiveIndex({required this.exact, required this.lower});

  final Map<String, ArchiveFile> exact;
  final Map<String, ArchiveFile> lower;
}

class EpubBookParser implements BookParser {
  const EpubBookParser();

  static final RegExp _headTagRegex = RegExp(
    r'<head\b[^>]*>[\s\S]*?</head>',
    caseSensitive: false,
  );
  static final RegExp _scriptStyleRegex = RegExp(
    r'<(?:script|style)\b[^>]*>[\s\S]*?</(?:script|style)>',
    caseSensitive: false,
  );
  static final RegExp _titleTagRegex = RegExp(
    r'<title\b[^>]*>([\s\S]*?)</title>',
    caseSensitive: false,
  );
  static final RegExp _headingTagRegex = RegExp(
    r'<h[1-3]\b[^>]*>([\s\S]*?)</h[1-3]>',
    caseSensitive: false,
  );
  static final RegExp _brTagRegex = RegExp(
    r'<br\s*/?>',
    caseSensitive: false,
  );
  static final RegExp _blockCloseRegex = RegExp(
    r'</(?:p|div|h[1-6]|li|blockquote|section|article|tr)>',
    caseSensitive: false,
  );
  static final RegExp _imgTagRegex = RegExp(
    r'<(?:img|image)\b[^>]*(?:src|xlink:href|href)\s*=\s*["\x27]([^"\x27]+)["\x27][^>]*/?>',
    caseSensitive: false,
  );
  static final RegExp _anyTagRegex = RegExp(r'<[^>]+>');

  @override
  bool canParse(String filePath) =>
      filePath.toLowerCase().endsWith('.epub');

  @override
  Future<ParsedBook> parse(String filePath, {String? imageOutputDir}) async {
    final file = File(filePath);
    final bytes = await file.readAsBytes();
    return parseBytes(
      bytes,
      fileName: p.basename(filePath),
      filePath: filePath,
      imageOutputDir: imageOutputDir,
    );
  }

  @override
  Future<ParsedBook> parseBytes(
    Uint8List bytes, {
    required String fileName,
    String? filePath,
    String? imageOutputDir,
  }) async {
    final archive = ZipDecoder().decodeBytes(bytes);
    final entryMap = _indexArchive(archive);
    final opfPath = _findOpfPath(entryMap);
    if (opfPath == null) {
      throw const FormatException('Invalid EPUB: OPF package file not found');
    }

    final opfEntry = _lookupEntry(entryMap, opfPath);
    if (opfEntry == null) {
      throw FormatException('Invalid EPUB: missing $opfPath');
    }

    final opfXml = XmlDocument.parse(_decodeEntryText(opfEntry));
    final opfDir = p.posix.dirname(opfPath);

    final title = _extractMetadataValue(opfXml, 'title') ??
        p.basenameWithoutExtension(fileName);
    final author = _extractMetadataValue(opfXml, 'creator') ?? '未知作者';

    final manifest = _parseManifest(opfXml, opfDir);
    final spineInfo = _parseSpine(opfXml);
    final tocTitles = _parseTocTitles(
      entryMap: entryMap,
      manifest: manifest,
      tocId: spineInfo.tocId,
    );
    final coverPath = _extractCoverImage(
      opfXml: opfXml,
      entryMap: entryMap,
      manifest: manifest,
      imageOutputDir: imageOutputDir,
    );

    final chapters = <ParsedChapter>[];
    var totalWords = 0;

    for (final idRef in spineInfo.idRefs) {
      final item = manifest[idRef];
      if (item == null) {
        continue;
      }
      final entry = _lookupEntry(entryMap, item.href);
      if (entry == null) {
        continue;
      }

      final html = _decodeEntryText(entry);
      final extracted = _extractReadableParagraphs(
        html,
        chapterHref: item.href,
        entryMap: entryMap,
        imageOutputDir: imageOutputDir,
      );
      if (extracted.isEmpty) {
        continue;
      }

      final tocTitle = tocTitles[item.href];
      final fallbackTitle = _extractHtmlTitle(html);
      final chapterTitle = (tocTitle != null && tocTitle.isNotEmpty)
          ? tocTitle
          : (fallbackTitle != null && fallbackTitle.isNotEmpty)
              ? fallbackTitle
              : '第 ${chapters.length + 1} 章';

      totalWords += _countNonWhitespaceChars(extracted);
      chapters.add(
        ParsedChapter(
          index: chapters.length,
          title: chapterTitle,
          content: extracted,
        ),
      );
    }

    if (chapters.isEmpty) {
      chapters.add(
        const ParsedChapter(
          index: 0,
          title: '正文',
          content: '未能从当前 EPUB 中提取到可显示的文本内容。',
        ),
      );
    }

    final bookId = _stableId('$title-$author-${bytes.length}');
    final book = Book(
      id: bookId,
      title: title.isEmpty ? '未命名 EPUB' : title,
      author: author.isEmpty ? '未知作者' : author,
      mediaType: BookMediaType.epub,
      coverUrl: coverPath,
      originUrl: filePath ?? 'local://$bookId',
      originName: '本地 EPUB',
      filePath: filePath,
      charset: 'utf-8',
      latestChapterTitle: chapters.last.title,
      currentChapterIndex: 0,
      currentChapterTitle: chapters.first.title,
      currentPageIndex: 0,
      totalChapters: chapters.length,
      progress: 0.0,
      lastReadAtEpochMs: DateTime.now().millisecondsSinceEpoch,
      wordCount: totalWords,
      isLocal: true,
    );

    return ParsedBook(
      book: book,
      chapters: chapters,
      charset: 'utf-8',
    );
  }

  _ArchiveIndex _indexArchive(Archive archive) {
    final exact = <String, ArchiveFile>{};
    final lower = <String, ArchiveFile>{};
    for (final file in archive.files) {
      if (!file.isFile) {
        continue;
      }
      final normalized = _normalizeZipPath(file.name);
      if (normalized.isEmpty) {
        continue;
      }
      exact[normalized] = file;
      lower.putIfAbsent(normalized.toLowerCase(), () => file);
    }
    return _ArchiveIndex(exact: exact, lower: lower);
  }

  String _normalizeZipPath(String rawPath) {
    var clean = rawPath.replaceAll('\\', '/');
    try {
      clean = Uri.decodeFull(clean);
    } catch (_) {
      // Keep raw string if percent-encoding is malformed.
    }
    if (clean.contains('\u0000')) {
      return '';
    }
    clean = p.posix.normalize(clean);
    while (clean.startsWith('./') || clean.startsWith('/')) {
      if (clean.startsWith('./')) {
        clean = clean.substring(2);
      } else {
        clean = clean.substring(1);
      }
    }
    if (clean.isEmpty ||
        clean == '.' ||
        clean == '..' ||
        clean.startsWith('../') ||
        clean.contains('/../') ||
        p.posix.isAbsolute(clean) ||
        RegExp(r'^[A-Za-z]:').hasMatch(clean)) {
      return '';
    }
    return clean;
  }

  ArchiveFile? _lookupEntry(_ArchiveIndex map, String path) {
    final normalized = _normalizeZipPath(path);
    if (normalized.isEmpty) {
      return null;
    }
    return map.exact[normalized] ?? map.lower[normalized.toLowerCase()];
  }

  static int _countNonWhitespaceChars(String text) {
    var count = 0;
    for (var i = 0; i < text.length; i++) {
      final code = text.codeUnitAt(i);
      if (code != 0x20 &&
          code != 0x09 &&
          code != 0x0A &&
          code != 0x0D &&
          code != 0x0B &&
          code != 0x0C &&
          code != 0xA0 &&
          code != 0x3000) {
        count++;
      }
    }
    return count;
  }

  String? _findOpfPath(_ArchiveIndex map) {
    final container = _lookupEntry(map, 'META-INF/container.xml');
    if (container != null) {
      try {
        final doc = XmlDocument.parse(_decodeEntryText(container));
        for (final element in doc.descendants.whereType<XmlElement>()) {
          if (element.localName == 'rootfile') {
            final fullPath = element.getAttribute('full-path');
            if (fullPath != null && fullPath.trim().isNotEmpty) {
              return _normalizeZipPath(fullPath.trim());
            }
          }
        }
      } catch (_) {
        // Fallback to scanning .opf below.
      }
    }

    for (final key in map.exact.keys) {
      if (key.toLowerCase().endsWith('.opf')) {
        return key;
      }
    }
    return null;
  }

  String? _extractMetadataValue(XmlDocument opfXml, String localName) {
    for (final element in opfXml.descendants.whereType<XmlElement>()) {
      if (element.localName == localName) {
        final text = element.innerText.trim();
        if (text.isNotEmpty) {
          return text;
        }
      }
    }
    return null;
  }

  /// Extracts the EPUB cover image (EPUB 3 `cover-image` property, EPUB 2
  /// `<meta name="cover" content="id">`, or manifest id/href heuristic) into
  /// [imageOutputDir] and returns the saved file path if found.
  String? _extractCoverImage({
    required XmlDocument opfXml,
    required _ArchiveIndex entryMap,
    required Map<String, _ManifestItem> manifest,
    required String? imageOutputDir,
  }) {
    if (imageOutputDir == null || imageOutputDir.isEmpty) {
      return null;
    }

    _ManifestItem? coverItem;

    // 1. EPUB 3: properties="cover-image"
    for (final item in manifest.values) {
      final props = item.properties.split(RegExp(r'\s+'));
      if (props.contains('cover-image') && _isImageManifestItem(item)) {
        coverItem = item;
        break;
      }
    }

    // 2. EPUB 2: <meta name="cover" content="manifest-id" />
    if (coverItem == null) {
      for (final element in opfXml.descendants.whereType<XmlElement>()) {
        if (element.localName == 'meta' &&
            (element.getAttribute('name') ?? '').toLowerCase() == 'cover') {
          final coverId = (element.getAttribute('content') ?? '').trim();
          if (coverId.isEmpty) continue;
          final byId = manifest[coverId];
          if (byId != null && _isImageManifestItem(byId)) {
            coverItem = byId;
            break;
          }
          for (final item in manifest.values) {
            if (_isImageManifestItem(item) &&
                (item.href == coverId ||
                    p.posix.basename(item.href).toLowerCase() ==
                        coverId.toLowerCase())) {
              coverItem = item;
              break;
            }
          }
          if (coverItem != null) break;
        }
      }
    }

    // 3. Fallback heuristic: image item whose id or filename contains "cover".
    if (coverItem == null) {
      for (final item in manifest.values) {
        if (!_isImageManifestItem(item)) continue;
        final idLower = item.id.toLowerCase();
        final baseLower = p.posix.basename(item.href).toLowerCase();
        if (idLower.contains('cover') || baseLower.contains('cover')) {
          coverItem = item;
          break;
        }
      }
    }

    if (coverItem == null) return null;
    final entry = _lookupEntry(entryMap, coverItem.href);
    if (entry == null) return null;
    final rawBytes = entry.readBytes();
    if (rawBytes == null || rawBytes.isEmpty) return null;

    // Cap extracted EPUB cover size to 6 MB to match BookCoverCache limit.
    if (rawBytes.length > 6 * 1024 * 1024) return null;

    var ext = p.posix.extension(coverItem.href).toLowerCase();
    if (!const {'.jpg', '.jpeg', '.png', '.webp', '.gif', '.bmp'}.contains(ext)) {
      final media = coverItem.mediaType.toLowerCase();
      ext = media.contains('png')
          ? '.png'
          : media.contains('webp')
          ? '.webp'
          : media.contains('gif')
          ? '.gif'
          : '.jpg';
    }
    try {
      final dir = Directory(imageOutputDir);
      dir.createSync(recursive: true);
      final target = File(p.join(dir.path, 'cover$ext'));
      target.writeAsBytesSync(rawBytes, flush: true);
      return target.path;
    } catch (_) {
      return null;
    }
  }

  bool _isImageManifestItem(_ManifestItem item) {
    final media = item.mediaType.toLowerCase();
    if (media.startsWith('image/') && !media.contains('svg')) {
      return true;
    }
    final ext = p.posix.extension(item.href).toLowerCase();
    return const {'.jpg', '.jpeg', '.png', '.webp', '.gif', '.bmp'}.contains(ext);
  }

  Map<String, _ManifestItem> _parseManifest(
    XmlDocument opfXml,
    String opfDir,
  ) {
    final items = <String, _ManifestItem>{};
    for (final element in opfXml.descendants.whereType<XmlElement>()) {
      if (element.localName == 'item') {
        final id = element.getAttribute('id');
        final href = element.getAttribute('href');
        if (id == null || href == null) {
          continue;
        }
        final resolvedHref = _resolveRelativePath(opfDir, href);
        items[id] = _ManifestItem(
          id: id,
          href: resolvedHref,
          mediaType: element.getAttribute('media-type') ?? '',
          properties: element.getAttribute('properties') ?? '',
        );
      }
    }
    return items;
  }

  ({String? tocId, List<String> idRefs}) _parseSpine(XmlDocument opfXml) {
    String? tocId;
    final idRefs = <String>[];
    for (final element in opfXml.descendants.whereType<XmlElement>()) {
      if (element.localName == 'spine') {
        tocId = element.getAttribute('toc');
      } else if (element.localName == 'itemref') {
        final idRef = element.getAttribute('idref');
        final linear = element.getAttribute('linear');
        if (idRef != null && linear != 'no') {
          idRefs.add(idRef);
        }
      }
    }
    return (tocId: tocId, idRefs: idRefs);
  }

  Map<String, String> _parseTocTitles({
    required _ArchiveIndex entryMap,
    required Map<String, _ManifestItem> manifest,
    required String? tocId,
  }) {
    final titles = <String, String>{};

    // Prefer EPUB 3 nav document if present.
    _ManifestItem? navItem;
    for (final item in manifest.values) {
      final props = item.properties.split(RegExp(r'\s+'));
      if (props.contains('nav')) {
        navItem = item;
        break;
      }
    }
    if (navItem != null) {
      final navEntry = _lookupEntry(entryMap, navItem.href);
      if (navEntry != null) {
        _parseEpub3Nav(
          navXmlText: _decodeEntryText(navEntry),
          navDir: p.posix.dirname(navItem.href),
          outTitles: titles,
        );
      }
    }

    // Also inspect EPUB 2 NCX if available.
    _ManifestItem? ncxItem = tocId != null ? manifest[tocId] : null;
    if (ncxItem == null) {
      for (final item in manifest.values) {
        if (item.mediaType.contains('ncx') ||
            item.href.toLowerCase().endsWith('.ncx')) {
          ncxItem = item;
          break;
        }
      }
    }
    if (ncxItem != null) {
      final ncxEntry = _lookupEntry(entryMap, ncxItem.href);
      if (ncxEntry != null) {
        _parseNcx(
          ncxXmlText: _decodeEntryText(ncxEntry),
          ncxDir: p.posix.dirname(ncxItem.href),
          outTitles: titles,
        );
      }
    }

    return titles;
  }

  void _parseEpub3Nav({
    required String navXmlText,
    required String navDir,
    required Map<String, String> outTitles,
  }) {
    try {
      final doc = XmlDocument.parse(navXmlText);
      for (final anchor in doc.descendants.whereType<XmlElement>()) {
        if (anchor.localName != 'a') {
          continue;
        }
        final href = anchor.getAttribute('href');
        final label = anchor.innerText.trim();
        if (href == null || href.isEmpty || label.isEmpty) {
          continue;
        }
        final cleanHref = href.split('#').first;
        if (cleanHref.isEmpty) {
          continue;
        }
        final resolved = _resolveRelativePath(navDir, cleanHref);
        outTitles.putIfAbsent(resolved, () => label);
      }
    } catch (_) {
      // Non-XML HTML nav fallback ignored gracefully.
    }
  }

  void _parseNcx({
    required String ncxXmlText,
    required String ncxDir,
    required Map<String, String> outTitles,
  }) {
    try {
      final doc = XmlDocument.parse(ncxXmlText);
      for (final navPoint in doc.descendants.whereType<XmlElement>()) {
        if (navPoint.localName != 'navPoint') {
          continue;
        }
        String label = '';
        String src = '';
        for (final child in navPoint.children.whereType<XmlElement>()) {
          if (child.localName == 'navLabel') {
            label = child.innerText.trim();
          } else if (child.localName == 'content') {
            src = child.getAttribute('src') ?? '';
          }
        }
        if (label.isEmpty || src.isEmpty) {
          continue;
        }
        final cleanSrc = src.split('#').first;
        if (cleanSrc.isEmpty) {
          continue;
        }
        final resolved = _resolveRelativePath(ncxDir, cleanSrc);
        outTitles.putIfAbsent(resolved, () => label);
      }
    } catch (_) {
      // Ignore malformed NCX silently and fall back to HTML headings.
    }
  }

  String _resolveRelativePath(String baseDir, String relativeHref) {
    final cleanRel = relativeHref.split('#').first;
    final joined = (baseDir.isEmpty || baseDir == '.')
        ? cleanRel
        : p.posix.join(baseDir, cleanRel);
    return _normalizeZipPath(joined);
  }

  String _decodeEntryText(ArchiveFile entry) {
    final bytes = Uint8List.fromList(entry.readBytes() ?? const <int>[]);
    return TextDecoder.decode(bytes).text;
  }

  String? _extractHtmlTitle(String html) {
    final headingMatch = _headingTagRegex.firstMatch(html);
    if (headingMatch != null) {
      final raw = _decodeHtmlEntities(
        (headingMatch.group(1) ?? '').replaceAll(_anyTagRegex, ''),
      ).trim();
      if (raw.isNotEmpty) {
        return raw;
      }
    }
    final titleMatch = _titleTagRegex.firstMatch(html);
    if (titleMatch != null) {
      final raw = _decodeHtmlEntities(
        (titleMatch.group(1) ?? '').replaceAll(_anyTagRegex, ''),
      ).trim();
      if (raw.isNotEmpty) {
        return raw;
      }
    }
    return null;
  }

  String _extractReadableParagraphs(
    String html, {
    required String chapterHref,
    required _ArchiveIndex entryMap,
    String? imageOutputDir,
  }) {
    final chapterDir = p.posix.dirname(chapterHref);
    var cleaned = html
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .replaceAll(_headTagRegex, '\n')
        .replaceAll(_scriptStyleRegex, '\n')
        .replaceAllMapped(_imgTagRegex, (match) {
          final rawSrc = (match.group(1) ?? '').trim();
          if (rawSrc.isEmpty) {
            return '';
          }
          if (rawSrc.startsWith('http://') || rawSrc.startsWith('https://')) {
            return '\n\n[IMG:$rawSrc]\n\n';
          }
          final cleanSrc = rawSrc.split('#').first.split('?').first;
          final resolvedZipPath = chapterDir == '.' || chapterDir.isEmpty
              ? _normalizeZipPath(cleanSrc)
              : _normalizeZipPath(p.posix.join(chapterDir, cleanSrc));
          if (resolvedZipPath.isEmpty) {
            return '';
          }
          if (imageOutputDir != null && imageOutputDir.trim().isNotEmpty) {
            final imgEntry = _lookupEntry(entryMap, resolvedZipPath);
            if (imgEntry != null) {
              try {
                final canonicalRoot = p.canonicalize(imageOutputDir);
                final candidatePath = p.joinAll(<String>[
                  imageOutputDir,
                  ...resolvedZipPath.split('/').where((s) => s.isNotEmpty),
                ]);
                final canonicalOut = p.canonicalize(candidatePath);
                if (!p.isWithin(canonicalRoot, canonicalOut)) {
                  return '';
                }
                final outFile = File(candidatePath);
                outFile.parent.createSync(recursive: true);
                outFile.writeAsBytesSync(imgEntry.readBytes() ?? const <int>[]);
                return '\n\n[IMG:${outFile.path}]\n\n';
              } catch (_) {}
            }
          }
          return '\n\n[IMG:epub://$resolvedZipPath]\n\n';
        })
        .replaceAll(_brTagRegex, '\n')
        .replaceAll(_blockCloseRegex, '\n\n')
        .replaceAll(_anyTagRegex, '');

    cleaned = _decodeHtmlEntities(cleaned);

    final lines = cleaned.split('\n');
    final paragraphs = <String>[];
    final buffer = StringBuffer();

    for (final rawLine in lines) {
      final line = rawLine.replaceAll(RegExp(r'[ \t\u00A0]+'), ' ').trim();
      if (line.isEmpty) {
        if (buffer.isNotEmpty) {
          paragraphs.add(buffer.toString().trim());
          buffer.clear();
        }
      } else {
        if (buffer.isNotEmpty) {
          buffer.write(' ');
        }
        buffer.write(line);
      }
    }
    if (buffer.isNotEmpty) {
      paragraphs.add(buffer.toString().trim());
    }

    return paragraphs.join('\n\n');
  }

  String _decodeHtmlEntities(String input) {
    var result = input
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&apos;', "'")
        .replaceAll('&#39;', "'")
        .replaceAll('&ldquo;', '“')
        .replaceAll('&rdquo;', '”')
        .replaceAll('&lsquo;', '‘')
        .replaceAll('&rsquo;', '’')
        .replaceAll('&hellip;', '……')
        .replaceAll('&mdash;', '—');

    result = result.replaceAllMapped(RegExp(r'&#(\d+);'), (match) {
      final code = int.tryParse(match.group(1) ?? '');
      if (code == null || code <= 0 || code > 0x10FFFF) {
        return match.group(0)!;
      }
      return String.fromCharCode(code);
    });

    result = result.replaceAllMapped(RegExp(r'&#[xX]([0-9a-fA-F]+);'), (match) {
      final code = int.tryParse(match.group(1) ?? '', radix: 16);
      if (code == null || code <= 0 || code > 0x10FFFF) {
        return match.group(0)!;
      }
      return String.fromCharCode(code);
    });

    return result;
  }

  String _stableId(String input) {
    var hash = 0x811C9DC5;
    for (final unit in input.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0x7FFFFFFF;
    }
    return 'epub-${hash.toRadixString(16)}';
  }
}
