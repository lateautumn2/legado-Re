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
}
