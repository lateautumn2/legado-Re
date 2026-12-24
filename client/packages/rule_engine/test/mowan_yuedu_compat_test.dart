import 'dart:convert';

import 'package:core_domain/core_domain.dart';
import 'package:core_network/core_network.dart';
import 'package:rule_engine/rule_engine.dart';
import 'package:test/test.dart';

class _FakeHttpClient implements HttpClientPort {
  _FakeHttpClient(this.handler);

  final NetworkResponse Function(NetworkRequest request) handler;

  @override
  Future<NetworkResponse> send(NetworkRequest request) async => handler(request);
}

void main() {
  test('Legado aggregator source patterns: cache.get null, stringified headers, pre-JS template interpolation, data:;base64 options, and JSON string init', () async {
    final source = BookSource.fromLegadoJson(<String, Object?>{
      'bookSourceName': '魔丸小说',
      'bookSourceType': 0,
      'bookSourceUrl': 'https://www.mowan.lol',
      'enabled': true,
      'enabledExplore': true,
      'jsLib': r'''
let mw = "https://www.mowan.lol";
function getCookie(k) {
  let { java, cookie } = this;
  let cookieValue = String(cookie.getCookie(mw)) || String(java.getCookie(mw));
  let parts = cookieValue.split(";");
  for (let i = 0; i < parts.length; i++) {
    let part = parts[i].trim();
    if (part.indexOf(k + "=") === 0) return part.substring(k.length + 1);
  }
  return "";
}
function Api(url, method) {
  method = method || "GET";
  let XDeviceID = this.getCookie("X-Device-ID");
  let Authorization = String(this.getCookie("Authorization")).replace("%20", " ");
  return mw + url + "," + JSON.stringify({
    method: method,
    headers: JSON.stringify({
      Authorization: Authorization,
      "X-Device-ID": XDeviceID,
      "Content-Type": "application/json",
      "User-Agent": "yuedu_app",
      Referer: mw
    })
  });
}
function show(k, v) {
  const { java, cache } = this;
  cache.put(v, k);
  java.refreshExplore();
}
function create(k, chars, defaultV, v, size) {
  return {
    title: k,
    type: "select",
    chars: chars,
    default: defaultV,
    action: `show(infoMap['${k}'],'${v}')`,
    style: { layout_flexGrow: 1, layout_flexBasisPercent: size }
  };
}
function createBubble(number, url, bubble) {
  let num = number > 99 ? "99+" : number.toString();
  let encoded = this.java.base64Encode(bubble.replace("$num", num));
  return `<img src="data:image/svg+xml;base64,${encoded},{"click":"showPara('${mw + url}' )","style":"text"}">`;
}
function createChapter(url, svg) {
  let encoded = this.java.base64Encode(svg);
  return `<img src="data:image/svg+xml;base64,${encoded},{"click":"showChapter('${mw + url}' )","style":"FULL"}">`;
}
function createHot(hot) {
  if (!hot) return '';
  let svg = `<svg xmlns="http://www.w3.org/2000/svg"><text>神评论</text><text>${hot.text}</text></svg>`;
  let encoded = this.java.base64Encode(svg);
  return `<img src="data:image/svg+xml;base64,${encoded},{"click":"showPara('${mw + hot.comment_url}' )","style":"FULL"}">`;
}
function Content(res) {
  let contents = [];
  let text = res.data.paragraphs;
  let bubble = res.data.comment.enabled ? res.data.comment.bubble.svg : "";
  for (let i = 0; i < text.length; i++) {
    let item = text[i];
    let hot = (item.hot_comments && item.hot_comments[0]) || '';
    if (item.comment_count > 0 && bubble) {
      contents.push('<p>' + item.text + this.createBubble(item.comment_count, item.comment_url, bubble) + '</p>' + this.createHot(hot));
    } else {
      contents.push(item.text);
    }
  }
  let out = contents.join("\n");
  if (res.data.comment.chapter_enabled) {
    out += '\n' + this.createChapter(res.data.comment.chapter_card.url, res.data.comment.chapter_card.svg);
  }
  return out;
}
''',
      'exploreUrl': r'''<js>
function styles(so) {
  var dateT = 'today_discover_tabs';
  var res = null;
  var cacheData = cache.get(dateT) + "1";
  if (cacheData) {
    try { res = JSON.parse(cacheData); } catch (e) { res = null; }
  }
  if (!res) {
    res = JSON.parse(java.ajax(Api('/api/discover/tabs')));
    if (res && res.code == 0) cache.put(dateT, JSON.stringify(res));
  }
  if (!res || res.code != 0 || !res.data || !res.data.sources) {
    return [{ title: '请先登陆，登陆后刷新发现页即可', url: '' }];
  }
  var sourceItem = res.data.sources.find(function(x) { return x && x.name == so; });
  return sourceItem.tabs.map(function(t) {
    return {
      title: t.title,
      url: Api('/api/discover/content?source=' + encodeURIComponent(sourceItem.source) + '&tab=' + encodeURIComponent(t.key) + '&page={{page}}')
    };
  });
}
var so = cache.get('sources') || '番茄小说';
JSON.stringify([create("请选择平台", ["番茄小说", "七猫小说"], so, "sources", 1)].concat(styles(so)));
</js>''',
      'searchUrl': r"<js>Api('/api/search?keyword={{key}}&page={{page}}&page_size=20')</js>",
      'ruleSearch': <String, Object?>{
        'bookList': r'$.data.items',
        'name': 'name',
        'author': 'author',
        'lastChapter': r'源站：{{$.source}}',
        'bookUrl': r'''/api/book/detail?source={{$.source}}&book_id={{$.id}}
<js>
`data:;base64,${java.base64Encode(result)},{"type":"mw"}`
</js>''',
      },
      'ruleBookInfo': <String, Object?>{
        'init': '<js>\nlet url = java.hexDecodeToString(result);\njava.ajax(Api(url));\n</js>',
        'name': r'$.data.name',
        'author': r'$.data.author',
        'intro': r'''<js>
result = JSON.parse(result);
`源站：${result.data.source}\n${result.data.description}`
</js>''',
        'tocUrl': r'''/api/book/chapters?source={{$.data.source}}&book_id={{$.data.id}}&type={{$.data.type}}
<js>
`data:;base64,${java.base64Encode(result)},{"type":"mw"}`
</js>''',
      },
      'ruleToc': <String, Object?>{
        'chapterList': r'''<js>
let url = java.hexDecodeToString(result);
let sourceType = url.match(/type=([^&]+)/)[1];
java.put("sourceType", sourceType);
java.ajax(Api(url));
</js>
$.data.chapters''',
        'chapterName': r'$.name',
        'chapterUrl': r'''/api/chapter/content?source={{$.source}}&chapter_id={{$.id}}&type={{java.get('sourceType')}}
<js>
`data:;base64,${java.base64Encode(result)},{"type":"mw"}`
</js>''',
      },
      'ruleContent': <String, Object?>{
        'content': r'''<js>
let url = java.hexDecodeToString(result);
result = JSON.parse(java.ajax(Api(url)));
let content;
let sourceType = url.match(/type=([^&]+)/)[1];
if (result.code != 0) {
  content = result.message;
} else if (sourceType && sourceType == "novel") {
  content = Content(result)
} else {
  content = result.data.content;
}
</js>''',
      },
    });

    final cookieStore = InMemoryCookieStore();
    await cookieStore.saveCookies(
      Uri.parse('https://www.mowan.lol'),
      const {
        'X-Device-ID': 'dev-123',
        'Authorization': 'Bearer%20tok-abc',
      },
    );

    final httpClient = _FakeHttpClient((req) {
      expect(req.headers['Authorization'], 'Bearer tok-abc');
      expect(req.headers['X-Device-ID'], 'dev-123');
      expect(req.headers['User-Agent'], 'yuedu_app');
      expect(req.headers['Referer'], 'https://www.mowan.lol');

      final uri = Uri.parse(req.url);
      switch (uri.path) {
        case '/api/discover/tabs':
          return NetworkResponse(
            statusCode: 200,
            finalUrl: req.url,
            body: jsonEncode({
              'code': 0,
              'data': {
                'sources': [
                  {
                    'source': 'fanqie',
                    'name': '番茄小说',
                    'tabs': [
                      {'key': 'rank_hot', 'title': '热榜'},
                    ],
                  },
                  {
                    'source': 'qimao',
                    'name': '七猫小说',
                    'tabs': [
                      {'key': 'qimao_hot', 'title': '七猫热榜'},
                    ],
                  },
                ],
              },
            }),
          );
        case '/api/search':
          return NetworkResponse(
            statusCode: 200,
            finalUrl: req.url,
            body: jsonEncode({
              'code': 0,
              'data': {
                'items': [
                  {'name': '同名测试书', 'author': '作者A', 'id': 'fq-1', 'source': 'fanqie'},
                  {'name': '同名测试书', 'author': '作者A', 'id': 'qm-2', 'source': 'qimao'},
                ],
              },
            }),
          );
        case '/api/book/detail':
          return NetworkResponse(
            statusCode: 200,
            finalUrl: req.url,
            body: jsonEncode({
              'code': 0,
              'data': {
                'id': uri.queryParameters['book_id'],
                'source': uri.queryParameters['source'],
                'type': 'novel',
                'name': '同名测试书',
                'author': '作者A',
                'description': '详细简介内容',
              },
            }),
          );
        case '/api/book/chapters':
          return NetworkResponse(
            statusCode: 200,
            finalUrl: req.url,
            body: jsonEncode({
              'code': 0,
              'data': {
                'chapters': [
                  {'id': 'ch-1', 'source': uri.queryParameters['source'], 'name': '第1章 开端'},
                ],
              },
            }),
          );
        case '/api/chapter/content':
          return NetworkResponse(
            statusCode: 200,
            finalUrl: req.url,
            body: jsonEncode({
              'code': 0,
              'data': {
                'paragraphs': [
                  {
                    'text': '第一段正文。',
                    'comment_count': 12,
                    'comment_url': '/api/comment/para?p=1',
                    'hot_comments': [
                      {'text': '这条神评论真的很有趣啊', 'comment_url': '/api/comment/para?p=1'},
                    ],
                  },
                  {'text': '第二段正文。', 'comment_count': 0},
                ],
                'comment': {
                  'enabled': true,
                  'bubble': {'svg': '<svg xmlns="http://www.w3.org/2000/svg"><text>\$num</text></svg>'},
                  'chapter_enabled': true,
                  'chapter_card': {
                    'url': '/api/comment/chapter?c=1',
                    'svg': '<svg xmlns="http://www.w3.org/2000/svg"><text>本章说</text></svg>',
                  },
                },
              },
            }),
          );
        default:
          return NetworkResponse(statusCode: 404, finalUrl: req.url, body: '{}');
      }
    });

    final executor = LocalRuleExecutor(
      httpClient: httpClient,
      cookieStore: cookieStore,
    );

    final fanqieKinds = await executor.resolveExploreKinds(source);
    expect(fanqieKinds.any((k) => k.isSelectControl && k.title == '请选择平台'), isTrue);
    expect(fanqieKinds.any((k) => k.title == '热榜' && (k.url ?? '').contains('source=fanqie')), isTrue);
    expect(fanqieKinds.any((k) => k.title.contains('请先登陆')), isFalse);

    final selectKind = fanqieKinds.firstWhere((k) => k.isSelectControl);
    final switchRes = await executor.executeExploreAction(
      source,
      selectKind,
      formValues: const {'请选择平台': '七猫小说'},
    );
    expect(switchRes.refreshExplore, isTrue);
    final qimaoKinds = await executor.resolveExploreKinds(source);
    expect(qimaoKinds.any((k) => k.title == '七猫热榜' && (k.url ?? '').contains('source=qimao')), isTrue);

    final searchItems = await executor.search(source, '测试');
    expect(searchItems, hasLength(2));
    expect(searchItems[0].latestChapter, '源站：fanqie');
    expect(searchItems[1].latestChapter, '源站：qimao');
    expect(searchItems[0].bookUrl, isNot(equals(searchItems[1].bookUrl)));
    expect(searchItems[0].bookUrl.endsWith(',{"type":"mw"}'), isTrue);

    final book = await executor.getBookInfo(source, searchItems[0].bookUrl);
    expect(book.title, '同名测试书');
    expect(book.author, '作者A');
    expect(book.intro, contains('源站：fanqie'));
    expect(book.intro, contains('详细简介内容'));

    final chapters = await executor.getChapterList(source, book);
    expect(chapters, hasLength(1));
    final decodedChapterPath = utf8.decode(base64Decode(chapters[0].url.split(',')[1]));
    expect(decodedChapterPath, contains('type=novel'));

    final content = await executor.getContent(source, book, chapters[0]);
    final extracted = ParagraphCommentMarker.extractMarkers(content);
    expect(extracted.text, contains('第一段正文。'));
    expect(extracted.text, contains('第二段正文。'));
    expect(extracted.markers.map((m) => m.label), containsAll(['12', '神评论', '本章说']));
  });
}
