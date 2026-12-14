import 'package:core_domain/core_domain.dart';
import 'package:test/test.dart';

void main() {
  group('MediaStreamTarget', () {
    test('extracts per-URL headers, strips fragment, and detects HLS', () {
      final parsed = MediaStreamTarget.parse(
        'https://cdn.example.com/live/master.m3u8?k=1&amp;b=2#gqc-ink-online-play-auto-player,{"headers":{"Referer":"https://gqc.ink/","User-Agent":"UA2"}}',
        baseHeaders: const <String, String>{
          'user-agent': 'UA1',
          'Cookie': 'a=1',
        },
        stripFragment: true,
      );

      expect(parsed.url, 'https://cdn.example.com/live/master.m3u8?k=1&b=2');
      expect(parsed.isHls, isTrue);
      expect(parsed.headers['Referer'], 'https://gqc.ink/');
      expect(parsed.headers['User-Agent'], 'UA2');
      expect(parsed.headers['Cookie'], 'a=1');
    });

    test('parses comma-JSON headers after fragmentless image URL', () {
      final parsed = MediaStreamTarget.parse(
        '[IMG:https://img.example.com/1.jpg,{"headers":{"Referer":"https://www.mkzhan.com/"}}]',
      );
      expect(parsed.url, 'https://img.example.com/1.jpg');
      expect(parsed.headers['Referer'], 'https://www.mkzhan.com/');
      expect(parsed.isHls, isFalse);
    });
  });

  group('BookSource.fromQysgHtml media inference', () {
    test('detects QYSG audio source such as 书音FM as audio', () {
      const html = '''
<!DOCTYPE html>
<html>
<head><title>书音FM</title></head>
<body></body>
<script>
class FlutterJSBridge {}
const flutterBridge = new FlutterJSBridge();
async function info(bookurl) {
  return JSON.stringify({
    "bookUrl": bookurl,
    "name": "三体",
    "type": 1
  });
}
</script>
</html>
''';
      final source = BookSource.fromQysgHtml(
        html,
        sourceUrlHint: 'https://m.shuyinfm.com/',
      );
      expect(source.type, BookSourceType.audio);
    });
  });
}
