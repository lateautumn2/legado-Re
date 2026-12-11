import 'dart:convert';

import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:feature_settings/feature_settings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('新增、切换、编辑和删除真正更新规则列表', (tester) async {
    var rules = <TxtTocRule>[];
    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) => TxtTocRulesScreen(
            rules: rules,
            onChanged: (next) => setState(() => rules = next),
          ),
        ),
      ),
    );

    await tester.tap(find.byTooltip('新增规则'));
    await tester.pumpAndSettle();
    final inputs = find.byType(FloatingInput);
    expect(inputs, findsNWidgets(3));
    final fields = find.descendant(
      of: inputs,
      matching: find.byType(TextField),
    );
    final pattern = tester.widget<TextField>(fields.at(1));
    expect(pattern.minLines, 2);
    expect(pattern.maxLines, 4);
    expect(pattern.smartQuotesType, SmartQuotesType.disabled);
    await tester.enterText(fields.at(0), '手记');
    await tester.enterText(fields.at(1), '(');
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(find.text('正则表达式语法无效或不受支持'), findsOneWidget);
    expect(rules, isEmpty);

    await tester.enterText(fields.at(1), r'^手记 \d+$');
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(rules.single.enabled, isTrue);
    final id = rules.single.id;
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(rules.single.enabled, isFalse);

    await tester.tap(find.byTooltip('编辑规则'));
    await tester.pumpAndSettle();
    await tester.enterText(fields.at(0), '航海手记');
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(rules.single.id, id);
    expect(rules.single.name, '航海手记');
    expect(rules.single.enabled, isFalse);

    await tester.tap(find.byTooltip('删除规则'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    expect(rules, isEmpty);
  });

  testWidgets('粘贴与本地文件导入，保留开关且跳过重复项', (tester) async {
    var rules = <TxtTocRule>[];
    final json = jsonEncode([
      {'id': 4, 'name': '小标题', 'rule': r'^小标题.*$', 'enable': false},
    ]);
    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) => TxtTocRulesScreen(
            rules: rules,
            onChanged: (next) => setState(() => rules = next),
            onPickImportFile: () async => json,
          ),
        ),
      ),
    );
    await tester.tap(find.byTooltip('导入规则'));
    await tester.pumpAndSettle();
    final input = find.byType(FloatingInput);
    final field = find.descendant(of: input, matching: find.byType(TextField));
    expect(tester.widget<TextField>(field).minLines, 4);
    expect(tester.widget<TextField>(field).maxLines, 8);
    await tester.enterText(field, json);
    await tester.tap(find.text('导入'));
    await tester.pumpAndSettle();
    expect(rules.single.name, '小标题');
    expect(rules.single.enabled, isFalse);

    await tester.tap(find.byTooltip('导入规则'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('本地文件'));
    await tester.pumpAndSettle();
    expect(rules, hasLength(1));
  });
}
