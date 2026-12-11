import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:feature_settings/feature_settings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('can create, edit, disable, delete and import dictionary rules', (
    tester,
  ) async {
    var rules = <DictionaryRule>[];
    const file = '''
      [{"name":"普通字典","urlRule":"https://example.com/?q={{key}}","sortNumber":2},
       {"name":"脚本字典","urlRule":"@js:result","showRule":"@js:result","sortNumber":1}]
    ''';
    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) => DictRulesScreen(
            rules: rules,
            onChanged: (value) => setState(() => rules = value),
            onPickImportFile: () async => file,
          ),
        ),
      ),
    );
    await tester.tap(find.byTooltip('新增字典规则'));
    await tester.pumpAndSettle();
    expect(find.byType(FloatingInput), findsNWidgets(3));
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), '自定义字典');
    await tester.enterText(fields.at(1), 'https://example.com/?q={{key}}');
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(rules.single.name, '自定义字典');
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(rules.single.enabled, isFalse);

    await tester.tap(find.text('自定义字典'));
    await tester.pumpAndSettle();
    await tester.enterText(fields.at(2), '#def@text');
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(rules.single.showRule, '#def@text');
    await tester.tap(find.byTooltip('删除 自定义字典'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    expect(rules, isEmpty);

    await tester.tap(find.byTooltip('更多'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('导入规则'));
    await tester.pumpAndSettle();
    expect(find.byType(FloatingInput), findsOneWidget);
    await tester.tap(find.text('本地文件'));
    await tester.pumpAndSettle();
    expect(rules.map((item) => item.name), ['脚本字典', '普通字典']);
    expect(rules.first.enabled, isFalse);
    expect(find.text('当前版本不兼容此规则'), findsOneWidget);

    await tester.tap(find.byTooltip('更多'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('导入规则'));
    await tester.pumpAndSettle();
    await tester.enterText(fields, file);
    await tester.tap(find.text('导入'));
    await tester.pumpAndSettle();
    expect(rules, hasLength(2));
  });
}
