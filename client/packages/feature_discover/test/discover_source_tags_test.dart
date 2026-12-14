import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:feature_discover/feature_discover.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('发现书源列表按格式标记，且选中标记随切换更新', (tester) async {
    tester.view.physicalSize = const Size(375, 750);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const legado = BookSource(
      url: 'https://legado.example',
      name: '甲书源',
      exploreUrl: '热榜::/popular',
    );
    const qysg = BookSource(
      url: 'https://qysg.example',
      name: '乙书源',
      format: BookSourceFormat.qysg,
      exploreUrl: '分类::/categories',
    );
    final loaded = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DiscoverScreen(
            sources: const [legado, qysg],
            onOpenSources: () {},
            onResolveExploreKinds: (source) async =>
                BookSource.parseExploreKinds(source.exploreUrl),
            onExplore: (source, _, _) async {
              loaded.add(source.url);
              return [];
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final headerPicker = find.byIcon(Icons.keyboard_arrow_down_rounded).first;
    await tester.tap(headerPicker);
    await tester.pumpAndSettle();
    expect(find.text('切换发现书源 (2)'), findsOneWidget);

    Finder row(String name) => find.widgetWithText(AppChoiceRow, name);
    Finder badge(String name, String label) => find.descendant(
      of: row(name),
      matching: find.widgetWithText(MinimalPill, label),
    );
    Finder checked(String name) => find.descendant(
      of: row(name),
      matching: find.byIcon(Icons.check_rounded),
    );

    expect(badge('甲书源', '阅读'), findsOneWidget);
    expect(badge('乙书源', '轻悦时光'), findsOneWidget);
    expect(find.text('WebView 书源'), findsNothing);
    expect(find.textContaining('https://'), findsNothing);
    expect(find.textContaining('legado.example'), findsOneWidget);
    expect(find.textContaining('qysg.example'), findsOneWidget);
    expect(checked('甲书源'), findsOneWidget);
    expect(checked('乙书源'), findsNothing);
    expect(
      tester.getTopLeft(row('甲书源')).dy,
      lessThan(tester.getTopLeft(row('乙书源')).dy),
    );

    final before = loaded.length;
    await tester.tap(row('甲书源'));
    await tester.pumpAndSettle();
    expect(loaded.length, before, reason: 'reselecting source must not reload');

    await tester.tap(headerPicker);
    await tester.pumpAndSettle();
    await tester.tap(row('乙书源'));
    await tester.pumpAndSettle();
    expect(loaded.last, qysg.url);
    await tester.tap(headerPicker);
    await tester.pumpAndSettle();
    expect(checked('甲书源'), findsNothing);
    expect(checked('乙书源'), findsOneWidget);
  });

  testWidgets('发现页记住并恢复上次选择的书源', (tester) async {
    const first = BookSource(
      url: 'https://first.example',
      name: '第一个书源',
      exploreUrl: '分类::/c1',
    );
    const second = BookSource(
      url: 'https://second.example',
      name: '第二个书源',
      exploreUrl: '分类::/c2',
    );
    final selectedChanges = <String>[];
    final loadedUrls = <String>[];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DiscoverScreen(
            sources: const [first, second],
            initialSelectedSourceUrl: second.url,
            onSelectedSourceChanged: selectedChanges.add,
            onOpenSources: () {},
            onResolveExploreKinds: (source) async =>
                BookSource.parseExploreKinds(source.exploreUrl),
            onExplore: (source, _, _) async {
              loadedUrls.add(source.url);
              return const [];
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('第二个书源'), findsOneWidget);
    expect(loadedUrls, <String>[second.url]);

    await tester.tap(find.byIcon(Icons.keyboard_arrow_down_rounded).first);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(AppChoiceRow, '第一个书源'));
    await tester.pumpAndSettle();

    expect(selectedChanges, <String>[first.url]);
    expect(loadedUrls.last, first.url);
  });
}
