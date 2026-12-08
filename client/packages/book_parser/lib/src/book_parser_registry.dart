import 'dart:typed_data';

import 'package:book_parser/src/book_parser.dart';
import 'package:book_parser/src/epub_book_parser.dart';
import 'package:book_parser/src/txt_book_parser.dart';

class LocalBookParserFacade {
  const LocalBookParserFacade({
    this.txtParser = const TxtBookParser(),
    this.epubParser = const EpubBookParser(),
  });

  final TxtBookParser txtParser;
  final EpubBookParser epubParser;

  bool isSupported(String filePath) =>
      txtParser.canParse(filePath) || epubParser.canParse(filePath);

  Future<ParsedBook> parseFile(String filePath, {String? imageOutputDir}) {
    if (epubParser.canParse(filePath)) {
      return epubParser.parse(filePath, imageOutputDir: imageOutputDir);
    }
    if (txtParser.canParse(filePath)) {
      return txtParser.parse(filePath);
    }
    throw UnsupportedError('Unsupported local book format: $filePath');
  }

  Future<ParsedBook> parseBytes(
    Uint8List bytes, {
    required String fileName,
    String? filePath,
    String? imageOutputDir,
  }) {
    if (epubParser.canParse(fileName)) {
      return epubParser.parseBytes(
        bytes,
        fileName: fileName,
        filePath: filePath,
        imageOutputDir: imageOutputDir,
      );
    }
    if (txtParser.canParse(fileName)) {
      return txtParser.parseBytes(
        bytes,
        fileName: fileName,
        filePath: filePath,
      );
    }
    throw UnsupportedError('Unsupported local book format: $fileName');
  }
}
