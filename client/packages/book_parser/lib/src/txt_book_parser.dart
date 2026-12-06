import 'package:book_parser/src/book_parser.dart';

/// TXT chapter detection parser skeleton (scheduled for M2).
class TxtBookParser implements BookParser {
  const TxtBookParser();

  @override
  bool canParse(String filePath) =>
      filePath.toLowerCase().endsWith('.txt');

  @override
  Future<ParsedBook> parse(String filePath) async {
    throw UnimplementedError(
      'TxtBookParser.parse is scheduled for M2 ($filePath)',
    );
  }
}
