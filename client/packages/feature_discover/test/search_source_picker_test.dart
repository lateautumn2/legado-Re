import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:feature_discover/feature_discover.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final style in AppStyle.values) {
    testWidgets(
      '${style.name} picker fits its content at 320 dp with enlarged text',
      (tester) async {
        tester.view.physicalSize = const Size(320, 700);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final theme = AppTheme.build(
          ThemePreset.paperLight,
          AccentPreset.slateTeal,
          appStyle: style,
        );
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(1.5)),
              child: child!,
            ),
            home: SearchScreen(
              bookshelfBooks: const [],
              historyKeywords: const [],
              availableSources: const [
                BookSource(
                  url: 'https://cloud.test',
                  name: '云笺',
                  searchUrl: 'a',
                ),
                BookSource(
                  url: 'https://wind.test',
                  name: '风起书屋',
                  searchUrl: 'b',
                ),
              ],
              onSearch: (_, {sourceUrls}) async => [],
              onRecordKeyword: (_) async {},
            ),
          ),
        );
        await tester.pumpAndSettle();
        final field = tester.widget<TextField>(find.byType(TextField));
        expect(field.decoration!.enabledBorder, InputBorder.none);
        expect(field.decoration!.focusedBorder, InputBorder.none);
        final bar = find.ancestor(
          of: find.byType(TextField),
          matching: find.byType(FloatingCard),
        );
        final ring = find.descendant(
          of: bar,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is DecoratedBox &&
                widget.position == DecorationPosition.foreground &&
                widget.decoration is BoxDecoration &&
                (widget.decoration as BoxDecoration).border?.top.color ==
                    theme.colorScheme.primary,
          ),
        );
        expect(ring, findsOneWidget);
        await tester.tap(find.byTooltip('搜索范围'));
        await tester.pumpAndSettle();
        final sheet = find.byType(BottomSheet);
        final list = find.descendant(
          of: sheet,
          matching: find.byType(ListView),
        );
        final rows = find.descendant(
          of: sheet,
          matching: find.byType(AppChoiceRow),
        );
        expect(rows, findsNWidgets(2));
        final occupied =
            tester.getBottomLeft(rows.last).dy -
            tester.getTopLeft(rows.first).dy;
        expect(tester.getSize(list).height, closeTo(occupied, 1));
        expect(tester.getTopLeft(rows.first).dx, greaterThanOrEqualTo(30));
        await tester.tap(find.text('云笺'));
        await tester.pumpAndSettle();
        if (style == AppStyle.material || style == AppStyle.geometric) {
          expect(find.byIcon(Icons.check_box_rounded), findsOneWidget);
          expect(
            find.byIcon(Icons.check_box_outline_blank_rounded),
            findsOneWidget,
          );
        }
        final apply = find.text('应用（1）');
        await tester.ensureVisible(apply);
        await tester.tap(apply);
        await tester.pumpAndSettle();
        expect(sheet, findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }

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
