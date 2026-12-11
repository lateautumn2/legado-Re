import 'dart:io';

import 'package:core_domain/core_domain.dart';
import 'package:core_network/core_network.dart';
import 'package:rule_engine/rule_engine.dart';
import 'package:test/test.dart';

class _Client implements HttpClientPort {
  _Client(this.response);
  final NetworkResponse response;
  NetworkRequest? lastRequest;

  @override
  Future<NetworkResponse> send(NetworkRequest request) async {
    lastRequest = request;
    return response;
  }
}

void main() {
  test(
    'all four default rules return inline definitions on recorded shapes',
    () async {
      const words = ['春风', '春风', 'serendipity', 'serendipity'];
      const samples = [
        '<div id="sense-xxjs"><div class="xxjs-item__def">春日和暖的风</div></div>',
        '<div id="ly"><div class="h_title">春天的风</div></div>',
        '<ul class="dict-basic-ul"><li>善于发现新事物</li></ul>',
        '[{"meanings":[{"definitions":[{"definition":"a happy discovery"}]}]}]',
      ];
      const expected = ['春日和暖的风', '春天的风', '善于发现新事物', 'a happy discovery'];
      expect(DictionaryRule.defaults, hasLength(4));
      for (final (index, rule) in DictionaryRule.defaults.indexed) {
        expect(rule.showRule, isNotEmpty);
        final client = _Client(
          NetworkResponse(statusCode: 200, body: samples[index]),
        );
        expect(
          await DictionaryLookup(client).lookup(rule, words[index]),
          expected[index],
        );
      }
    },
  );

  test(
    'refreshes an old built-in without resetting its switch or custom rules',
    () {
      const oldHan = DictionaryRule(
        name: '汉典词典 (ZDIC)',
        urlRule: 'https://www.zdic.net/hans/{{key}}',
        enabled: false,
        sortNumber: 1,
      );
      const own = DictionaryRule(
        name: '自建',
        urlRule: 'https://example.com/?q={{key}}',
      );
      final settings = AppSettings.fromJson(
        const AppSettings(dictionaryRules: [own, oldHan]).toJson(),
      );
      final rules = settings.effectiveDictionaryRules;
      expect(rules.first, own);
      expect(rules.last.showRule, isNotEmpty);
      expect(rules.last.enabled, isFalse);
      expect(rules.last.sortNumber, 1);
    },
  );

  test('public dictionary endpoints return inline definitions', () async {
    const words = ['春风', '春风', 'serendipity', 'serendipity'];
    const expected = ['风', '风', '运气', 'discov'];
    final lookup = DictionaryLookup(DioHttpClient());
    for (final (index, rule) in DictionaryRule.defaults.indexed) {
      final result = await lookup.lookup(rule, words[index]);
      expect(
        result.toLowerCase(),
        contains(expected[index]),
        reason: rule.name,
      );
    }
  }, skip: Platform.environment['LEGADO_LIVE_DICT'] != '1');
  test('imports Reading R fields and persists order, edits and empty list', () {
    final rules = DictionaryRule.decode(r'''
      [{"name":"海词","urlRule":"https://example.com/?q={{key}}",
        "showRule":"tag.body@all","enabled":false,"sortNumber":2}]
    ''');
    final settings = AppSettings(dictionaryRules: rules);
    expect(AppSettings.fromJson(settings.toJson()), settings);
    expect(settings.effectiveDictionaryRules.single.sortNumber, 2);
    expect(settings.effectiveDictionaryRules.single.enabled, isFalse);
    expect(
      AppSettings.fromJson(
        const AppSettings(dictionaryRules: []).toJson(),
      ).effectiveDictionaryRules,
      isEmpty,
    );
    expect(DictionaryRule.defaults.every((rule) => rule.isSupported), isTrue);
  });

  test(
    'encodes selected words and extracts plain HTML or JSON definitions',
    () async {
      final html = _Client(
        const NetworkResponse(
          statusCode: 200,
          body:
              '<div id="def"><script>alert(1)</script><p>释义 &amp; 示例</p></div>',
        ),
      );
      final htmlText = await DictionaryLookup(html).lookup(
        const DictionaryRule(
          name: '样例',
          urlRule: 'https://example.com/?q={{key}}',
          showRule: '#def@all',
        ),
        'a&词+?',
      );
      expect(htmlText, '释义 & 示例');
      expect(Uri.parse(html.lastRequest!.url).queryParameters['q'], 'a&词+?');
      expect(html.lastRequest!.followRedirects, isFalse);

      final json = _Client(
        const NetworkResponse(statusCode: 200, body: '{"definition":"查询成功"}'),
      );
      final jsonText = await DictionaryLookup(json).lookup(
        const DictionaryRule(
          name: '样例',
          urlRule:
              'https://example.com/lookup,{"method":"POST","body":"input={{key}}"}',
          showRule: r'$.definition',
        ),
        'query & test',
      );
      expect(json.lastRequest!.method, 'POST');
      expect(
        Uri.splitQueryString(json.lastRequest!.body as String)['input'],
        'query & test',
      );
      expect(jsonText, '查询成功');
    },
  );

  test(
    'legacy scripts, disabled rules and variable hostname never send',
    () async {
      final client = _Client(const NetworkResponse(statusCode: 200, body: ''));
      final lookup = DictionaryLookup(client);
      for (final rule in const [
        DictionaryRule(name: '脚本', urlRule: '@js:result', showRule: 'text'),
        DictionaryRule(
          name: '脚本',
          urlRule: 'https://example.com/?q={{key}}',
          showRule: '@js:result',
        ),
        DictionaryRule(
          name: '变量域名',
          urlRule: 'https://{{key}}.example.com',
          showRule: 'text',
        ),
        DictionaryRule(
          name: '停用',
          urlRule: 'https://example.com/?q={{key}}',
          showRule: 'text',
          enabled: false,
        ),
      ]) {
        await expectLater(lookup.lookup(rule, 'test'), throwsFormatException);
      }
      expect(client.lastRequest, isNull);
    },
  );
}
