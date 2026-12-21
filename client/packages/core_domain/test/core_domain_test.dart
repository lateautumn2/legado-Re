import 'dart:convert';

import 'package:core_domain/core_domain.dart';
import 'package:test/test.dart';

void main() {
  group('core_domain settings & models', () {
    test('AppSettings defaults match streamlined configuration design', () {
      const settings = AppSettings();
      expect(settings.themePreset, ThemePreset.paperLight);
      expect(settings.accentPreset, AccentPreset.pureWhite);
      expect(settings.bookshelfLayout, BookshelfLayout.grid);
      expect(settings.preloadChapterCount, 3);
      expect(settings.enableReplaceRules, isTrue);
      expect(settings.autoChangeSource, isTrue);
      expect(settings.remoteParserEndpoint, isEmpty);
      expect(settings.reader.fontSize, 18.0);
      expect(settings.reader.pageTurnMode, PageTurnMode.simulation);
      expect(settings.reader.style, ReaderStyle.realistic);
      expect(settings.reader.showPageDividers, isFalse);
      expect(ReaderSettings.fromJson(const {}), settings.reader);
    });

    test('saved reader preferences override new layout defaults', () {
      final saved = ReaderSettings.fromJson(const {
        'pageTurnMode': 'cover',
        'style': 'paper',
        'showPageDividers': true,
      });
      expect(saved.pageTurnMode, PageTurnMode.cover);
      expect(saved.style, ReaderStyle.paper);
      expect(saved.showPageDividers, isTrue);
    });

    test('ReaderSettings copyWith updates targeted fields only', () {
      const base = ReaderSettings();
      final updated = base.copyWith(
        fontSize: 22.0,
        pageTurnMode: PageTurnMode.scroll,
        traditionalChinese: true,
      );

      expect(updated.fontSize, 22.0);
      expect(updated.pageTurnMode, PageTurnMode.scroll);
      expect(updated.traditionalChinese, isTrue);
      expect(updated.lineHeight, base.lineHeight);
      expect(updated.horizontalPadding, base.horizontalPadding);
    });

    test('AppSettings copyWith updates nested reader and theme cleanly', () {
      const base = AppSettings();
      final updated = base.copyWith(
        themePreset: ThemePreset.inkDark,
        accentPreset: AccentPreset.terracotta,
        remoteParserEndpoint: 'https://parser.example.com',
        reader: base.reader.copyWith(lineHeight: 1.8),
      );

      expect(updated.themePreset, ThemePreset.inkDark);
      expect(updated.accentPreset, AccentPreset.terracotta);
      expect(updated.remoteParserEndpoint, 'https://parser.example.com');
      expect(updated.reader.lineHeight, 1.8);
      expect(updated.preloadChapterCount, 3);
    });

    test('AppSettings and ReaderSettings JSON round-trip with safe fallback',
        () {
      expect(
        PageTurnMode.values,
        containsAll(<PageTurnMode>[
          PageTurnMode.simulation,
          PageTurnMode.cover,
          PageTurnMode.slide,
          PageTurnMode.scroll,
          PageTurnMode.none,
        ]),
      );

      const original = AppSettings(
        themePreset: ThemePreset.warmPaper,
        accentPreset: AccentPreset.indigoInk,
        bookshelfLayout: BookshelfLayout.list,
        preloadChapterCount: 5,
        enableReplaceRules: false,
        autoChangeSource: false,
        remoteParserEndpoint: 'https://proxy.local',
        webDavUrl: 'https://dav.local',
        aiModel: 'claude-sonnet',
        reader: ReaderSettings(
          fontSize: 21.5,
          lineHeight: 1.75,
          paragraphSpacing: 16.0,
          horizontalPadding: 28.0,
          pageTurnMode: PageTurnMode.simulation,
          traditionalChinese: true,
          twoColumnOnWideScreen: false,
          hideStatusBar: true,
          keepScreenOn: true,
          showProgress: false,
          titleAlignment: ReaderTitleAlignment.center,
          volumeKeyPageTurn: true,
          autoTurnSeconds: 8,
          menuSliderMode: ReaderMenuSliderMode.page,
        ),
      );

      final roundTripped = AppSettings.fromJson(original.toJson());
      expect(roundTripped, original);

      // Legacy ReaderSettings JSON missing all new redesign fields & unknown enum values
      final fallback = AppSettings.fromJson(const <String, Object?>{
        'themePreset': 'unknown_preset',
        'reader': <String, Object?>{
          'fontSize': 19,
          'pageTurnMode': 'legacy_simulation',
          'titleAlignment': 'unknown_align',
          'menuSliderMode': 'unknown_slider',
          'hideStatusBar': 'invalid_type',
          'autoTurnSeconds': -3,
        },
      });
      expect(fallback.themePreset, ThemePreset.paperLight);
      expect(fallback.reader.fontSize, 19.0);
      expect(fallback.reader.pageTurnMode, PageTurnMode.simulation);
      expect(fallback.reader.hideStatusBar, isFalse);
      expect(fallback.reader.keepScreenOn, isFalse);
      expect(fallback.reader.showProgress, isTrue);
      expect(fallback.reader.titleAlignment, ReaderTitleAlignment.left);
      expect(fallback.reader.volumeKeyPageTurn, isFalse);
      expect(fallback.reader.autoTurnSeconds, 5);
      expect(fallback.reader.menuSliderMode, ReaderMenuSliderMode.chapter);
      expect(fallback.tts, const TtsSettings());
      expect(TtsSettings.fromJson({}).autoPageTurn, isTrue);
      final manual = fallback.tts.copyWith(autoPageTurn: false);
      expect(manual, isNot(fallback.tts));
      expect(TtsSettings.fromJson(manual.toJson()).autoPageTurn, isFalse);

      const ttsCustom = TtsSettings(
        engine: TtsEngineType.mimo,
        speechRate: 1.4,
        systemVoiceName: 'zh-cn-x-ccd-local',
        systemPitch: 1.15,
        readAloudMode: ReadAloudMode.openAiSpeech,
        edgeVoice: 'zh-CN-YunxiNeural',
        openAiBaseUrl: 'http://192.168.1.10:8880/v1',
        openAiModel: 'kokoro',
        openAiVoice: 'zf_xiaoxiao',
        mimoApiKey: 'sk-mimo-test',
        mimoModel: 'mimo-v2.5-tts',
        mimoVoice: '冰糖',
        mimoAudioFormat: 'wav',
        activeProfileId: 'mimo_冰糖',
        profilesCustomized: true,
        profiles: <TtsProfile>[
          TtsProfile(
            id: 'mimo_冰糖',
            name: 'MiMo-冰糖',
            engine: TtsEngineType.mimo,
            voice: '冰糖',
            apiKey: 'sk-mimo-test',
          ),
        ],
      );
      final ttsRoundTrip = AppSettings.fromJson(
        const AppSettings(tts: ttsCustom).toJson(),
      );
      expect(ttsRoundTrip.tts, ttsCustom);
      final applied = ttsCustom.applyProfile(
        const TtsProfile(
          id: 'edge_zh-CN-YunxiNeural',
          name: '大声朗读-云希(男声)',
          engine: TtsEngineType.readAloud,
          readAloudMode: ReadAloudMode.edgeWebSocket,
          voice: 'zh-CN-YunxiNeural',
        ),
      );
      expect(applied.engine, TtsEngineType.readAloud);
      expect(applied.edgeVoice, 'zh-CN-YunxiNeural');
      expect(applied.activeProfileId, 'edge_zh-CN-YunxiNeural');

      final importedRules = TtsProfile.parseLegadoHttpTtsJson('''
[
  {
    "id": 9527,
    "name": "Azure晓晓-在线规则",
    "url": "https://tts.example.com/speak,{\\"method\\":\\"POST\\",\\"body\\":\\"t={{java.encodeURI(speakText)}}&r={{speakSpeed}}\\"}",
    "header": "{\\"User-Agent\\":\\"Legado\\"}",
    "contentType": "audio/mpeg",
    "concurrentRate": "2"
  }
]
''');
      expect(importedRules, hasLength(1));
      expect(importedRules.first.name, 'Azure晓晓-在线规则');
      expect(importedRules.first.engine, TtsEngineType.readAloud);
      expect(importedRules.first.readAloudMode, ReadAloudMode.httpTemplate);
      expect(importedRules.first.contentType, 'audio/mpeg');
      expect(importedRules.first.concurrentRate, '2');
      expect(importedRules.first.headersJson, '{"User-Agent":"Legado"}');
    });

    test('ReadingHighlight serializes, clamps colorIndex, and copies safely',
        () {
      const hl = ReadingHighlight(
        id: 'hl-1',
        bookId: 'book-1',
        chapterIndex: 3,
        chapterTitle: '第 4 章 风起',
        startOffset: 12,
        endOffset: 34,
        selectedText: '天地玄黄，宇宙洪荒。',
        note: '重要伏笔',
        colorIndex: 2,
        createdAtEpochMs: 1000,
        updatedAtEpochMs: 2000,
      );
      expect(hl.hasNote, isTrue);
      final roundTrip = ReadingHighlight.fromJson(hl.toJson());
      expect(roundTrip, hl);

      final clamped = hl.copyWith(colorIndex: 99, note: '   ');
      expect(clamped.colorIndex, 3);
      expect(clamped.hasNote, isFalse);
      expect(
        ReadingHighlight.fromJson(const <String, Object?>{
          'id': 'hl-2',
          'colorIndex': -5,
        }).colorIndex,
        0,
      );
    });

    test('Book and BookSource copyWith preserve defaults and local fields', () {
      const book = Book(
        id: 'b1',
        title: '测试书目',
        author: '作者',
        mediaType: BookMediaType.epub,
        filePath: '/books/b1.epub',
        wordCount: 12000,
      );
      final readBook = book.copyWith(
        progress: 0.45,
        currentChapterIndex: 12,
        currentPageIndex: 3,
      );
      expect(readBook.progress, 0.45);
      expect(readBook.currentChapterIndex, 12);
      expect(readBook.currentPageIndex, 3);
      expect(readBook.filePath, '/books/b1.epub');
      expect(readBook.charset, 'utf-8');
      expect(readBook.wordCount, 12000);

      const source = BookSource(
        url: 'https://source.example.com',
        name: '示例书源',
      );
      expect(
        source.executionPolicy,
        SourceExecutionPolicy.preferLocalFallbackRemote,
      );
      expect(source.copyWith(enabled: false).enabled, isFalse);
    });

    test('BookSource parses Legado JSON single object, array, and JS policy',
        () {
      const jsonArray = '''
[
  {
    "bookSourceUrl": "https://html.example.com",
    "bookSourceName": "纯规则站点",
    "bookSourceGroup": "小说",
    "bookSourceType": 0,
    "searchUrl": "/search?q={{key}}&page={{page}}",
    "ruleSearch": {
      "bookList": ".book-item",
      "name": "a.title@text",
      "bookUrl": "a.title@href"
    },
    "ruleToc": "{\\"chapterList\\":\\"#toc li a\\",\\"chapterName\\":\\"text\\",\\"chapterUrl\\":\\"href\\"}",
    "ruleContent": {
      "content": "#content@html"
    }
  },
  {
    "bookSourceUrl": "https://js.example.com",
    "bookSourceName": "脚本站点",
    "bookSourceType": 2,
    "searchUrl": "https://js.example.com/api@js:result",
    "ruleContent": {
      "content": "<js>result</js>"
    }
  }
]
''';

      final sources = BookSource.parseListFromJson(jsonArray);
      expect(sources, hasLength(2));

      final htmlSource = sources[0];
      expect(htmlSource.name, '纯规则站点');
      expect(htmlSource.type, BookSourceType.text);
      expect(htmlSource.executionPolicy, SourceExecutionPolicy.localOnly);
      expect(htmlSource.ruleSearch?.bookList, '.book-item');
      expect(htmlSource.ruleToc?.chapterList, '#toc li a');
      expect(htmlSource.ruleContent?.content, '#content@html');
      expect(htmlSource.rawJson, isNotEmpty);

      final jsSource = sources[1];
      expect(jsSource.type, BookSourceType.manga);
      expect(
        jsSource.executionPolicy,
        SourceExecutionPolicy.preferLocalFallbackRemote,
      );
    });

    test('BookSource handles UTF-8 BOM, Map header, int bools and string numerics',
        () {
      const jsonWithBom = '\uFEFF'
          '[{"bookSourceUrl":"https://bom.example.com","bookSourceName":"BOM站点",'
          '"bookSourceType":"2","enabled":0,"enabledExplore":"false","weight":"42",'
          '"header":{"User-Agent":"Legado/3.0","Referer":"https://bom.example.com"}}'
          ',{"bookSourceUrl":"https://audio.example.com","bookSourceName":"听书站点",'
          '"bookSourceType":"audio","enabled":1,"enabledExplore":"1"}]';

      final sources = BookSource.parseListFromJson(jsonWithBom);
      expect(sources, hasLength(2));

      expect(sources[0].type, BookSourceType.manga);
      expect(sources[0].enabled, isFalse);
      expect(sources[0].enabledExplore, isFalse);
      expect(sources[0].weight, 42);
      expect(sources[0].header, contains('Legado/3.0'));
      expect(sources[0].header, contains('Referer'));

      expect(sources[1].type, BookSourceType.audio);
      expect(sources[1].enabled, isTrue);
      expect(sources[1].enabledExplore, isTrue);
    });

    test('BookSource.parseExploreKinds, ruleExplore, Book & AppSettings extended fields',
        () {
      final lineKinds = BookSource.parseExploreKinds(
        '排行榜::\n玄幻::/rank/xuanhuan&&都市::/rank/dushi\n',
      );
      expect(lineKinds, hasLength(3));
      expect(lineKinds[0].title, '排行榜');
      expect(lineKinds[0].hasUrl, isFalse);
      expect(lineKinds[1].title, '玄幻');
      expect(lineKinds[1].url, '/rank/xuanhuan');

      final jsonKinds = BookSource.parseExploreKinds(
        '[{"title":"热门","url":"/hot"},{"title":"完本"}]',
      );
      expect(jsonKinds, hasLength(2));
      expect(jsonKinds[0].hasUrl, isTrue);
      expect(jsonKinds[1].hasUrl, isFalse);

      final sources = BookSource.parseListFromJson('''
        {
          "bookSourceUrl": "https://explore.example.com",
          "bookSourceName": "发现测试源",
          "exploreUrl": "@js:eval()",
          "ruleExplore": {
            "bookList": ".item",
            "name": "a@text",
            "bookUrl": "a@href",
            "kind": ".tag@text"
          }
        }
      ''');
      expect(sources.single.hasExplore, isTrue);
      expect(sources.single.hasJsExplore, isTrue);
      expect(sources.single.ruleExplore?.kind, '.tag@text');
      expect(BookSource.parseExploreKinds(sources.single.exploreUrl), isEmpty);

      const extendedSettings = AppSettings(
        bookshelfSort: BookshelfSort.titleAsc,
        bookshelfGridColumns: 4,
        aiAssistantEnabled: false,
        aiBaseUrl: 'https://api.example.com/v1',
        aiApiKey: 'sk-test',
        webDavUrl: 'https://dav.example.com/legado',
        webDavAccount: 'alice',
        webDavPassword: 'secret',
        mcpServers: <AiMcpServerConfig>[
          AiMcpServerConfig(
            id: 'mcp-1',
            name: '本地检索服务',
            endpoint: 'https://mcp.example.com/mcp',
            authHeader: 'Bearer token-123',
          ),
        ],
        dailyReadGoalMinutes: 45,
      );
      expect(
        AppSettings.fromJson(extendedSettings.toJson()),
        extendedSettings,
      );

      const roundTripSource = BookSource(
        url: 'https://edit.example.com',
        name: '编辑导出源',
        group: '测试',
        jsLib: 'function helper() { return "ok"; }',
        loginUrl: 'https://edit.example.com/login',
        loginUi: '[{"name":"账号","type":"text"},{"name":"登录","type":"button","action":"doLogin()"}]',
        variable: '{"token":"abc"}',
        searchUrl: '/s?q={{key}}',
        exploreUrl: '热榜::/hot',
        ruleSearch: BookSearchRule(
          bookList: '.book',
          name: 'h3@text',
          bookUrl: 'a@href',
        ),
      );
      final uiItems = BookSource.parseLoginUi(roundTripSource.loginUi);
      expect(uiItems, hasLength(2));
      expect(uiItems[0].name, '账号');
      expect(uiItems[0].type, 'text');
      expect(uiItems[1].action, 'doLogin()');

      final exported = roundTripSource.toLegadoJson();
      expect(exported['jsLib'], 'function helper() { return "ok"; }');
      expect(exported['loginUrl'], 'https://edit.example.com/login');
      expect(exported.containsKey('variable'), isFalse);
      final reparsed = BookSource.fromLegadoJson(exported);
      expect(reparsed.name, '编辑导出源');
      expect(reparsed.jsLib, roundTripSource.jsLib);
      expect(reparsed.loginUi, roundTripSource.loginUi);
      expect(reparsed.variable, '');
    });

    test('BookSource parses QYSG HTML sources & round-trips through JSON', () {
      const qysgNovelHtml = '''
<!DOCTYPE html>
<html lang="en">
<head><meta charset="UTF-8"><title>秋风书屋</title></head>
<body></body>
<script>
  var baseurl = "https://www.qiufengshuwu.com";
  async function search(key, page) { return "[]"; }
  async function getfinds() { return JSON.stringify([{title:"热门",url:"/hot",type:0}]); }
  async function find(url, page) { return "[]"; }
</script>
</html>
''';
      final parsedList = BookSource.parseSources(qysgNovelHtml);
      expect(parsedList, hasLength(1));
      final qysg = parsedList.first;
      expect(qysg.isQysg, isTrue);
      expect(qysg.name, '秋风书屋');
      expect(qysg.url, 'https://www.qiufengshuwu.com');
      expect(qysg.type, BookSourceType.text);
      expect(qysg.hasExplore, isTrue);
      expect(qysg.qysgHtml, qysgNovelHtml.trim());

      final roundTripped = BookSource.fromLegadoJson(qysg.toLegadoJson());
      expect(roundTripped.isQysg, isTrue);
      expect(roundTripped.qysgHtml, qysgNovelHtml.trim());
      expect(roundTripped.searchUrl, 'qysg://search');
      expect(roundTripped.exploreUrl, 'qysg://explore');

      const qysgAudioHtml = '''
<!DOCTYPE html>
<html>
<head><title>海洋听书</title></head>
<script>
  async function search(key, page) { return "[]"; }
  async function getttsurl(t, r) { return "{}"; }
</script>
</html>
''';
      final audio = BookSource.parseSources(
        qysgAudioHtml,
        sourceUrlHint: 'https://example.com/hy.html',
      ).single;
      expect(audio.isQysg, isTrue);
      expect(audio.type, BookSourceType.audio);
      expect(audio.url, 'https://example.com/hy.html');
    });

    test('exploreUrl brace-aware &&, interactive controls, loginUi, and non-async QYSG parsing', () {
      // Brace-aware && inside JSON option + plain single URL
      const mixedExplore = '热榜::/hot,{"headers":{"X-A":"1&&2"}}&&完结::/fin';
      final kinds = BookSource.parseExploreKinds(mixedExplore);
      expect(kinds, hasLength(2));
      expect(kinds[0].title, '热榜');
      expect(kinds[0].url, '/hot,{"headers":{"X-A":"1&&2"}}');
      expect(kinds[1].title, '完结');
      expect(kinds[1].url, '/fin');

      final singlePlain = BookSource.parseExploreKinds('https://plain.test/top');
      expect(singlePlain, hasLength(1));
      expect(singlePlain.single.url, 'https://plain.test/top');

      // JSON explore with interactive button & flex styles
      final jsonExplore = jsonEncode(<Map<String, Object?>>[
        <String, Object?>{
          'title': '签到',
          'type': 'button',
          'action': 'signIn()',
          'style': <String, Object?>{'layout_flexBasisPercent': 0.5},
        },
        <String, Object?>{
          'title': '网页专区',
          'url': 'https://vip.example.com',
          'type': 1,
        },
        <String, Object?>{
          'title': '推荐榜单',
          'url': '/rank,{"webView":true}',
        },
      ]);
      final jsonKinds = BookSource.parseExploreKinds(jsonExplore);
      expect(jsonKinds, hasLength(3));
      expect(jsonKinds[0].isInteractiveControl, isTrue);
      expect(jsonKinds[0].flexBasisPercent, closeTo(0.5, 0.001));
      expect(jsonKinds[1].isWebView, isTrue);
      expect(jsonKinds[2].isContentCategory, isTrue);

      // parseLoginUi extended controls
      final loginUi = BookSource.parseLoginUi(
        jsonEncode(<Map<String, Object?>>[
          <String, Object?>{
            'name': '线路',
            'type': 'select',
            'chars': <String>['主线', '备用'],
            'default': '备用',
          },
          <String, Object?>{
            'name': '开启无图',
            'type': 'toggle',
            'chars': <String>['开', '关'],
          },
          <String, Object?>{
            'name': '打开网页登录',
            'type': 'button',
            'action': 'https://example.com/login',
          },
        ]),
      );
      expect(loginUi, hasLength(3));
      expect(loginUi[0].chars, <String>['主线', '备用']);
      expect(loginUi[0].defaultValue, '备用');
      expect(loginUi[1].type, 'toggle');
      expect(loginUi[2].action, 'https://example.com/login');

      // Non-async QYSG HTML + case-insensitive tags + getloginurl
      const syncQysgHtml = '''
<!DOCTYPE html>
<HTML><HEAD><TITLE>同步轻悦站</TITLE></HEAD>
<SCRIPT>
  function search(key, page) { return "[]"; }
  function getfinds() { return "[]"; }
  function find(url, page) { return "[]"; }
  function getloginurl() { return "https://sync.qysg.test/login"; }
</SCRIPT>
</HTML>
''';
      expect(BookSource.looksLikeQysgHtml(syncQysgHtml), isTrue);
      final parsedSync = BookSource.parseSources(
        syncQysgHtml,
        sourceUrlHint: 'file:///storage/emulated/0/src.html',
      ).single;
      expect(parsedSync.isQysg, isTrue);
      expect(parsedSync.name, '同步轻悦站');
      expect(parsedSync.url, isNot(startsWith('file://')));
      expect(parsedSync.hasWebLoginUrl, isFalse);
      expect(parsedSync.hasJsLoginUi, isFalse);
    });

    test('parses QYSG JSON-wrapped html sources and classifies real ExploreKind variants', () {
      final qysgWrappedJson = jsonEncode(<Map<String, Object?>>[
        <String, Object?>{
          'bookSourceName': '速读谷',
          'bookSourceUrl': 'https://www.sudugu520.com/',
          'html':
              '<!DOCTYPE html><html><head><title>速读谷</title></head><script>function getfinds(){return "[]";} function find(u,p){return "[]";} function search(k,p){return "[]";}</script></html>',
        },
      ]);
      final sources = BookSource.parseSources(qysgWrappedJson);
      expect(sources, hasLength(1));
      expect(sources.single.isQysg, isTrue);
      expect(sources.single.name, '速读谷');
      expect(sources.single.url, 'https://www.sudugu520.com/');
      expect(sources.single.qysgHtml, contains('function getfinds'));

      final kinds = BookSource.parseExploreKinds(
        jsonEncode(<Map<String, Object?>>[
          <String, Object?>{'title': '玄幻奇幻', 'url': '', 'type': 1},
          <String, Object?>{
            'title': '永久发布页',
            'url': 'https://vip.example.com',
            'type': 1,
          },
          <String, Object?>{
            'title': '线路',
            'url': 'v1',
            'type': 2,
            'chars': <String>['v1', 'v2'],
            'default': 'v1',
          },
          <String, Object?>{
            'title': '更新配置',
            'url': '{{java.toast("updated")}}',
          },
          <String, Object?>{
            'title': '书源设置',
            'url': '',
            'type': 4,
            'action': 'openSettings()',
          },
          <String, Object?>{'title': '--', 'url': ''},
        ]),
      );

      expect(kinds, hasLength(6));
      // type: 1 with empty url is a section header, never a WebView button.
      expect(kinds[0].isWebView, isFalse);
      expect(kinds[0].isInteractiveControl, isFalse);
      expect(kinds[0].isSectionHeader, isTrue);
      // type: 1 with non-empty url is a WebView button.
      expect(kinds[1].isWebView, isTrue);
      expect(kinds[1].isInteractiveControl, isTrue);
      // type: 2 select control.
      expect(kinds[2].isSelectControl, isTrue);
      expect(kinds[2].chars, <String>['v1', 'v2']);
      expect(kinds[2].defaultValue, 'v1');
      // Pure {{...}} JS URL becomes action button instead of content tab.
      expect(kinds[3].isPureJsUrl, isTrue);
      expect(kinds[3].isActionButton, isTrue);
      expect(kinds[3].isContentCategory, isFalse);
      // type: 4 button.
      expect(kinds[4].isActionButton, isTrue);
      // Pure punctuation spacer.
      expect(kinds[5].isSpacer, isTrue);
      expect(kinds[5].isSectionHeader, isFalse);
    });

    test('parses QYSG sources with dynamic JS headers and login arrays cleanly', () {
      const qysgDynamicHtml = '''
<!DOCTYPE html>
<html>
<head><title>动态头测试源</title></head>
<script>
  var baseurl = "https://dynamic.qysg.test";
  var header = {
    "User-Agent": "TestAgent",
    "Referer": baseurl,
  };
  async function search(key, page) {
    return JSON.stringify([{ name: "结果", author: "作者", bookUrl: baseurl + "/b/1" }]);
  }
  async function getfinds() { return JSON.stringify([{ title: "推荐", url: baseurl + "/top" }]); }
  async function find(url, page) { return "[]"; }
  async function info(bookurl) { var book = { name: "结果", type: 1 }; return JSON.stringify(book); }
  async function chapter(tocUrl, bookurl) { return JSON.stringify([{ name: "第一章", chapterId: "1" }]); }
  async function content(url, bookurl) { return "正文内容"; }
  async function getloginurl() { return [baseurl + "/login"]; }
</script>
</html>
''';
      final wrapped = jsonEncode(<Map<String, Object?>>[
        <String, Object?>{
          'bookSourceName': '动态头测试源',
          'bookSourceUrl': 'https://dynamic.qysg.test/',
          'html': qysgDynamicHtml,
        },
      ]);

      final parsed = BookSource.parseSources(wrapped).single;
      expect(parsed.isQysg, isTrue);
      expect(parsed.type, BookSourceType.audio);
      expect(parsed.exploreUrl, 'qysg://explore');
      expect(parsed.header, contains('"Referer": baseurl'));
      expect(parsed.ruleSearch?.bookList, contains('function search'));
      expect(parsed.ruleExplore?.bookList, contains('function find'));
      expect(parsed.ruleBookInfo?.init, contains('function info'));
      expect(parsed.ruleToc?.chapterList, contains('function chapter'));
      expect(parsed.ruleContent?.content, contains('function content'));

      final reloaded = BookSource.fromLegadoJson(
        jsonDecode(parsed.rawJson) as Map<String, Object?>,
        rawJson: parsed.rawJson,
      );
      expect(reloaded.isQysg, isTrue);
      expect(reloaded.exploreUrl, 'qysg://explore');
      expect(reloaded.ruleSearch?.bookList, contains('function search'));
    });

    test('AppSettings persists AiAgentProfile and resolves per-model Agent.md bindings', () {
      const critic = AiAgentProfile(
        id: 'agent-critic',
        name: '文学评论.md',
        content: '# 评论规范\n专注叙事与隐喻分析。',
        sourceUrl: 'https://example.com/agents/critic.md',
      );
      const librarian = AiAgentProfile(
        id: 'agent-lib',
        name: '书架管家.md',
        content: '# 书架管家\n优先结合阅读进度推荐。',
      );
      const original = AppSettings(
        aiModel: 'gpt-4o',
        aiAgents: <AiAgentProfile>[critic, librarian],
        defaultAiAgentId: 'agent-lib',
        modelAgentBindings: <String, String>{'gpt-4o': 'agent-critic'},
      );

      final roundTripped = AppSettings.fromJson(original.toJson());
      expect(roundTripped, original);
      expect(roundTripped.resolveAgentForModel('gpt-4o').id, 'agent-critic');
      expect(
        roundTripped.resolveAgentForModel('deepseek-chat').id,
        'agent-lib',
      );

      final clearedDefault = roundTripped.copyWith(clearDefaultAiAgentId: true);
      expect(clearedDefault.defaultAiAgentId, isNull);
      expect(
        clearedDefault.resolveAgentForModel('deepseek-chat').id,
        AiAgentProfile.builtInDefaultId,
      );
      expect(
        clearedDefault.resolveAgentForModel('deepseek-chat').builtIn,
        isTrue,
      );
      expect(clearedDefault.resolveAgentForModel('gpt-4o').id, 'agent-critic');
    });

    test('AppSettings stores multiple AiProviderConfig profiles and switches/deletes cleanly', () {
      const p1 = AiProviderConfig(
        id: 'prov-openai',
        name: 'OpenAI 主账号',
        baseUrl: 'https://api.openai.com/v1',
        apiKey: 'sk-openai',
        model: 'gpt-4o',
      );
      const p2 = AiProviderConfig(
        id: 'prov-deepseek',
        name: 'DeepSeek',
        baseUrl: 'https://api.deepseek.com/v1',
        apiKey: 'sk-ds',
        model: 'deepseek-chat',
      );

      final seeded = const AppSettings()
          .upsertAiProvider(p1, activate: true)
          .upsertAiProvider(p2);
      expect(seeded.activeAiProviderId, 'prov-openai');
      expect(seeded.aiBaseUrl, p1.baseUrl);
      expect(seeded.aiApiKey, p1.apiKey);
      expect(seeded.aiModel, 'gpt-4o');

      final roundTripped = AppSettings.fromJson(seeded.toJson());
      expect(roundTripped, seeded);

      final switched = roundTripped.selectAiProvider('prov-deepseek');
      expect(switched.activeAiProviderId, 'prov-deepseek');
      expect(switched.aiBaseUrl, p2.baseUrl);
      expect(switched.aiApiKey, p2.apiKey);
      expect(switched.aiModel, 'deepseek-chat');

      final afterDelete = switched.deleteAiProvider('prov-deepseek');
      expect(afterDelete.aiProviders, hasLength(1));
      expect(afterDelete.activeAiProviderId, 'prov-openai');
      expect(afterDelete.aiBaseUrl, p1.baseUrl);
      expect(afterDelete.aiModel, 'gpt-4o');

      final empty = afterDelete.deleteAiProvider('prov-openai');
      expect(empty.aiProviders, isEmpty);
      expect(empty.activeAiProviderId, isNull);
      expect(empty.aiBaseUrl, isEmpty);
      expect(empty.aiApiKey, isEmpty);
      expect(empty.aiModel, 'gpt-4o-mini');
    });
  });
}
