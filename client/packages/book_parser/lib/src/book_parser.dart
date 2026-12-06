import 'dart:typed_data';

import 'package:core_domain/core_domain.dart';

class ParsedChapter {
  const ParsedChapter({
    required this.index,
    required this.title,
    required this.content,
    this.startOffset,
    this.endOffset,
  });

  final int index;
  final String title;
  final String content;
  final int? startOffset;
  final int? endOffset;
}

class ParsedBook {
  const ParsedBook({
    required this.book,
    required this.chapters,
    this.charset = 'utf-8',
  });

  final Book book;
  final List<ParsedChapter> chapters;
  final String charset;
}

abstract interface class BookParser {
  bool canParse(String filePath);
  Future<ParsedBook> parse(String filePath);
  Future<ParsedBook> parseBytes(
    Uint8List bytes, {
    required String fileName,
    String? filePath,
  });
}
