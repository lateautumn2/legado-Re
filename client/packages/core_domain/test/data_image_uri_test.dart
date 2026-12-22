import 'dart:convert';

import 'package:core_domain/core_domain.dart';
import 'package:test/test.dart';

void main() {
  test('DataImageUri extracts readable text from SVG base64 data URI', () {
    const svg =
        '<?xml version="1.0" encoding="UTF-8"?>'
        '<svg xmlns="http://www.w3.org/2000/svg" width="530" height="200">'
        '<text x="20" y="40">第一行</text>'
        '<text x="80" y="40">同行补充</text>'
        '<text x="20" y="80"><tspan>第二行 &amp; 提示</tspan></text>'
        '</svg>';
    final uri = 'data:image/svg+xml;base64,${base64Encode(utf8.encode(svg))}';

    expect(DataImageUri.isSvgDataImage(uri), isTrue);
    expect(DataImageUri.extractSvgText(uri), '第一行同行补充\n第二行 & 提示');
    expect(DataImageUri.normalizeBareDataImages(uri).trim(), '第一行同行补充\n第二行 & 提示');
  });

  test('DataImageUri wraps pure-vector SVG without text as [IMG:...]', () {
    const svg =
        '<svg xmlns="http://www.w3.org/2000/svg" width="10" height="10">'
        '<path d="M0 0 L10 10"/></svg>';
    final uri = 'data:image/svg+xml;base64,${base64Encode(utf8.encode(svg))}';

    expect(DataImageUri.extractSvgText(uri), isNull);
    expect(DataImageUri.normalizeBareDataImages(uri).trim(), '[IMG:$uri]');
  });

  test('DataImageUri decodes raster base64 PNG bytes', () {
    const pngBase64 =
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=';
    const uri = 'data:image/png;base64,$pngBase64';
    final bytes = DataImageUri.decodeBase64Bytes(uri);
    expect(bytes, isNotNull);
    expect(bytes!.take(4).toList(), <int>[0x89, 0x50, 0x4E, 0x47]);
  });
}
