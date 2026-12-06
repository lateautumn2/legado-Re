import 'dart:io';
import 'dart:typed_data';

import 'package:book_parser/src/book_parser.dart';
import 'package:book_parser/src/text_decoder.dart';
import 'package:core_domain/core_domain.dart';
import 'package:path/path.dart' as p;

class TxtBookParser implements BookParser {
  const TxtBookParser();

  static const int _fallbackChunkChars = 8000;

  static final List<RegExp> _tocRules = <RegExp>[
    // Standard Chinese novel chapters, prologues, volumes, and epilogues.
    RegExp(
      r'^[ \t\u3000]{0,4}(?:序章|楔子|前言|正文(?!完|结)|终章|后记|尾声|番外|第\s{0,4}[\d〇零一二两三四五六七八九十百千万壹贰叁肆伍陆柒捌玖拾佰仟]+?\s{0,4}(?:章|节(?!课)|卷|集(?![合和])|部(?![分赛游])|回(?![合来事去])|话|篇(?!张))).{0,35}$',
      multiLine: true,
    ),
    // Numeric prefix with separator (e.g. "1、开始", "12. 相遇").
    RegExp(
      r'^[ \t\u3000]{0,4}\d{1,5}[:：,.， 、_\-].{1,30}$',
      multiLine: true,
    ),
    // English Chapter/Section/Part/Episode headings.
    RegExp(
      r'^[ \t\u3000]{0,4}(?:[Cc]hapter|[Ss]ection|[Pp]art|[Ee]pisode)\s{0,4}\d{1,4}.{0,35}$',
      multiLine: true,
    ),
    // Bracketed Chinese/English chapter headings.
    RegExp(
      r'^[ \t\u3000]{0,4}[【〔〖「『〈［\[](?:第|[Cc]hapter)[\d零一二两三四五六七八九十百千万壹贰叁肆伍陆柒捌玖拾佰仟]+?[章节话回].{0,25}$',
      multiLine: true,
    ),
  ];

  @override
  bool canParse(String filePath) =>
      filePath.toLowerCase().endsWith('.txt');

  @override
  Future<ParsedBook> parse(String filePath) async {
    final file = File(filePath);
    final bytes = await file.readAsBytes();
    return parseBytes(
      bytes,
      fileName: p.basename(filePath),
      filePath: filePath,
    );
  }

  @override
  Future<ParsedBook> parseBytes(
    Uint8List bytes, {
    required String fileName,
    String? filePath,
  }) async {
    final decoded = TextDecoder.decode(bytes);
    final normalized = decoded.text
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n');

    final bookTitle = _deriveBookTitle(fileName);
    final bookId = _stableId('$bookTitle-${bytes.length}');
    final chapters = _splitChapters(normalized);
    final totalWords = _countNonWhitespaceChars(normalized);
    final firstTitle = chapters.isNotEmpty ? chapters.first.title : '正文';
    final latestTitle = chapters.isNotEmpty ? chapters.last.title : '正文';

    final book = Book(
      id: bookId,
      title: bookTitle,
      author: '本地 TXT',
      mediaType: BookMediaType.text,
      originUrl: filePath ?? 'local://$bookId',
      originName: '本地 TXT',
      filePath: filePath,
      charset: decoded.charsetName,
      latestChapterTitle: latestTitle,
      currentChapterIndex: 0,
      currentChapterTitle: firstTitle,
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
      charset: decoded.charsetName,
    );
  }

  List<ParsedChapter> _splitChapters(String text) {
    final trimmedAll = text.trim();
    if (trimmedAll.isEmpty) {
      return const <ParsedChapter>[
        ParsedChapter(index: 0, title: '正文', content: ''),
      ];
    }

    List<RegExpMatch>? bestMatches;
    for (final rule in _tocRules) {
      final matches = rule.allMatches(text).toList(growable: false);
      if (matches.length >= 2) {
        if (bestMatches == null || matches.length > bestMatches.length) {
          bestMatches = matches;
        }
      }
    }

    if (bestMatches == null) {
      return _splitByChunk(text);
    }

    final chapters = <ParsedChapter>[];
    final firstStart = bestMatches.first.start;
    if (firstStart > 0) {
      final preamble = text.substring(0, firstStart).trim();
      if (preamble.isNotEmpty) {
        chapters.add(
          ParsedChapter(
            index: chapters.length,
            title: '前言',
            content: preamble,
            startOffset: 0,
            endOffset: firstStart,
          ),
        );
      }
    }

    for (var i = 0; i < bestMatches.length; i++) {
      final match = bestMatches[i];
      final title = (match.group(0) ?? '').trim();
      final bodyStart = match.end;
      final bodyEnd =
          i + 1 < bestMatches.length ? bestMatches[i + 1].start : text.length;
      final rawBody = text.substring(bodyStart, bodyEnd).trim();
      final content = rawBody.isEmpty ? title : rawBody;

      chapters.add(
        ParsedChapter(
          index: chapters.length,
          title: title.isEmpty ? '第 ${chapters.length + 1} 章' : title,
          content: content,
          startOffset: match.start,
          endOffset: bodyEnd,
        ),
      );
    }

    return chapters;
  }

  List<ParsedChapter> _splitByChunk(String text) {
    final chapters = <ParsedChapter>[];
    var offset = 0;
    while (offset < text.length) {
      var end = offset + _fallbackChunkChars;
      if (end >= text.length) {
        end = text.length;
      } else {
        final nextNewline = text.indexOf('\n', end);
        if (nextNewline != -1 && nextNewline - end < 600) {
          end = nextNewline + 1;
        } else {
          final prevNewline = text.lastIndexOf('\n', end);
          if (prevNewline > offset + (_fallbackChunkChars ~/ 2)) {
            end = prevNewline + 1;
          }
        }
      }

      final slice = text.substring(offset, end).trim();
      if (slice.isNotEmpty) {
        final sectionNumber = chapters.length + 1;
        chapters.add(
          ParsedChapter(
            index: chapters.length,
            title: '第 $sectionNumber 节',
            content: slice,
            startOffset: offset,
            endOffset: end,
          ),
        );
      }
      offset = end;
    }

    if (chapters.isEmpty) {
      return <ParsedChapter>[
        ParsedChapter(index: 0, title: '正文', content: text.trim()),
      ];
    }
    return chapters;
  }

  String _deriveBookTitle(String fileName) {
    final withoutExt = p.basenameWithoutExtension(fileName).trim();
    return withoutExt.isEmpty ? '未命名文本' : withoutExt;
  }

  int _countNonWhitespaceChars(String text) {
    return text.replaceAll(RegExp(r'\s+'), '').length;
  }

  String _stableId(String input) {
    var hash = 0x811C9DC5;
    for (final unit in input.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0x7FFFFFFF;
    }
    return 'txt-${hash.toRadixString(16)}';
  }
}
