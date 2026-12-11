import 'dart:async';

import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:feature_discover/feature_discover.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _source = BookSource(
  url: 'https://fixture.invalid',
  name: 'Fixture',
  exploreUrl: 'All::/fixture',
);

DiscoverSearchBook _book(int index) => DiscoverSearchBook(
  title: 'book-$index',
  author: 'author',
  bookUrl: '/book/$index',
  sourceUrl: _source.url,
  sourceName: _source.name,
);

Future<void> _show(
  WidgetTester tester,
  Future<List<DiscoverSearchBook>> Function(int) fetch, {
  bool settle = true,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: DiscoverScreen(
          sources: const [_source],
          onOpenSources: () {},
          onExplore: (_, _, page) => fetch(page),
        ),
      ),
    ),
  );
  if (settle) await tester.pumpAndSettle();
}

Future<void> _scroll(WidgetTester tester) async {
  await tester.drag(find.byType(CustomScrollView), const Offset(0, -300));
  await tester.pump();
}

void main() {
  testWidgets('initial load is centered in the visible results area', (
    tester,
  ) async {
    final pending = Completer<List<DiscoverSearchBook>>();
    await _show(tester, (_) => pending.future, settle: false);
    // Do not settle while an indeterminate indicator is animating.
    await tester.pump();
    final view = tester.getRect(find.byType(CustomScrollView));
    final indicator = tester.getCenter(find.byType(CircularProgressIndicator));
    const inset = AdaptiveShell.floatingDockReserveHeight + 24;
    expect(indicator.dx, closeTo(view.center.dx, 1));
    expect(indicator.dy, closeTo(view.center.dy - inset / 2, 1));
    pending.complete([_book(1)]);
    await tester.pumpAndSettle();
    expect(find.byType(CenteredLoading), findsNothing);
  });

  testWidgets('scroll loads the next page once and stops at an empty page', (
    tester,
  ) async {
    final pending = Completer<List<DiscoverSearchBook>>();
    final calls = <int>[];
    await _show(tester, (page) async {
      calls.add(page);
      return switch (page) {
        1 => [_book(1)],
        2 => pending.future,
        _ => [],
      };
    });
    expect(calls, [1]);

    await _scroll(tester);
    await _scroll(tester);
    expect(calls, [1, 2]);
    pending.complete([_book(1), _book(2)]);
    await tester.pumpAndSettle();
    expect(find.text('book-2'), findsWidgets);

    await _scroll(tester);
    await _scroll(tester);
    expect(calls, [1, 2, 3]);
    expect(find.text('已加载全部结果'), findsOneWidget);
  });

  testWidgets(
    'failed page waits for manual retry and repeated page ends list',
    (tester) async {
      final calls = <int>[];
      await _show(tester, (page) async {
        calls.add(page);
        if (calls.length == 2) throw StateError('offline fixture');
        return [_book(1)];
      });

      await _scroll(tester);
      await _scroll(tester);
      expect(calls, [1, 2]);
      expect(find.text('book-1'), findsWidgets);
      expect(find.textContaining('offline fixture'), findsOneWidget);

      final retry = find.text('重试加载第 2 页');
      await tester.ensureVisible(retry);
      await tester.tap(retry);
      await tester.pumpAndSettle();
      await _scroll(tester);
      expect(calls, [1, 2, 2]);
      expect(find.text('已加载全部结果'), findsOneWidget);
    },
  );
}
