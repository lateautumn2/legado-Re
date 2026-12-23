import 'dart:convert';

import 'package:core_domain/core_domain.dart';
import 'package:rule_engine/rule_engine.dart';
import 'package:test/test.dart';

void main() {
  const source = BookSource(
    url: 'https://vip.qingtian618.com/#%E5%85%89%E9%81%87%E8%81%9A%E5%90%88',
    name: '光遇聚合',
    qysgHtml: '<html></html>',
  );

  test('QysgResultMapper preserves full body with nested JSON dp badges and strips review SVG button', () {
    final svg = base64Encode(
      utf8.encode(
        '<svg xmlns="http://www.w3.org/2000/svg"><text x="10" y="20">章末评论</text></svg>',
      ),
    );
    final html =
        '大家好，又见面了。<img src="dp:99+,{"js":"showCmt(\'https://cdn.example.com/get_para_review?para=0\', \'番茄\', \'段评\')"}"/>\n'
        '休息了几个月，对大家甚是想念。<img src="dp:99+,{"js":"showCmt(\'https://cdn.example.com/get_para_review?para=1\', \'番茄\', \'段评\')"}"/>\n'
        '正文第三段包含真实内容。<br/>\n'
        '<img src="data:image/svg+xml;base64,$svg,{"js":"showCmt(\'/get_review?source=番茄\', \'番茄\', \'本章说\')"}"/>';

    final parsed = QysgResultMapper.parseContent(html, source);
    expect(parsed, contains('大家好，又见面了。'));
    expect(parsed, contains('休息了几个月，对大家甚是想念。'));
    expect(parsed, contains('正文第三段包含真实内容。'));
    expect(parsed, contains('[DP:99+|'));
    expect(parsed, contains('[DP:本章说|'));
    expect(parsed, isNot(contains('dp:')));
    expect(parsed, isNot(contains('data:image/svg')));

    // Extracting markers recovers exact label + action and leaves clean text.
    final firstLine = parsed.split('\n').first;
    final extracted = ParagraphCommentMarker.extractMarkers(firstLine);
    expect(extracted.text, '大家好，又见面了。');
    expect(extracted.markers, hasLength(1));
    expect(extracted.markers.first.label, '99+');
    final cmt = ParagraphCommentMarker.parseShowCmt(extracted.markers.first.action);
    expect(cmt, isNotNull);
    expect(cmt!.url, 'https://cdn.example.com/get_para_review?para=0');
    expect(cmt.title, '段评');
  });

  test('QysgResultMapper still preserves normal remote illustrations', () {
    const html =
        '第一段。<img src="https://img.example.com/pic.jpg"/>\n第二段。';
    final parsed = QysgResultMapper.parseContent(html, source);
    expect(parsed, contains('第一段。'));
    expect(parsed, contains('[IMG:https://img.example.com/pic.jpg]'));
    expect(parsed, contains('第二段。'));
  });

  test('QysgResultMapper normalizes HTML/escaped intro in book info', () {
    final book = QysgResultMapper.parseBookInfo(
      <String, Object?>{
        'name': '测试书籍',
        'author': '测试作者',
        'bookUrl': 'https://example.com/book/1',
        'intro': '  &lt;p&gt;第一行&nbsp;简介&lt;br/&gt;第二行&lt;/p&gt;\\n第三行  ',
      },
      source,
      'https://example.com/book/1',
    );
    expect(book.intro, '第一行 简介\n第二行\n\n第三行');

    final prefixed = QysgBridgeHelpers.normalizeIntro(
      '  @HTML:<div class="intro">\n  <p>  \u3000\u3000A   1  </p>\n  <p>B<img src="x"/><br/>\n  C</p>\n</div>',
    );
    expect(prefixed, 'A 1\n\nB\nC');
  });

  test('QysgBridgeHelpers.antiBotChallengeReason ignores harmless JSD beacons on HTTP 200 pages', () {
    final realPage = '''
<html>
  <head><title>第一章 正文标题</title></head>
  <body>
    <div id="content">${'这是一段真实的小说正文内容。' * 500}</div>
    <script>
      window.__CF\$cv\$params={r:'abc123',t:'1700000000'};
      var a=document.createElement('script');
      a.src='/cdn-cgi/challenge-platform/scripts/jsd/main.js';
      document.head.appendChild(a);
    </script>
    <script>var b='/cdn-cgi/challenge-platform/h/b/invisible/x.js';</script>
  </body>
</html>
''';
    expect(
      QysgBridgeHelpers.antiBotChallengeReason(
        statusCode: 200,
        body: realPage,
      ),
      isNull,
    );
    expect(
      QysgBridgeHelpers.antiBotChallengeReason(
        statusCode: 200,
        body: '<html><head><title>Just a moment...</title></head><body></body></html>',
      ),
      'title',
    );
    expect(
      QysgBridgeHelpers.antiBotChallengeReason(
        statusCode: 200,
        body: '<html><body><script>window._cf_chl_opt={};</script></body></html>',
      ),
      'chl_opt',
    );
    expect(
      QysgBridgeHelpers.antiBotChallengeReason(
        statusCode: 403,
        body: '<html><script src="/cdn-cgi/challenge-platform/h/g/orchestrate/chl_page/v1"></script></html>',
      ),
      'platform',
    );
    expect(
      QysgBridgeHelpers.classifyTitleForDiagnostics(
        '<html><head><title>请稍候…</title></head><body></body></html>',
      ),
      'cf_zh',
    );
    expect(
      QysgBridgeHelpers.classifyTitleForDiagnostics(
        '<html><head><title>第一章 正文</title></head><body></body></html>',
      ),
      'normal',
    );
  });
}
