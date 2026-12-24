import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:book_parser/src/book_parser.dart';
import 'package:book_parser/src/text_decoder.dart';
import 'package:core_domain/core_domain.dart';
import 'package:path/path.dart' as p;

class TxtBookParser implements BookParser {
  const TxtBookParser({this.rules});

  final List<TxtTocRule>? rules;

  static const int _fallbackChunkChars = 8000;
  static const Duration _perRuleTimeout = Duration(seconds: 5);

  @override
  bool canParse(String filePath) => filePath.toLowerCase().endsWith('.txt');

  @override
  Future<ParsedBook> parse(String filePath, {bool runInline = false}) async {
    final file = File(filePath);
    final bytes = await file.readAsBytes();
    return parseBytes(
      bytes,
      fileName: p.basename(filePath),
      filePath: filePath,
      runInline: runInline,
    );
  }

  @override
  Future<ParsedBook> parseBytes(
    Uint8List bytes, {
    required String fileName,
    String? filePath,
    bool runInline = false,
  }) async {
    final decoded = TextDecoder.decode(bytes);
    final normalized = decoded.text
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n');

    final bookTitle = _deriveBookTitle(fileName);
    final bookId = _stableId('$bookTitle-${bytes.length}');
    final chapters = await _splitChaptersForText(
      normalized,
      runInline: runInline,
    );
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

  Future<List<ParsedChapter>> _splitChaptersForText(
    String text, {
    required bool runInline,
  }) async {
    final active = (rules ?? TxtTocRule.defaults)
        .where((rule) => rule.enabled && !rule.isFallback)
        .map((rule) => rule.pattern)
        .toList(growable: false);
    if (text.trim().isEmpty) return _splitChapters(text, const []);
    if (active.isEmpty) return _splitByChunk(text);
    if (runInline) return _splitChapters(text, active);

    String? bestPattern;
    var bestMatchCount = 0;
    var startIndex = 0;

    while (startIndex < active.length) {
      final result = ReceivePort();
      Isolate? worker;
      final controller = StreamController<dynamic>();
      final sub = result.listen(controller.add);
      final iter = StreamIterator<dynamic>(controller.stream);
      var currentRuleIndex = startIndex;
      try {
        worker = await Isolate.spawn(
          _probeTxtRulesInIsolate,
          (
            reply: result.sendPort,
            text: text,
            patterns: active,
            startIndex: startIndex,
          ),
          onError: result.sendPort,
          onExit: result.sendPort,
        );
        var finishedAll = false;
        while (await iter.moveNext().timeout(_perRuleTimeout)) {
          final message = iter.current;
          if (message is ({int ruleIndex, int matchCount})) {
            currentRuleIndex = message.ruleIndex + 1;
            if (message.matchCount > bestMatchCount) {
              bestMatchCount = message.matchCount;
              bestPattern = active[message.ruleIndex];
            }
          } else if (message == #done) {
            finishedAll = true;
            break;
          } else {
            // Isolate exited or errored; advance past the failing rule.
            currentRuleIndex++;
            break;
          }
        }
        startIndex = finishedAll ? active.length : currentRuleIndex;
      } on TimeoutException {
        // Skip only the pathological rule and continue checking the rest.
        startIndex = currentRuleIndex + 1;
      } finally {
        worker?.kill(priority: Isolate.immediate);
        await iter.cancel();
        await sub.cancel();
        await controller.close();
        result.close();
      }
    }

    if (bestPattern == null) {
      return _splitByChunk(text);
    }
    return _splitChapters(text, <String>[bestPattern]);
  }

  static int _countRuleMatches(String text, String pattern) {
    final RegExp rule;
    try {
      rule = TxtTocRule.compile(pattern);
    } on FormatException {
      return 0;
    }
    final matches = rule
        .allMatches(text)
        .where(
          (match) =>
              match.start != match.end && match.group(0)!.trim().isNotEmpty,
        )
        .toList(growable: false);
    if (matches.length >= 2 ||
        (matches.length == 1 &&
            text.substring(0, matches.first.start).trim().isEmpty)) {
      return matches.length;
    }
    return 0;
  }

  static List<ParsedChapter> _splitChapters(
    String text,
    List<String> patterns,
  ) {
    final trimmedAll = text.trim();
    if (trimmedAll.isEmpty) {
      return const <ParsedChapter>[
        ParsedChapter(index: 0, title: '正文', content: ''),
      ];
    }

    List<RegExpMatch>? bestMatches;
    for (final pattern in patterns) {
      final RegExp rule;
      try {
        rule = TxtTocRule.compile(pattern);
      } on FormatException {
        continue;
      }
      final matches = rule
          .allMatches(text)
          .where(
            (match) =>
                match.start != match.end && match.group(0)!.trim().isNotEmpty,
          )
          .toList(growable: false);
      if (matches.length >= 2 ||
          (matches.length == 1 &&
              text.substring(0, matches.first.start).trim().isEmpty)) {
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
      final bodyEnd = i + 1 < bestMatches.length
          ? bestMatches[i + 1].start
          : text.length;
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

  static List<ParsedChapter> _splitByChunk(String text) {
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

  String _stableId(String input) {
    var hash = 0x811C9DC5;
    for (final unit in input.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0x7FFFFFFF;
    }
    return 'txt-${hash.toRadixString(16)}';
  }
}

void _probeTxtRulesInIsolate(
  ({SendPort reply, String text, List<String> patterns, int startIndex}) args,
) {
  for (var i = args.startIndex; i < args.patterns.length; i++) {
    final matchCount = TxtBookParser._countRuleMatches(
      args.text,
      args.patterns[i],
    );
    args.reply.send((ruleIndex: i, matchCount: matchCount));
  }
  args.reply.send(#done);
}
