import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:book_parser/book_parser.dart';
import 'package:charset/charset.dart';
import 'package:core_domain/core_domain.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

Uint8List _buildSampleEpubBytes() {
  final archive = Archive();

  void addString(String path, String content) {
    final data = utf8.encode(content);
    archive.addFile(ArchiveFile(path, data.length, data));
  }

  addString('mimetype', 'application/epub+zip');
  addString('META-INF/container.xml', '''<?xml version="1.0" encoding="UTF-8"?>
<container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
  <rootfiles>
    <rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/>
  </rootfiles>
</container>''');
  addString('OEBPS/content.opf', '''<?xml version="1.0" encoding="UTF-8"?>
<package xmlns="http://www.idpf.org/2007/opf" version="2.0">
  <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
    <dc:title>极简阅读架构</dc:title>
    <dc:creator>测试作者</dc:creator>
  </metadata>
  <manifest>
    <item id="ncx" href="toc.ncx" media-type="application/x-dtbncx+xml"/>
    <item id="c1" href="Text/ch1.xhtml" media-type="application/xhtml+xml"/>
    <item id="c2" href="Text/ch2.xhtml" media-type="application/xhtml+xml"/>
    <item id="img1" href="Images/cover.png" media-type="image/png"/>
  </manifest>
  <spine toc="ncx">
    <itemref idref="c1"/>
    <itemref idref="c2"/>
  </spine>
</package>''');
  addString('OEBPS/toc.ncx', '''<?xml version="1.0" encoding="UTF-8"?>
<ncx xmlns="http://www.daisy.org/z3986/2005/ncx/" version="2005-1">
  <navMap>
    <navPoint id="p1" playOrder="1">
      <navLabel><text>第一章 云端起步</text></navLabel>
      <content src="Text/ch1.xhtml"/>
    </navPoint>
    <navPoint id="p2" playOrder="2">
      <navLabel><text>第二章 线条秩序</text></navLabel>
      <content src="Text/ch2.xhtml"/>
    </navPoint>
  </navMap>
</ncx>''');
  addString(
    'OEBPS/Text/ch1.xhtml',
    '''<html xmlns="http://www.w3.org/1999/xhtml">
<head><title>Ch1</title><style>body { color: #000; }</style></head>
<body>
  <p>第一段内容 &amp; 实体解析。</p>
  <img src="../Images/cover.png" alt="插图"/>
  <p>第二段内容 &ldquo;引号&rdquo; 测试。</p>
</body>
</html>''',
  );
  archive.addFile(
    ArchiveFile('OEBPS/Images/cover.png', 4, const <int>[137, 80, 78, 71]),
  );
  addString(
    'OEBPS/Text/ch2.xhtml',
    '''<html xmlns="http://www.w3.org/1999/xhtml">
<head><title>Ch2</title></head>
<body>
  <h2>忽略前导样式</h2>
  <p>这里是第二章的真实正文。</p>
</body>
</html>''',
  );

  final encoded = ZipEncoder().encode(archive);
  return Uint8List.fromList(encoded);
}

