import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:core_domain/core_domain.dart';

/// Builds a standards-compliant EPUB archive containing metadata, NCX & nav TOC,
/// and properly XML-escaped XHTML chapters.
class EpubExporter {
  const EpubExporter();

  Uint8List export({
    required Book book,
    required List<({String title, String content})> chapters,
    Uint8List? coverBytes,
    String coverMediaType = 'image/jpeg',
  }) {
    final archive = Archive();

    // 1. mimetype MUST be the first entry and stored uncompressed (level 0).
    final mimetypeBytes = ascii.encode('application/epub+zip');
    archive.addFile(
      ArchiveFile.noCompress('mimetype', mimetypeBytes.length, mimetypeBytes),
    );

    // 2. META-INF/container.xml
    final containerXml = utf8.encode('''<?xml version="1.0" encoding="UTF-8"?>
<container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
  <rootfiles>
    <rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/>
  </rootfiles>
</container>
''');
    archive.addFile(
      ArchiveFile('META-INF/container.xml', containerXml.length, containerXml),
    );

    final hasCover = coverBytes != null && coverBytes.isNotEmpty;
    final coverExt = _coverExtension(coverMediaType);
    if (hasCover) {
      archive.addFile(
        ArchiveFile('OEBPS/cover.$coverExt', coverBytes.length, coverBytes),
      );
    }

    final bookTitle = _escapeXml(book.title.trim().isEmpty ? '未命名书籍' : book.title.trim());
    final author = _escapeXml(book.author.trim().isEmpty ? '未知作者' : book.author.trim());
    final identifier = _escapeXml(
      book.id.trim().isEmpty
          ? 'urn:uuid:reading-re-${DateTime.now().millisecondsSinceEpoch}'
          : 'reading-re:${book.id.trim()}',
    );
    final intro = _escapeXml(book.intro.trim());

    final manifestBuffer = StringBuffer()
      ..writeln(
        '    <item id="ncx" href="toc.ncx" media-type="application/x-dtbncx+xml"/>',
      )
      ..writeln(
        '    <item id="nav" href="nav.xhtml" media-type="application/xhtml+xml" properties="nav"/>',
      )
      ..writeln(
        '    <item id="style" href="style.css" media-type="text/css"/>',
      );
    if (hasCover) {
      manifestBuffer.writeln(
        '    <item id="cover-image" href="cover.$coverExt" media-type="${_escapeXml(coverMediaType)}" properties="cover-image"/>',
      );
    }

    final spineBuffer = StringBuffer();
    final navListBuffer = StringBuffer();
    final ncxNavBuffer = StringBuffer();

    final cssBytes = utf8.encode('''
body { font-family: serif; line-height: 1.75; margin: 1.2em; }
h1 { font-size: 1.4em; margin: 0.8em 0 1em; }
p { text-indent: 2em; margin: 0.45em 0; }
''');
    archive.addFile(ArchiveFile('OEBPS/style.css', cssBytes.length, cssBytes));

    for (var i = 0; i < chapters.length; i++) {
      final ch = chapters[i];
      final fileName = 'chapter_${(i + 1).toString().padLeft(4, '0')}.xhtml';
      final itemId = 'chap_${i + 1}';
      final safeTitle = _escapeXml(ch.title.trim().isEmpty ? '第 ${i + 1} 章' : ch.title.trim());

      manifestBuffer.writeln(
        '    <item id="$itemId" href="$fileName" media-type="application/xhtml+xml"/>',
      );
      spineBuffer.writeln('    <itemref idref="$itemId"/>');
      navListBuffer.writeln(
        '      <li><a href="$fileName">$safeTitle</a></li>',
      );
      ncxNavBuffer.writeln('''    <navPoint id="navPoint-${i + 1}" playOrder="${i + 1}">
      <navLabel><text>$safeTitle</text></navLabel>
      <content src="$fileName"/>
    </navPoint>''');

      final bodyBuffer = StringBuffer();
      for (final rawLine in ch.content.split(RegExp(r'\r?\n'))) {
        final line = rawLine.trim();
        if (line.isEmpty) continue;
        bodyBuffer.writeln('  <p>${_escapeXml(line)}</p>');
      }
      final xhtmlBytes = utf8.encode('''<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE html>
<html xmlns="http://www.w3.org/1999/xhtml" xml:lang="zh-CN" lang="zh-CN">
<head>
  <meta charset="UTF-8"/>
  <title>$safeTitle</title>
  <link rel="stylesheet" type="text/css" href="style.css"/>
</head>
<body>
  <h1>$safeTitle</h1>
${bodyBuffer.toString()}</body>
</html>
''');
      archive.addFile(
        ArchiveFile('OEBPS/$fileName', xhtmlBytes.length, xhtmlBytes),
      );
    }

    final navBytes = utf8.encode('''<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE html>
<html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops" xml:lang="zh-CN" lang="zh-CN">
<head>
  <meta charset="UTF-8"/>
  <title>目录</title>
</head>
<body>
  <nav epub:type="toc" id="toc">
    <h1>目录</h1>
    <ol>
${navListBuffer.toString()}    </ol>
  </nav>
</body>
</html>
''');
    archive.addFile(ArchiveFile('OEBPS/nav.xhtml', navBytes.length, navBytes));

    final ncxBytes = utf8.encode('''<?xml version="1.0" encoding="UTF-8"?>
<ncx xmlns="http://www.daisy.org/z3986/2005/ncx/" version="2005-1">
  <head>
    <meta name="dtb:uid" content="$identifier"/>
    <meta name="dtb:depth" content="1"/>
    <meta name="dtb:totalPageCount" content="0"/>
    <meta name="dtb:maxPageNumber" content="0"/>
  </head>
  <docTitle><text>$bookTitle</text></docTitle>
  <docAuthor><text>$author</text></docAuthor>
  <navMap>
${ncxNavBuffer.toString()}  </navMap>
</ncx>
''');
    archive.addFile(ArchiveFile('OEBPS/toc.ncx', ncxBytes.length, ncxBytes));

    final descriptionTag = intro.isEmpty ? '' : '\n    <dc:description>$intro</dc:description>';
    final coverMeta = hasCover ? '\n    <meta name="cover" content="cover-image"/>' : '';
    final modified = DateTime.now().toUtc().toIso8601String().replaceFirst(
      RegExp(r'\.\d+Z$'),
      'Z',
    );
    final opfBytes = utf8.encode('''<?xml version="1.0" encoding="UTF-8"?>
<package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="BookId" xml:lang="zh-CN">
  <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
    <dc:identifier id="BookId">$identifier</dc:identifier>
    <dc:title>$bookTitle</dc:title>
    <dc:creator>$author</dc:creator>
    <dc:language>zh-CN</dc:language>$descriptionTag
    <meta property="dcterms:modified">$modified</meta>$coverMeta
  </metadata>
  <manifest>
${manifestBuffer.toString()}  </manifest>
  <spine toc="ncx">
${spineBuffer.toString()}  </spine>
</package>
''');
    archive.addFile(ArchiveFile('OEBPS/content.opf', opfBytes.length, opfBytes));

    final encoded = ZipEncoder().encode(archive);
    return Uint8List.fromList(encoded);
  }

  static String _coverExtension(String mediaType) {
    final lower = mediaType.toLowerCase();
    if (lower.contains('png')) return 'png';
    if (lower.contains('webp')) return 'webp';
    if (lower.contains('gif')) return 'gif';
    return 'jpg';
  }

  static String _escapeXml(String raw) {
    return raw
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&apos;');
  }
}
