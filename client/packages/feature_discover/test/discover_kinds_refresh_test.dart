import 'dart:async';

import 'package:core_domain/core_domain.dart';
import 'package:feature_discover/feature_discover.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('switching discovery tabs only requests their book rows', (
    tester,
  ) async {
    const source = BookSource(
      url: 'https://discover.invalid',
      name: '测试书源',
      format: BookSourceFormat.qysg,
      exploreUrl: '测试::/fixture',
    );
    const initial = [
      ExploreKind(title: '热榜', url: '/popular'),
      ExploreKind(title: '新书', url: '/new'),
    ];
    var resolved = 0;
    var refreshed = 0;
    final requested = <String>[];
    final refreshResult = Completer<List<ExploreKind>>();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DiscoverScreen(
            sources: const [source],
            onOpenSources: () {},
            onResolveExploreKinds: (_) async {
              resolved++;
              return initial;
            },
            onRefreshExploreKinds: (_) {
              refreshed++;
              return refreshResult.future;
            },
            onExplore: (_, url, page) async {
              requested.add('$url:$page');
              return [];
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(requested, ['/popular:1']);
    await tester.tap(find.text('新书'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('热榜'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('新书'));
    await tester.pumpAndSettle();
    expect(requested, ['/popular:1', '/new:1', '/popular:1', '/new:1']);
    expect(resolved, 1);
    expect(refreshed, 0);

    await tester.tap(find.byTooltip('刷新当前分类'));
    await tester.pump();
    expect(
      find.text('新书'),
      findsOneWidget,
      reason: 'old tabs stay visible during refresh',
    );
    expect(refreshed, 1);
    refreshResult.complete(const [
      ExploreKind(title: '新上架', url: '/latest'),
      ExploreKind(title: '新书', url: '/new-updated'),
    ]);
    await tester.pumpAndSettle();
    expect(find.text('热榜'), findsNothing);
    expect(find.text('新上架'), findsOneWidget);
    expect(
      requested.last,
      '/new-updated:1',
      reason: 'preserve the selected tab',
    );
    expect(resolved, 1);
  });
}
