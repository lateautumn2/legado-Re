import 'package:core_domain/core_domain.dart';
import 'package:feature_source/feature_source.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('导入弹窗只有简短提示，仍可提交书源链接', (tester) async {
    String? submitted;
    await tester.pumpWidget(
      MaterialApp(
        home: SourceManageScreen(
          sources: const [],
          onToggleSource: (_, _) {},
          onImportJsonText: (raw) async {
            submitted = raw;
            return 1;
          },
        ),
      ),
    );
    await tester.tap(find.text('导入书源'));
    await tester.pumpAndSettle();

    final field = find.widgetWithText(TextField, '支持阅读，轻悦时光书源');
    expect(field, findsOneWidget);
    expect(find.text('导入书源'), findsWidgets);
    expect(find.textContaining('支持粘贴书源直链'), findsNothing);
    await tester.enterText(field, 'https://example.test/sources.json');
    await tester.tap(find.text('获取并导入'));
    await tester.pumpAndSettle();
    expect(submitted, 'https://example.test/sources.json');
    expect(find.text('已导入 1 个书源'), findsOneWidget);
  });

  testWidgets('书源卡片仅显示格式和发现，更多菜单可校验与新建', (tester) async {
    const sources = [
      BookSource(
        url: 'https://read.example.test',
        name: '测试甲',
        group: '仅用于搜索的分组',
        comment: '隐藏的备注',
        searchUrl: 'https://read.example.test/search',
        exploreUrl: 'https://read.example.test/explore',
      ),
      BookSource(
        url: 'https://qysg.example.test',
        name: '测试乙',
        format: BookSourceFormat.qysg,
      ),
    ];
    final checked = <String>[];
    var created = false;
    await tester.pumpWidget(
      MaterialApp(
        home: SourceManageScreen(
          sources: sources,
          onToggleSource: (_, _) {},
          onCreateSource: () => created = true,
          onValidateSource: (source) async {
            checked.add(source.name);
            return source.name == '测试甲';
          },
        ),
      ),
    );
    expect(find.text('阅读'), findsOneWidget);
    expect(find.text('轻悦时光'), findsOneWidget);
    expect(find.text('发现'), findsOneWidget);
    expect(find.textContaining('支持发现'), findsNothing);
    expect(find.text('仅用于搜索的分组'), findsNothing);
    expect(find.text('隐藏的备注'), findsNothing);
    expect(find.text('可搜索'), findsNothing);
    expect(find.byType(PopupMenuButton<String>), findsNothing);

    await tester.tap(find.byTooltip('更多操作'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('关闭菜单'), findsWidgets);
    await tester.tap(find.text('校验当前书源'));
    await tester.pumpAndSettle();
    expect(checked, ['测试甲', '测试乙']);
    expect(find.text('校验完成: 1 / 2 个书源有效'), findsOneWidget);
    expect(find.text('校验通过'), findsNothing);

    await tester.tap(find.byTooltip('更多操作'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('新建书源'));
    await tester.pumpAndSettle();
    expect(created, isTrue);
  });

  testWidgets('书源行排版为开关-编辑-更多，且更多菜单包含登录/搜索/调试/变量/删除', (tester) async {
    tester.view.physicalSize = const Size(420, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const source = BookSource(
      url: 'https://row-order.example',
      name: '顺序测试源',
      searchUrl: '/search?q={{key}}',
    );
    final tapped = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: SourceManageScreen(
          sources: const <BookSource>[source],
          onToggleSource: (_, _) {},
          onEditSource: (_) => tapped.add('edit'),
          onLoginSource: (_) => tapped.add('login'),
          onSearchSource: (_) => tapped.add('search'),
          onDebugSource: (_) => tapped.add('debug'),
          onEditSourceVariable: (_) => tapped.add('variable'),
          onDeleteSource: (_) => tapped.add('delete'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final switchFinder = find.byType(Switch);
    final editFinder = find.byTooltip('编辑书源');
    final moreFinder = find.byTooltip('书源更多操作');
    expect(switchFinder, findsOneWidget);
    expect(editFinder, findsOneWidget);
    expect(moreFinder, findsOneWidget);
    expect(
      tester.getCenter(switchFinder).dx,
      lessThan(tester.getCenter(editFinder).dx),
    );
    expect(
      tester.getCenter(editFinder).dx,
      lessThan(tester.getCenter(moreFinder).dx),
    );

    await tester.tap(moreFinder);
    await tester.pumpAndSettle();
    for (final label in const <String>['登录', '搜索', '调试', '变量', '删除']) {
      expect(find.text(label), findsOneWidget);
    }
    await tester.tap(find.text('变量'));
    await tester.pumpAndSettle();
    expect(tapped, const <String>['variable']);
  });

  testWidgets('书源变量弹窗读取默认变量与已保存/缓存变量，QYSG编辑页解析HTML规则', (tester) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const qysgHtml = '''
<!DOCTYPE html>
<html>
<head><title>测试QYSG源</title></head>
<script>
  var baseurl = "https://qysg-parse.example";
  var header = {"User-Agent": "CustomQysgUA"};
  async function search(key, page) {
    return JSON.stringify([{
      "name": "书名",
      "author": "作者",
      "bookUrl": baseurl + "/b/1",
      "coverUrl": baseurl + "/c.jpg"
    }]);
  }
  async function getfinds() {
    var result = [];
    var push = function(t, u, tp) { result.push({title: t, url: u, type: tp}); };
    push("热榜", "/hot/{{page}}", 0);
    return JSON.stringify(result);
  }
  async function find(url, page) { return "[]"; }
  async function info(bookurl) { return JSON.stringify({"name": "书名", "tocUrl": bookurl}); }
  async function chapter(tocUrl) { return JSON.stringify([{"name": "第1章", "chapterId": "/c/1"}]); }
  async function content(url) { return "正文内容"; }
  async function gethelp() { return "这里是说明文档"; }
  async function getloginurl() {
    return JSON.stringify([
      {"name": "线路", "type": "select", "chars": ["主线", "备用"], "default": "主线"},
      {"name": "令牌", "type": "text", "default": "def-token"}
    ]);
  }
</script>
</html>
''';
    final parsed = BookSource.fromQysgHtml(qysgHtml);
    expect(parsed.header, contains('CustomQysgUA'));
    expect(parsed.comment, contains('这里是说明文档'));
    expect(parsed.ruleSearch?.bookList, contains('async function search'));
    expect(parsed.ruleBookInfo?.init, contains('async function info'));
    expect(parsed.ruleToc?.chapterList, contains('async function chapter'));
    expect(parsed.ruleContent?.content, contains('async function content'));

    // Variable sheet loads default loginUi values + saved DB variable + cache entries
    String? savedVar;
    Map<String, String>? savedCache;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showSourceVariableSheet(
                context: context,
                source: parsed,
                onLoadSnapshot: (_) async => SourceVariableSnapshot(
                  savedVariable: '{"令牌":"saved-xyz"}',
                  loginUiItems: BookSource.parseLoginUi(parsed.loginUi),
                  cacheEntries: const <String, String>{'hostMirror': 'cdn1.test'},
                ),
                onSaveVariable: (v, {updatedCacheEntries}) async {
                  savedVar = v;
                  savedCache = updatedCacheEntries;
                },
              ),
              child: const Text('打开变量'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开变量'));
    await tester.pumpAndSettle();

    expect(find.text('主线'), findsOneWidget);
    expect(find.text('saved-xyz'), findsWidgets);
    expect(find.text('cdn1.test'), findsWidgets);

    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(savedVar, contains('saved-xyz'));
    expect(savedCache?['hostMirror'], 'cdn1.test');

    // BookSourceEditScreen parses rules from raw QYSG source even if initial ruleSearch was null
    final strippedLegacyDbQysg = BookSource(
      url: parsed.url,
      name: parsed.name,
      group: parsed.group,
      type: parsed.type,
      format: parsed.format,
      qysgHtml: parsed.qysgHtml,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: BookSourceEditScreen(
          initialSource: strippedLegacyDbQysg,
          onSave: (_) async {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('搜索'), findsNothing);
    await tester.tap(find.text('HTML / 网址'));
    await tester.pumpAndSettle();
    expect(find.textContaining('async function search'), findsOneWidget);
  });
}
