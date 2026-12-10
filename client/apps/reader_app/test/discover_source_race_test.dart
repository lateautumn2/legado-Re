import 'dart:async';

import 'package:core_domain/core_domain.dart';
import 'package:feature_discover/feature_discover.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const a = BookSource(
    url: 'https://a.invalid',
    name: 'A',
    exploreUrl: 'All::/a',
  );
  const b = BookSource(
    url: 'https://b.invalid',
    name: 'B',
    exploreUrl: 'All::/b',
  );
  const js = BookSource(
    url: 'https://js.invalid',
    name: 'JS',
    exploreUrl: '@js:fixture',
  );
  for (final categories in [false, true]) {
    testWidgets(
      categories
          ? 'removal invalidates pending categories'
          : 'switch invalidates pending pagination',
      (tester) async {
        final kinds = Completer<List<ExploreKind>>();
        final books = Completer<List<DiscoverSearchBook>>();
        final calls = <String>[];
        Future<void> show(List<BookSource> sources) async {
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: DiscoverScreen(
                  sources: sources,
                  onOpenSources: () {},
                  onResolveExploreKinds: (_) => kinds.future,
                  onExplore: (source, _, page) async {
                    calls.add('${source.name}:$page');
                    if (source == a && page == 2) return books.future;
                    return [
                      DiscoverSearchBook(
                        title: 'book-${source.name}',
                        author: 'x',
                        bookUrl: '/book',
                        sourceUrl: source.url,
                        sourceName: source.name,
                      ),
                    ];
                  },
                ),
              ),
            ),
          );
          await tester.pump();
        }

        if (categories) {
          await show([js]);
          await show([]);
        } else {
          await show([a, b]);
          final next = find.text('加载下一页 (第 2 页)', skipOffstage: false);
          await tester.ensureVisible(next);
          await tester.tap(next);
          await tester.pump();
          expect(calls, ['A:1', 'A:2']);
        }
        await show([b]);
        if (categories) {
          kinds.completeError(StateError('obsolete'));
        } else {
          books.completeError(StateError('obsolete'));
        }
        await tester.pumpAndSettle();
        expect(calls, categories ? ['B:1'] : ['A:1', 'A:2', 'B:1']);
        expect(find.text('book-B'), findsWidgets);
        expect(find.text('book-A'), findsNothing);
        expect(find.textContaining('obsolete'), findsNothing);
      },
    );
  }
}
