import 'dart:convert';

import 'package:core_domain/core_domain.dart';
import 'package:test/test.dart';

void main() {
  group('ParagraphCommentMarker (Legado & QYSG)', () {
    test('parses HTML-entity-escaped dp src with whitespace before JSON', () {
      const html =
          '正文内容<img data-src="dp:18, {&quot;js&quot;:&quot;showCmt(\'https://cdn.example.com/get_para_review?p=1\',\'番茄\',\'段评\')&quot;}"/>后文';

      final replaced = ParagraphCommentMarker.replaceImgTagsBraceAware(
        html,
        (rawSrc) => ParagraphCommentMarker.tryParseDpSrc(rawSrc)?.encode() ?? '',
      );

      final extracted = ParagraphCommentMarker.extractMarkers(replaced);
      expect(extracted.text, '正文内容后文');
      expect(extracted.markers, hasLength(1));
      expect(extracted.markers.single.label, '18');
      final cmt = ParagraphCommentMarker.parseShowCmt(
        extracted.markers.single.action,
      );
      expect(cmt?.url, 'https://cdn.example.com/get_para_review?p=1');
      expect(cmt?.title, '段评');
    });

    test('parses Legado java.startBrowserDp / startBrowser / direct url payloads', () {
      final dpCall = ParagraphCommentMarker.parseShowCmt(
        '''{"js":"java.startBrowserDp('https://example.com/dp?p=2','书友段评')"}''',
      );
      expect(dpCall?.url, 'https://example.com/dp?p=2');
      expect(dpCall?.title, '书友段评');

      final startCall = ParagraphCommentMarker.parseShowCmt(
        '''{"js":"startBrowser('/para?p=3','段评页')"}''',
      );
      expect(startCall?.url, '/para?p=3');
      expect(startCall?.title, '段评页');

      final directJson = ParagraphCommentMarker.parseShowCmt(
        '{"url":"https://example.com/review/4","title":"热评"}',
      );
      expect(directJson?.url, 'https://example.com/review/4');
      expect(directJson?.title, '热评');
    });

    test('parses Legado SVG bubble with {"click":"showCmt(...)"} and strips chapter review', () {
      final bubbleSvg = base64Encode(
        utf8.encode('<svg xmlns="http://www.w3.org/2000/svg"><text x="4" y="12">99+</text></svg>'),
      );
      final chapterSvg = base64Encode(
        utf8.encode('<svg xmlns="http://www.w3.org/2000/svg"><text x="4" y="12">本章说</text></svg>'),
      );
      final html =
          '大家好。<img src="data:image/svg+xml;base64,$bubbleSvg,{"click":"showCmt(\'https://v1.example.com/get_para_review?para=0&source=番茄\',\'番茄\',\'段评\')"}"/>'
          '<img src="data:image/svg+xml;base64,$chapterSvg,{"click":"showCmt(\'/get_review?item_id=1\',\'番茄\',\'本章说\')"}"/>';

      final replaced = ParagraphCommentMarker.replaceImgTagsBraceAware(
        html,
        (rawSrc) {
          final dp = ParagraphCommentMarker.tryParseDpSrc(rawSrc) ??
              ParagraphCommentMarker.tryParseSvgCommentSrc(rawSrc);
          if (dp != null) return dp.encode();
          if (ParagraphCommentMarker.isChapterReviewSrc(rawSrc)) return '';
          return '';
        },
      );

      final extracted = ParagraphCommentMarker.extractMarkers(replaced);
      expect(extracted.text, '大家好。');
      expect(extracted.markers, hasLength(2));
      expect(extracted.markers[0].label, '99+');
      final cmt = ParagraphCommentMarker.parseShowCmt(
        extracted.markers[0].action,
      );
      expect(cmt?.url, 'https://v1.example.com/get_para_review?para=0&source=番茄');
      expect(cmt?.title, '段评');
      expect(extracted.markers[1].label, '本章说');
      final chapterCmt = ParagraphCommentMarker.parseShowCmt(
        extracted.markers[1].action,
      );
      expect(chapterCmt?.url, '/get_review?item_id=1');
      expect(chapterCmt?.title, '本章说');
    });

    test('parses HTTP chapter_review_svg tag with mixed quotes', () {
      const html =
          '''<p>正文末尾。</p>\n<img src="https://v1.example.com/chapter_review_svg?book_id=abc&item_id=123&img=1,{'type':'qtbzs',"click":"showCmt('https://v1.example.com/get_review?book_id=abc&item_id=123&source=番茄','番茄','本章说' )",'style':'FULL'}">''';

      final replaced = ParagraphCommentMarker.replaceImgTagsBraceAware(
        html,
        (rawSrc) {
          final dp = ParagraphCommentMarker.tryParseDpSrc(rawSrc) ??
              ParagraphCommentMarker.tryParseSvgCommentSrc(rawSrc) ??
              ParagraphCommentMarker.tryParseChapterReviewSrc(rawSrc);
          return dp?.encode() ?? '';
        },
      );

      final extracted = ParagraphCommentMarker.extractMarkers(replaced);
      expect(extracted.markers, hasLength(1));
      expect(extracted.markers.single.label, '本章说');
      final cmt = ParagraphCommentMarker.parseShowCmt(
        extracted.markers.single.action,
      );
      expect(
        cmt?.url,
        'https://v1.example.com/get_review?book_id=abc&item_id=123&source=番茄',
      );
      expect(cmt?.title, '本章说');
    });

    test('does not cross closing quote into another attribute when extracting src', () {
      const html =
          '<img src="https://example.com/pic.jpg" data-extra="x,{&quot;k&quot;:&quot;v&quot;}">';

      String? captured;
      ParagraphCommentMarker.replaceImgTagsBraceAware(html, (rawSrc) {
        captured = rawSrc;
        return '';
      });
      expect(captured, 'https://example.com/pic.jpg');
    });

    test('parses mowan showPara / showChapter / hot comment SVG badges', () {
      final bubbleSvg = base64Encode(
        utf8.encode('<svg xmlns="http://www.w3.org/2000/svg"><text>12</text></svg>'),
      );
      final hotSvg = base64Encode(
        utf8.encode('<svg xmlns="http://www.w3.org/2000/svg"><text>神评论</text><text>这段写得太好了啊真的太棒了</text></svg>'),
      );
      final chapterSvg = base64Encode(
        utf8.encode('<svg xmlns="http://www.w3.org/2000/svg"><text>本章说</text></svg>'),
      );
      final html =
          '<p>正文段落<img src="data:image/svg+xml;base64,$bubbleSvg,{"click":"showPara(\'https://www.mowan.lol/api/comment/para?p=1\' )","style":"text"}"></p>'
          '<img src="data:image/svg+xml;base64,$hotSvg,{"click":"showPara(\'https://www.mowan.lol/api/comment/para?p=1\' )","style":"FULL"}">'
          '<img src="data:image/svg+xml;base64,$chapterSvg,{"click":"showChapter(\'https://www.mowan.lol/api/comment/chapter?c=1\' )","style":"FULL"}">';

      final replaced = ParagraphCommentMarker.replaceImgTagsBraceAware(
        html,
        (rawSrc) =>
            (ParagraphCommentMarker.tryParseDpSrc(rawSrc) ??
                    ParagraphCommentMarker.tryParseSvgCommentSrc(rawSrc) ??
                    ParagraphCommentMarker.tryParseChapterReviewSrc(rawSrc))
                ?.encode() ??
            '',
      );
      final extracted = ParagraphCommentMarker.extractMarkers(replaced);
      expect(extracted.markers, hasLength(3));
      expect(extracted.markers[0].label, '12');
      expect(
        ParagraphCommentMarker.parseShowCmt(extracted.markers[0].action)?.url,
        'https://www.mowan.lol/api/comment/para?p=1',
      );
      expect(
        ParagraphCommentMarker.parseShowCmt(extracted.markers[0].action)?.title,
        '段评',
      );
      expect(extracted.markers[1].label, '神评论');
      expect(extracted.markers[2].label, '本章说');
      expect(
        ParagraphCommentMarker.parseShowCmt(extracted.markers[2].action)?.title,
        '本章说',
      );
    });
  });
}
