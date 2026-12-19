import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:feature_discover/feature_discover.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('单条删除不触发搜索，清空可取消且需要确认', (tester) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final words = ['夜读', '很长的搜索词' * 12, '边城'];
    final searched = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(ThemePreset.paperLight, AccentPreset.slateTeal),
        home: StatefulBuilder(
          builder: (_, update) => SearchScreen(
            bookshelfBooks: const [],
            availableSources: const [],
            historyKeywords: [
              for (final word in words) SearchKeyword(word: word),
            ],
            onRecordKeyword: (word) async => searched.add(word),
            onSearch: (_, {sourceUrls}) async => [],
            onRemoveKeyword: (word) async => update(() {
              words.remove(word);
            }),
            onClearKeywords: () async => update(words.clear),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('删除「夜读」'));
    await tester.pumpAndSettle();
    expect(words, hasLength(2));
    expect(find.text('夜读'), findsNothing);
    expect(find.text('边城'), findsOneWidget);
    expect(searched, isEmpty);
    for (final choice in ['取消', '清空']) {
      await tester.tap(find.text('清空'));
      await tester.pumpAndSettle();
      expect(words, hasLength(2));
      await tester.tap(find.widgetWithText(TextButton, choice).last);
      await tester.pumpAndSettle();
    }
    expect(words, isEmpty);
    expect(find.textContaining('暂无搜索记录'), findsOneWidget);
    expect(find.text('清空'), findsNothing);
  });
}
