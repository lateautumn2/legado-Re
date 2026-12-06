import 'package:book_parser/src/book_parser.dart';

/// EPUB DOM/CSS parser skeleton porting legacy EpubLayoutEngine concepts in M2.
class EpubBookParser implements BookParser {
  const EpubBookParser();

  @override
  bool canParse(String filePath) =>
      filePath.toLowerCase().endsWith('.epub');

  @override
  Future<ParsedBook> parse(String filePath) async {
    throw UnimplementedError(
      'EpubBookParser.parse is scheduled for M2 ($filePath)',
    );
  }
}
