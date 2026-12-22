import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:book_parser/book_parser.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

final Uint8List _validPng = Uint8List.fromList(
  base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
  ),
);

void main() {
  test('EpubBookParser extracts EPUB 3 cover-image into imageOutputDir', () async {
    final tempDir = await Directory.systemTemp.createTemp('epub_cover_test_');
    addTearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    final archive = Archive()
      ..addFile(
        ArchiveFile.string(
          'META-INF/container.xml',
          '<?xml version="1.0"?><container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container"><rootfiles><rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/></rootfiles></container>',
        ),
      )
      ..addFile(
        ArchiveFile.string(
          'OEBPS/content.opf',
          '<?xml version="1.0"?><package xmlns="http://www.idpf.org/2007/opf" version="3.0"><metadata xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:title>测试电子书</dc:title><dc:creator>作者</dc:creator></metadata><manifest><item id="c1" href="ch1.xhtml" media-type="application/xhtml+xml"/><item id="cov" href="images/cover.png" media-type="image/png" properties="cover-image"/></manifest><spine><itemref idref="c1"/></spine></package>',
        ),
      )
      ..addFile(
        ArchiveFile.string(
          'OEBPS/ch1.xhtml',
          '<html><body><h1>第一章</h1><p>正文内容</p></body></html>',
        ),
      )
      ..addFile(
        ArchiveFile('OEBPS/images/cover.png', _validPng.length, _validPng),
      );

    final epubBytes = Uint8List.fromList(ZipEncoder().encode(archive));
    final outDir = p.join(tempDir.path, 'extracted');
    final parsed = await const EpubBookParser().parseBytes(
      epubBytes,
      fileName: 'test.epub',
      imageOutputDir: outDir,
    );

    expect(parsed.book.coverUrl, isNotNull);
    expect(await File(parsed.book.coverUrl!).exists(), isTrue);
    expect(await File(parsed.book.coverUrl!).readAsBytes(), _validPng);
  });

  test('EpubBookParser extracts EPUB 2 meta cover into imageOutputDir', () async {
    final tempDir = await Directory.systemTemp.createTemp('epub2_cover_test_');
    addTearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    final archive = Archive()
      ..addFile(
        ArchiveFile.string(
          'META-INF/container.xml',
          '<?xml version="1.0"?><container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container"><rootfiles><rootfile full-path="content.opf" media-type="application/oebps-package+xml"/></rootfiles></container>',
        ),
      )
      ..addFile(
        ArchiveFile.string(
          'content.opf',
          '<?xml version="1.0"?><package xmlns="http://www.idpf.org/2007/opf" version="2.0"><metadata xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:title>旧版电子书</dc:title><dc:creator>作者</dc:creator><meta name="cover" content="cover-id"/></metadata><manifest><item id="c1" href="ch1.xhtml" media-type="application/xhtml+xml"/><item id="cover-id" href="cover.png" media-type="image/png"/></manifest><spine><itemref idref="c1"/></spine></package>',
        ),
      )
      ..addFile(
        ArchiveFile.string(
          'ch1.xhtml',
          '<html><body><h1>第一章</h1><p>正文内容</p></body></html>',
        ),
      )
      ..addFile(ArchiveFile('cover.png', _validPng.length, _validPng));

    final epubBytes = Uint8List.fromList(ZipEncoder().encode(archive));
    final outDir = p.join(tempDir.path, 'extracted');
    final parsed = await const EpubBookParser().parseBytes(
      epubBytes,
      fileName: 'legacy.epub',
      imageOutputDir: outDir,
    );

    expect(parsed.book.coverUrl, isNotNull);
    expect(await File(parsed.book.coverUrl!).exists(), isTrue);
    expect(await File(parsed.book.coverUrl!).readAsBytes(), _validPng);
  });
}
