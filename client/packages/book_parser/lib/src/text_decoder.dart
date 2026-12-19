import 'dart:convert';
import 'dart:typed_data';

import 'package:charset/charset.dart';

class DecodedText {
  const DecodedText({
    required this.text,
    required this.charsetName,
  });

  final String text;
  final String charsetName;
}

class TextDecoder {
  const TextDecoder._();

  static DecodedText decode(Uint8List bytes) {
    if (bytes.isEmpty) {
      return const DecodedText(text: '', charsetName: 'utf-8');
    }

    // UTF-8 BOM
    if (bytes.length >= 3 &&
        bytes[0] == 0xEF &&
        bytes[1] == 0xBB &&
        bytes[2] == 0xBF) {
      return DecodedText(
        text: utf8.decode(Uint8List.sublistView(bytes, 3), allowMalformed: true),
        charsetName: 'utf-8',
      );
    }

    // UTF-16 LE BOM
    if (bytes.length >= 2 && bytes[0] == 0xFF && bytes[1] == 0xFE) {
      return DecodedText(
        text: _decodeUtf16(Uint8List.sublistView(bytes, 2), littleEndian: true),
        charsetName: 'utf-16le',
      );
    }

    // UTF-16 BE BOM
    if (bytes.length >= 2 && bytes[0] == 0xFE && bytes[1] == 0xFF) {
      return DecodedText(
        text: _decodeUtf16(Uint8List.sublistView(bytes, 2), littleEndian: false),
        charsetName: 'utf-16be',
      );
    }

    // Try strict UTF-8 first.
    try {
      return DecodedText(
        text: utf8.decode(bytes, allowMalformed: false),
        charsetName: 'utf-8',
      );
    } on FormatException {
      // Try GBK (standard Chinese legacy TXT encoding).
      try {
        return DecodedText(
          text: gbk.decode(bytes),
          charsetName: 'gbk',
        );
      } catch (_) {
        // Safe lossy fallback.
        return DecodedText(
          text: utf8.decode(bytes, allowMalformed: true),
          charsetName: 'utf-8',
        );
      }
    }
  }

  static String _decodeUtf16(Uint8List bytes, {required bool littleEndian}) {
    final pairCount = bytes.length ~/ 2;
    final units = Uint16List(pairCount);
    for (var i = 0; i < pairCount; i++) {
      final low = bytes[i * 2];
      final high = bytes[i * 2 + 1];
      units[i] = littleEndian ? (low | (high << 8)) : ((low << 8) | high);
    }
    return String.fromCharCodes(units);
  }
}
