import 'dart:convert';
import 'dart:typed_data';

import 'package:core_domain/core_domain.dart';
import 'package:core_network/core_network.dart';
import 'package:rule_engine/rule_engine.dart';
import 'package:test/test.dart';

class _StubHttpClient implements HttpClientPort {
  _StubHttpClient(this.handler);

  final Future<NetworkResponse> Function(NetworkRequest req) handler;

  @override
  Future<NetworkResponse> send(NetworkRequest request) => handler(request);

  @override
  Future<void> close() async {}
}

void main() {
  group('SymmetricCrypto', () {
    test('round-trips AES-128/192/256 CBC and ECB with supported paddings', () {
      final plain48 = Uint8List.fromList(List<int>.generate(48, (i) => i));
      final plain37 = Uint8List.fromList(utf8.encode('Hello Legado coverDecodeJs decrypt 37'));

      final cases = <({String t, String key, String? iv, Uint8List data})>[
        (t: 'AES/CBC/NoPadding', key: 'f5d965df75336270', iv: '97b60394abc2fbe1', data: plain48),
        (t: 'AES/CBC/PKCS5Padding', key: 'f5d965df75336270', iv: '97b60394abc2fbe1', data: plain37),
        (t: 'AES/CBC/PKCS7Padding', key: '0123456789abcdef01234567', iv: 'abcdef0123456789', data: plain37),
        (t: 'AES/ECB/PKCS5Padding', key: '0123456789abcdef0123456789abcdef', iv: null, data: plain37),
        (t: 'AES/ECB/NoPadding', key: '0123456789abcdef', iv: null, data: plain48),
        (t: 'AES/CBC/ZeroPadding', key: '0123456789abcdef', iv: 'abcdef0123456789', data: plain37),
      ];

      for (final c in cases) {
        final crypto = SymmetricCrypto(
          transformation: c.t,
          key: c.key,
          iv: c.iv,
        );
        final ct = crypto.encryptBytes(c.data);
        final pt = crypto.decryptBytes(ct);
        expect(pt, equals(c.data), reason: 'Failed for ${c.t} (${c.key.length}B key)');
      }
    });

    test('matches FIPS-197 AES-128 ECB single-block test vector', () {
      Uint8List hex(String s) => Uint8List.fromList(<int>[
            for (var i = 0; i < s.length; i += 2)
              int.parse(s.substring(i, i + 2), radix: 16),
          ]);

      final crypto = SymmetricCrypto(
        transformation: 'AES/ECB/NoPadding',
        key: hex('000102030405060708090a0b0c0d0e0f'),
      );
      final pt = hex('00112233445566778899aabbccddeeff');
      final expectedCt = hex('69c4e0d86a7b0430d8cdb78070b4c55a');
      expect(crypto.encryptBytes(pt), equals(expectedCt));
      expect(crypto.decryptBytes(expectedCt), equals(pt));
    });
  });

  group('BookSource.coverDecodeJs & LegadoJsRuntime.decryptCoverBytes', () {
    const key = 'f5d965df75336270';
    const iv = '97b60394abc2fbe1';
    final samplePlain = Uint8List.fromList(
      List<int>.generate(64, (i) => (i * 7 + 3) & 0xff),
    );
    final sampleEncrypted = SymmetricCrypto(
      transformation: 'AES/CBC/NoPadding',
      key: key,
      iv: iv,
    ).encryptBytes(samplePlain);

    test('round-trips coverDecodeJs through fromLegadoJson / toLegadoJson / copyWith', () {
      const rule =
          'java.createSymmetricCrypto("AES/CBC/NoPadding", "$key", "$iv").decrypt(result);';
      final source = BookSource.parseSources(jsonEncode(<Map<String, Object?>>[
        <String, Object?>{
          'bookSourceUrl': 'https://example.test',
          'bookSourceName': 'Test',
          'bookSourceType': 4,
          'coverDecodeJs': rule,
        },
      ])).single;

      expect(source.coverDecodeJs, rule);
      expect(source.toLegadoJson()['coverDecodeJs'], rule);
      expect(source.copyWith(name: 'Renamed').coverDecodeJs, rule);
    });

    test('decrypts cover via fast native path', () async {
      final source = BookSource.fromLegadoJson(<String, Object?>{
        'bookSourceUrl': 'https://example.test',
        'bookSourceName': 'FastPath',
        'coverDecodeJs':
            'java.createSymmetricCrypto("AES/CBC/NoPadding", "$key", "$iv").decrypt(result);',
      });
      final runtime = LegadoJsRuntime();
      final out = await runtime.decryptCoverBytes(
        source,
        'https://cdn.example/cover.webp',
        sampleEncrypted,
      );
      expect(out, equals(samplePlain));
    });

    test('decrypts cover via general JS runtime path using opaque byte token', () async {
      final source = BookSource.fromLegadoJson(<String, Object?>{
        'bookSourceUrl': 'https://example.test',
        'bookSourceName': 'GeneralPath',
        'coverDecodeJs': '''@js:
var k = "$key";
var v = "$iv";
if (String(src).indexOf("enc") >= 0) {
  java.createSymmetricCrypto("AES/CBC/NoPadding", k, v).decrypt(result);
} else {
  result;
}''',
      });
      final logs = <String>[];
      final runtime = LegadoJsRuntime(onLog: logs.add);

      final decrypted = await runtime.decryptCoverBytes(
        source,
        'https://cdn.example/enc-cover.webp',
        sampleEncrypted,
      );
      expect(decrypted, equals(samplePlain), reason: 'logs=$logs');

      final untouched = await runtime.decryptCoverBytes(
        source,
        'https://cdn.example/plain-cover.webp',
        samplePlain,
      );
      expect(untouched, equals(samplePlain));
    });

    test('LocalRuleExecutor emits cover hints with merged headers and imageDecode', () async {
      const rule =
          'java.createSymmetricCrypto("AES/CBC/NoPadding", "$key", "$iv").decrypt(result);';
      final source = BookSource.fromLegadoJson(<String, Object?>{
        'bookSourceUrl': 'https://example.test',
        'bookSourceName': 'HintTest',
        'bookSourceType': 4,
        'header': jsonEncode(<String, String>{
          'Referer': 'https://example.test/',
          'User-Agent': 'CustomUA/1.0',
        }),
        'coverDecodeJs': rule,
        'searchUrl': 'https://example.test/search?q={{key}}&p={{page}}',
        'ruleSearch': <String, String>{
          'bookList': r'$.items[*]',
          'name': r'$.title',
          'bookUrl': r'$.url',
          'coverUrl': r'$.cover',
        },
        'ruleBookInfo': <String, String>{
          'name': r'$.title',
          'coverUrl': r'$.cover',
        },
      });

      final http = _StubHttpClient((req) async {
        if (req.url.contains('/search')) {
          return NetworkResponse(
            statusCode: 200,
            finalUrl: req.url,
            body: jsonEncode(<String, Object?>{
              'items': <Map<String, String>>[
                <String, String>{
                  'title': 'Item 1',
                  'url': 'https://example.test/video/1',
                  'cover':
                      'https://cdn.example/1.webp,{"headers":{"X-Cover":"1"}}',
                },
              ],
            }),
          );
        }
        return NetworkResponse(
          statusCode: 200,
          finalUrl: req.url,
          body: jsonEncode(<String, String>{
            'title': 'Item 1',
            'cover': '/covers/1.webp',
          }),
        );
      });

      final hints = <({String sourceUrl, QysgCoverHint hint})>[];
      final executor = LocalRuleExecutor(
        httpClient: http,
        onCoverHint: (s, hint) => hints.add((sourceUrl: s.url, hint: hint)),
      );

      final searchResults = await executor.search(source, 'test', page: 1);
      expect(searchResults.single.coverUrl, 'https://cdn.example/1.webp');
      expect(hints, hasLength(1));
      expect(hints.single.hint.resolvedUrl, 'https://cdn.example/1.webp');
      expect(hints.single.hint.imageDecode, isTrue);
      expect(hints.single.hint.headers['Referer'], 'https://example.test/');
      expect(hints.single.hint.headers['User-Agent'], 'CustomUA/1.0');
      expect(hints.single.hint.headers['X-Cover'], '1');

      hints.clear();
      final info = await executor.getBookInfo(source, 'https://example.test/video/1');
      expect(info.coverUrl, 'https://example.test/covers/1.webp');
      expect(hints, hasLength(1));
      expect(hints.single.hint.resolvedUrl, 'https://example.test/covers/1.webp');
      expect(hints.single.hint.imageDecode, isTrue);
      expect(hints.single.hint.headers['Referer'], 'https://example.test/');
    });
  });
}
