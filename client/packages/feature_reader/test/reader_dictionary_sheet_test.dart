import 'dart:async';

import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:feature_reader/src/reader_dictionary_sheet.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('four default dictionary tabs fit and can be tapped at 375 px', (
    tester,
  ) async {
    final calls = <DictionaryRule>[];
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showFloatingSheet<void>(
                context: context,
                builder: (context) => ReaderDictionaryBody(
                  word: '测试',
                  rules: [
                    DictionaryRule.defaults[1],
                    DictionaryRule.zdic,
                    ...DictionaryRule.defaults.skip(2),
                  ],
                  onLookup: (rule, word) async {
                    calls.add(rule);
                    return rule == DictionaryRule.zdic
                        ? '汉典释义：$word'
                        : '查询：$word';
                  },
                ),
              ),
              child: const Text('查词'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('查词'));
    await tester.pumpAndSettle();
    expect(calls, [DictionaryRule.zdic]);
    expect(find.text('汉典释义：测试'), findsOneWidget);
    expect(
      tester
          .widget<MinimalFlatTab>(find.widgetWithText(MinimalFlatTab, '汉典'))
          .selected,
      isTrue,
    );
    for (final label in ['汉典', '海词中文', '海词英文', '英英词典']) {
      expect(find.text(label).hitTestable(), findsOneWidget);
    }
    await tester.tap(find.text('英英词典'));
    await tester.pumpAndSettle();
    expect(find.text('查询：测试'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('choosing a dictionary displays only the latest plain result', (
    tester,
  ) async {
    final first = Completer<String>();
    final second = Completer<String>();
    final calls = <String>[];
    const rules = [
      DictionaryRule(
        name: '字典甲',
        urlRule: 'https://example.com/?q={{key}}',
        showRule: 'text',
      ),
      DictionaryRule(
        name: '字典乙',
        urlRule: 'https://example.net/?q={{key}}',
        showRule: 'text',
      ),
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showFloatingSheet<void>(
                context: context,
                builder: (context) => ReaderDictionaryBody(
                  word: '词句',
                  rules: rules,
                  onLookup: (rule, word) {
                    calls.add('${rule.name}:$word');
                    return rule == rules.first ? first.future : second.future;
                  },
                ),
              ),
              child: const Text('查词'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('查词'));
    await tester.pumpAndSettle();
    expect(calls, isEmpty);

    expect(find.byType(MinimalFlatTab), findsNWidgets(2));
    await tester.tap(find.text('字典甲'));
    await tester.pump();
    await tester.tap(find.text('字典乙'));
    await tester.pump();
    expect(calls, ['字典甲:词句', '字典乙:词句']);
    second.complete('新释义');
    first.complete('旧释义');
    await tester.pumpAndSettle();
    expect(find.text('新释义'), findsOneWidget);
    expect(find.text('旧释义'), findsNothing);

    await tester.tap(find.text('字典甲'));
    await tester.pumpAndSettle();
    expect(find.text('旧释义'), findsOneWidget);
    expect(find.text('新释义'), findsNothing);
    expect(calls, ['字典甲:词句', '字典乙:词句']);
  });
}
