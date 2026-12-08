import 'package:core_domain/core_domain.dart';
import 'package:test/test.dart';

void main() {
  group('core_domain settings & models', () {
    test('AppSettings defaults match streamlined configuration design', () {
      const settings = AppSettings();
      expect(settings.themePreset, ThemePreset.paperLight);
      expect(settings.accentPreset, AccentPreset.slateTeal);
      expect(settings.bookshelfLayout, BookshelfLayout.grid);
      expect(settings.preloadChapterCount, 3);
      expect(settings.enableReplaceRules, isTrue);
      expect(settings.autoChangeSource, isTrue);
      expect(settings.remoteParserEndpoint, isEmpty);
      expect(settings.reader.fontSize, 18.0);
      expect(settings.reader.pageTurnMode, PageTurnMode.cover);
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
      expect(fallback.reader.pageTurnMode, PageTurnMode.cover);
      expect(fallback.reader.hideStatusBar, isFalse);
      expect(fallback.reader.keepScreenOn, isFalse);
      expect(fallback.reader.showProgress, isTrue);
      expect(fallback.reader.titleAlignment, ReaderTitleAlignment.left);
      expect(fallback.reader.volumeKeyPageTurn, isFalse);
      expect(fallback.reader.autoTurnSeconds, 5);
      expect(fallback.reader.menuSliderMode, ReaderMenuSliderMode.chapter);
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
  });
}
