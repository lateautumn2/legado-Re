import 'package:core_domain/core_domain.dart';
import 'package:core_network/core_network.dart';
import 'package:rule_engine/src/rule_analyzer.dart';

/// Executes data-only dictionary rules; remote HTML is never rendered as HTML.
class DictionaryLookup {
  const DictionaryLookup(this._client);

  final HttpClientPort _client;

  Future<String> lookup(DictionaryRule rule, String word) async {
    if (!rule.enabled || !rule.isSupported || rule.showRule.isEmpty) {
      throw const FormatException('此字典不支持应用内释义');
    }
    const timeout = Duration(seconds: 12);
    final spec = LegadoRuleAnalyzer.parseRequestUrl(
      rule.urlRule,
      baseUrl: '',
      keyword: word,
    );
    final uri = Uri.tryParse(spec.url);
    if (uri == null ||
        !DictionaryRule.isWebUrl(uri) ||
        spec.useWebView ||
        (spec.method != 'GET' && spec.method != 'POST')) {
      throw const FormatException('只支持 HTTP(S) GET 或 POST 字典规则');
    }
    var currentUri = uri;
    NetworkResponse? response;
    for (var hops = 0; hops < 4; hops++) {
      final res = await _client
          .send(
            NetworkRequest(
              url: currentUri.toString(),
              method: hops == 0 ? spec.method : 'GET',
              body: hops == 0 ? spec.body : null,
              headers: spec.headers,
              charset: spec.charset,
              followRedirects: false,
              timeout: timeout,
            ),
          )
          .timeout(timeout);
      if (res.statusCode >= 300 && res.statusCode < 400) {
        final location = res.headers['location']?.trim() ?? '';
        final next = location.isEmpty ? null : currentUri.resolve(location);
        if (next == null || !DictionaryRule.isWebUrl(next)) {
          throw const FormatException('字典站点重定向地址无效');
        }
        currentUri = next;
        continue;
      }
      response = res;
      break;
    }
    if (response == null) {
      throw const FormatException('字典站点重定向次数过多');
    }
    if (response.statusCode == 404) return '';
    if (!response.isSuccessful) {
      throw const FormatException('字典站点未返回释义');
    }
    if (response.body.length > 1024 * 1024) {
      throw const FormatException('字典响应过大');
    }
    final value = LegadoRuleAnalyzer.selectString(response.body, rule.showRule);
    final plain = LegadoRuleAnalyzer.cleanContentHtml(value);
    if (plain.runes.length > 16000) {
      return String.fromCharCodes(plain.runes.take(16000));
    }
    return plain;
  }
}
