import 'dart:convert';

import 'package:core_domain/core_domain.dart';
import 'package:test/test.dart';

void main() {
  test('parses remote-url QYSG JSON source and preserves round-trip format', () {
    const raw =
        '[{"bookSourceUrl":"https://www.mowan.lol#","bookSourceName":"魔丸小说","enabledExplore":true,"enabled":true,"bookSourceGroup":"","author":"魔丸","help":false,"html":"https://www.mowan.lol/api/qreadSource","login":true,"customButton":false,"eventListener":false}]';

    final sources = BookSource.parseSources(raw);
    expect(sources, hasLength(1));
    final source = sources.single;

    expect(source.isQysg, isTrue);
    expect(source.name, '魔丸小说');
    expect(source.url, 'https://www.mowan.lol#');
    expect(source.qysgHtml, 'https://www.mowan.lol/api/qreadSource');
    expect(
      BookSource.looksLikeQysgRemoteHtmlUrl(source.qysgHtml!),
      isTrue,
    );
    expect(source.enabled, isTrue);
    expect(source.enabledExplore, isTrue);
    expect(source.hasExplore, isTrue);
    expect(source.searchUrl, 'qysg://search');
    expect(source.loginUrl, 'qysg://login');
    expect(source.comment, contains('魔丸'));

    // Round-trip through SQLite/JSON persistence preserves remote URL.
    final exported = jsonEncode(source.toLegadoJson());
    final restored = BookSource.parseSources(exported).single;
    expect(restored.isQysg, isTrue);
    expect(restored.qysgHtml, 'https://www.mowan.lol/api/qreadSource');
    expect(restored.searchUrl, 'qysg://search');
    expect(restored.exploreUrl, 'qysg://explore');
  });

  test('does not misclassify Legado sources with html rule fields as QYSG', () {
    const raw = '''
    [{
      "bookSourceUrl": "https://example.com",
      "bookSourceName": "普通阅读源",
      "searchUrl": "/search?q={{key}}",
      "ruleSearch": {"bookList": ".item", "name": "h3", "bookUrl": "a@href"},
      "html": "https://example.com/info"
    }]
    ''';

    final source = BookSource.parseSources(raw).single;
    expect(source.isQysg, isFalse);
    expect(source.format, BookSourceFormat.legado);
  });
}