void main() {
  const facade = LocalBookParserFacade();

  group('TxtBookParser', () {
    test(
      'includes the original 26 defaults and preserves preference state',
      () {
        final defaults = TxtTocRule.defaults;
        expect(defaults, hasLength(26));
        expect(defaults.map((r) => r.id).toSet(), hasLength(26));
        expect(defaults.last.isFallback, isTrue);
        final settings = AppSettings(
          txtTocRules: [defaults.first.copyWith(enabled: false, name: '自定义标题')],
        );
        expect(AppSettings.fromJson(settings.toJson()), settings);
        expect(
          AppSettings.fromJson(
            const AppSettings(txtTocRules: []).toJson(),
          ).effectiveTxtTocRules,
          isEmpty,
        );
      },
    );

    test(
      'enabled imports affect actual TXT splitting and keep chapter bodies',
      () async {
        final rule = TxtTocRule.decode(
          jsonEncode({
            'id': 12,
            'name': '手记',
            'rule': r'(?im)^Journal [0-9]+.*$',
            'enable': true,
          }),
        ).single;
        final bytes = Uint8List.fromList(
          utf8.encode('JOURNAL 1 起点\n保留第一段正文\nJournal 2 终点\n保留第二段正文'),
        );
        final enabled = await TxtBookParser(
          rules: [rule],
        ).parseBytes(bytes, fileName: 'sample.txt');
        expect(enabled.chapters.map((c) => c.title), [
          'JOURNAL 1 起点',
          'Journal 2 终点',
        ]);
        expect(enabled.chapters.last.content, '保留第二段正文');
        final disabled = await TxtBookParser(
          rules: [rule.copyWith(enabled: false)],
        ).parseBytes(bytes, fileName: 'sample.txt');
        expect(disabled.chapters.single.title, '第 1 节');
        expect(disabled.chapters.single.content, contains('保留第二段正文'));
      },
    );

    test(
      'rejects invalid patterns and script replacements as import errors',
      () {
        for (final row in [
          {'name': 'invalid', 'rule': '('},
          {'name': 'script', 'rule': r'^Chapter.*$', 'replacement': 'result'},
        ]) {
          expect(
            () => TxtTocRule.decode(jsonEncode(row)),
            throwsFormatException,
          );
        }
      },
    );
    test('splits UTF-8 TXT chapters and preserves preamble', () async {
      const sample = '''
这是一段简短的前言内容。

第一章 初遇微光
微光穿过百叶窗，在桌面落下一道线。

第二章 悬浮卡片
所有内容都以轻盈卡片承载，呼吸感十足。
''';
      final bytes = Uint8List.fromList(utf8.encode(sample));
      final parsed = await facade.parseBytes(bytes, fileName: '极简之书.txt');

      expect(parsed.book.title, '极简之书');
      expect(parsed.book.mediaType, BookMediaType.text);
      expect(parsed.charset, 'utf-8');
      expect(parsed.chapters, hasLength(3));
      expect(parsed.chapters[0].title, '前言');
      expect(parsed.chapters[1].title, '第一章 初遇微光');
      expect(parsed.chapters[1].content, contains('微光穿过百叶窗'));
      expect(parsed.chapters[2].title, '第二章 悬浮卡片');
    });

    test('auto-detects GBK TXT encoding and extracts chapters', () async {
      const sample = '''
第1章 清晨出发
山间雾气未散，石阶还带着露水。

第2章 驿站小憩
掌柜端上一壶热茶。
''';
      final gbkBytes = Uint8List.fromList(gbk.encode(sample));
      final parsed = await facade.parseBytes(gbkBytes, fileName: '旧版编码.txt');

      expect(parsed.charset, 'gbk');
      expect(parsed.chapters, hasLength(2));
      expect(parsed.chapters[0].title, '第1章 清晨出发');
      expect(parsed.chapters[0].content, contains('山间雾气未散'));
      expect(parsed.chapters[1].title, '第2章 驿站小憩');
    });

    test('chunks unstructured long TXT without losing content', () async {
      const line = '这是一段没有任何章节标题的纯正文字文本。\n';
      final longText = List<String>.filled(900, line).join();
      final bytes = Uint8List.fromList(utf8.encode(longText));

      final parsed = await facade.parseBytes(bytes, fileName: '无目录长文.txt');

      expect(parsed.chapters.length, greaterThanOrEqualTo(2));
      expect(parsed.chapters.first.title, '第 1 节');
      final totalLen = parsed.chapters
          .map((c) => c.content.replaceAll(RegExp(r'\s+'), '').length)
          .reduce((a, b) => a + b);
      expect(totalLen, longText.replaceAll(RegExp(r'\s+'), '').length);
    });
  });

  group('EpubBookParser', () {
    test('parses OPF metadata, NCX TOC, and XHTML body cleanly', () async {
      final epubBytes = _buildSampleEpubBytes();
      final parsed = await facade.parseBytes(
        epubBytes,
        fileName: 'sample.epub',
      );

      expect(parsed.book.title, '极简阅读架构');
      expect(parsed.book.author, '测试作者');
      expect(parsed.book.mediaType, BookMediaType.epub);
      expect(parsed.chapters, hasLength(2));
      expect(parsed.chapters[0].title, '第一章 云端起步');
      expect(parsed.chapters[0].content, contains('第一段内容 & 实体解析。'));
      expect(
        parsed.chapters[0].content,
        contains('[IMG:epub://OEBPS/Images/cover.png]'),
      );
      expect(parsed.chapters[0].content, contains('“引号” 测试。'));
      expect(parsed.chapters[0].content, isNot(contains('color: #000')));
      expect(parsed.chapters[1].title, '第二章 线条秩序');
      expect(parsed.chapters[1].content, contains('这里是第二章的真实正文。'));
    });

    test('extracts EPUB images to imageOutputDir when provided', () async {
      final epubBytes = _buildSampleEpubBytes();
      final tempDir = await Directory.systemTemp.createTemp('epub_img_test_');
      try {
        final parsed = await facade.parseBytes(
          epubBytes,
          fileName: 'sample.epub',
          imageOutputDir: tempDir.path,
        );
        final expectedPath = p.join(
          tempDir.path,
          'OEBPS',
          'Images',
          'cover.png',
        );
        expect(parsed.chapters[0].content, contains('[IMG:$expectedPath]'));
        final imgFile = File(expectedPath);
        expect(imgFile.existsSync(), isTrue);
        expect(imgFile.readAsBytesSync(), const <int>[137, 80, 78, 71]);
      } finally {
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      }
    });

    test('EpubExporter produces valid EPUB readable by EpubBookParser', () async {
      const book = Book(
        id: 'export-1',
        title: '导出测试《书名》',
        author: '作者 A & B',
        mediaType: BookMediaType.epub,
        originUrl: 'local://export-1',
        intro: '简介 <测试>',
      );
      final bytes = const EpubExporter().export(
        book: book,
        chapters: const [
          (title: '第一章 启程', content: '第一段正文。\n第二段 & 特殊字符 <ok>。'),
          (title: '第二章 归途', content: '尾声内容。'),
        ],
      );
      final parsed = await const EpubBookParser().parseBytes(
        bytes,
        fileName: 'export.epub',
      );
      expect(parsed.book.title, '导出测试《书名》');
      expect(parsed.book.author, '作者 A & B');
      expect(parsed.chapters, hasLength(2));
      expect(parsed.chapters[0].title, '第一章 启程');
      expect(parsed.chapters[0].content, contains('第一段正文。'));
      expect(parsed.chapters[0].content, contains('<ok>'));
      expect(parsed.chapters[1].title, '第二章 归途');
    });
  });
}
