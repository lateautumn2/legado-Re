import 'dart:async';

import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:feature_bookshelf/feature_bookshelf.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const books = [
    Book(id: 'b', title: 'Bravo', author: '', mediaType: BookMediaType.text),
    Book(id: 'a', title: 'Alpha', author: '', mediaType: BookMediaType.text),
    Book(
      id: 'local',
      title: 'Local',
      author: '',
      mediaType: BookMediaType.text,
      isLocal: true,
    ),
  ];

  for (final layout in const [BookshelfLayout.grid, BookshelfLayout.list]) {
    testWidgets('only the active book shows a top-right loader ($layout)', (
      tester,
    ) async {
      final first = Completer<void>();
      final second = Completer<void>();
      var requested = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BookshelfScreen(
              books: books,
              userGroups: const [],
              layout: layout,
              sort: BookshelfSort.titleAsc,
              onOpenBook: (_) {},
              onOpenBookInfo: (_) {},
              onToggleLayout: () {},
              onChangeSort: (_) {},
              onRefreshAllToc: (ordered, setActive) async {
                requested = ordered.map((book) => book.id).toList();
                await setActive('a');
                await first.future;
                await setActive('b');
                await second.future;
                await setActive(null);
                return const TocRefreshReport(succeeded: 2);
              },
            ),
          ),
        ),
      );
      Finder badge(String id) =>
          find.byKey(ValueKey<(String, String)>(('toc-refresh', id)));
      await tester.drag(find.byType(CustomScrollView), const Offset(0, 430));
      for (var i = 0; i < 10 && badge('a').evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 40));
      }
      expect(requested, ['a', 'b']);
      expect(badge('a'), findsOneWidget);
      expect(badge('b'), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      final card = find
          .ancestor(of: badge('a'), matching: find.byType(FloatingCard))
          .first;
      final bounds = tester.getRect(card);
      final loader = tester.getCenter(badge('a'));
      expect(bounds.right - loader.dx, inInclusiveRange(0, 36));
      expect(loader.dy - bounds.top, inInclusiveRange(0, 36));

      first.complete();
      await tester.pump();
      await tester.pump();
      expect(badge('a'), findsNothing);
      expect(badge('b'), findsOneWidget);
      expect(badge('local'), findsNothing);

      second.complete();
      await tester.pumpAndSettle();
      expect(badge('b'), findsNothing);
      expect(find.text('目录检查完成：2 本成功'), findsOneWidget);
    });
  }
}
