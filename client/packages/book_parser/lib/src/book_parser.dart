import 'package:core_domain/core_domain.dart';

class ParsedChapter {
  const ParsedChapter({
    required this.index,
    required this.title,
    required this.content,
  });

  final int index;
  final String title;
  final String content;
}

class ParsedBook {
  const ParsedBook({
    required this.book,
    required this.chapters,
  });

  final Book book;
  final List<ParsedChapter> chapters;
}

abstract interface class BookParser {
  bool canParse(String filePath);
  Future<ParsedBook> parse(String filePath);
}
