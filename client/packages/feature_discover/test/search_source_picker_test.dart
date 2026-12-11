import 'package:core_domain/core_domain.dart';
import 'package:feature_discover/feature_discover.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('collapsed picker filters sources and sends exact URLs', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final calls = <(String, Set<String>?)>[];
    await tester.pumpWidget(
      MaterialApp(
        home: SearchScreen(
          bookshelfBooks: const [],
          historyKeywords: const [],
          availableSources: const [
            BookSource(
              url: 'https://a.invalid',
              name: 'Alpha',
              searchUrl: 'a',
              weight: 1,
            ),
            BookSource(
              url: 'https://b.invalid',
              name: 'Beta',
              searchUrl: 'b',
              weight: 9,
            ),
            BookSource(
              url: 'https://q.invalid',
              name: 'QY Source',
              searchUrl: 'q',
              format: BookSourceFormat.qysg,
            ),
            BookSource(
              url: 'https://disabled.invalid',
              name: 'Disabled',
              searchUrl: 'd',
              enabled: false,
            ),
            BookSource(
              url: 'https://nosuchexplorer.invalid',
              name: 'Explore Only',
            ),
          ],
          onSearch: (keyword, {sourceUrls}) async {
            calls.add((keyword, sourceUrls));
            return [];
          },
          onRecordKeyword: (_) async {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    final filter = find.byTooltip('搜索范围');
    expect(find.byType(CheckboxListTile), findsNothing);
    expect(find.byIcon(Icons.filter_alt_outlined), findsOneWidget);
    expect(find.byType(DropdownButton<String>), findsNothing);
    await tester.tap(filter);
    await tester.pumpAndSettle();
    expect(find.text('Disabled'), findsNothing);
    expect(find.text('Explore Only'), findsNothing);
    expect(find.byType(ChoiceChip), findsNothing);
    expect(find.byType(DropdownButton<String>), findsNothing);
    expect(find.text('全部格式'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Alpha')).dy,
      lessThan(tester.getTopLeft(find.text('Beta')).dy),
    );
    await tester.tap(find.text('全部格式'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('阅读书源').last);
    await tester.pumpAndSettle();
    expect(find.text('QY Source'), findsNothing);
    await tester.enterText(find.byType(TextField).last, 'ALP');
    await tester.pumpAndSettle();
    expect(find.text('Beta'), findsNothing);
    await tester.tap(find.text('Alpha'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).last, '');
    await tester.tap(find.text('阅读书源'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('轻悦时光').last);
    await tester.pumpAndSettle();
    expect(find.text('Alpha'), findsNothing);
    await tester.tap(find.text('QY Source'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('应用（2）'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'book');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(calls.single.$1, 'book');
    expect(calls.single.$2, {'https://a.invalid', 'https://q.invalid'});

    await tester.tap(filter);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Beta'));
    await tester.pumpAndSettle();
    expect(find.text('应用（3）'), findsOneWidget);
    Navigator.of(tester.element(find.text('应用（3）'))).pop();
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.filter_alt_outlined), findsOneWidget);
    expect(calls, hasLength(1));

    await tester.tap(filter);
    await tester.pumpAndSettle();
    expect(find.text('应用（2）'), findsOneWidget);
    await tester.tap(find.text('清除选择'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('搜索全部书源'));
    await tester.pumpAndSettle();
    expect(calls.last, ('book', null));
  });
}
