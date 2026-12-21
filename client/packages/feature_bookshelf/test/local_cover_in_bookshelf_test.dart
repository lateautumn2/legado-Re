import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:feature_bookshelf/feature_bookshelf.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const title = '一部横跨山川海洋与星空的漫长幻想小说';
  const local = Book(
    id: 'local',
    title: title,
    author: '长篇小说作者',
    mediaType: BookMediaType.epub,
    isLocal: true,
  );
  const network = Book(
    id: 'network',
    title: '在线小说',
    author: '',
    mediaType: BookMediaType.text,
  );

  for (final layout in BookshelfLayout.values) {
    testWidgets(
      'shelf renders cloth artwork for both local and online books without covers ($layout)',
      (tester) async {
        tester.view.physicalSize = const Size(320, 620);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(1.5)),
              child: child!,
            ),
            home: Scaffold(
              body: BookshelfScreen(
                books: const [local, network],
                userGroups: const [],
                layout: layout,
                sort: BookshelfSort.titleAsc,
                onOpenBook: (_) {},
                onOpenBookInfo: (_) {},
                onToggleLayout: () {},
                onChangeSort: (_) {},
              ),
            ),
          ),
        );
        final covers = tester.widgetList<MinimalBookCover>(
          find.byType(MinimalBookCover),
        );
        expect(
          covers.where((cover) => cover.title == title && cover.local),
          isNotEmpty,
        );
        expect(
          covers.where((cover) => cover.title == network.title && !cover.local),
          isNotEmpty,
        );
        for (final book in [local, network]) {
          final cover = find.byWidgetPredicate(
            (widget) =>
                widget is MinimalBookCover && widget.title == book.title,
          );
          final artwork = find.descendant(
            of: cover,
            matching: find.byWidgetPredicate(
              (widget) => widget is CustomPaint && widget.painter != null,
            ),
          );
          expect(artwork, findsWidgets);
        }
        expect(tester.takeException(), isNull);
      },
    );
  }
}
