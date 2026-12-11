import 'package:design_system/design_system.dart';
import 'package:feature_discover/feature_discover.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

DiscoverSearchBook _book(String name, String source, String path) =>
    DiscoverSearchBook(
      title: name,
      author: '作者',
      bookUrl: 'https://$source.example/$path',
      sourceUrl: 'https://$source.example',
      sourceName: source,
    );

void main() {
  test(
    'title normalization distinguishes identical and containing results',
    () {
      expect(classifyBookSearchTitle('《斗破 苍穹》', '斗破苍穹'), BookSearchMatch.exact);
      expect(
        classifyBookSearchTitle('Ｂｏｏｋ １', 'book 1'),
        BookSearchMatch.exact,
      );
      expect(
        classifyBookSearchTitle('斗破苍穹：番外篇', '斗破苍穹'),
        BookSearchMatch.contains,
      );
      expect(classifyBookSearchTitle('斗破苍空', '斗破苍穹'), BookSearchMatch.fuzzy);
    },
  );

  testWidgets(
    'search shows each source on a separate row and switches tabs locally',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final hits = [
        _book('斗破苍穹', '源一', 'book'),
        _book('斗破苍穹', '源二', 'book'),
        _book('斗破苍穹之番外', '源三', 'extra'),
        _book('斗破苍空', '源四', 'similar'),
      ];
      DiscoverSearchBook? opened;
      var searches = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: SearchScreen(
            bookshelfBooks: const [],
            historyKeywords: const [],
            availableSources: const [],
            onSearch: (_, {sourceUrls}) async {
              searches++;
              return hits;
            },
            onRecordKeyword: (_) async {},
            onOpenResult: (book) => opened = book,
          ),
        ),
      );

      await tester.enterText(find.byType(TextField), '斗破苍穹');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(find.byType(MinimalFlatTab), findsNWidgets(3));
      final exact = find.widgetWithText(MinimalFlatTab, '精准匹配');
      expect(tester.widget<MinimalFlatTab>(exact).count, '2');
      expect(find.text('源一'), findsOneWidget);
      expect(find.text('源二'), findsOneWidget);
      expect(find.text('源三'), findsNothing);
      expect(find.textContaining('个书源'), findsNothing);

      await tester.tap(find.text('源二'));
      expect(opened, same(hits[1]));
      await tester.tap(find.text('包含匹配'));
      await tester.pumpAndSettle();
      expect(find.text('源三'), findsOneWidget);
      expect(find.text('源一'), findsNothing);
      await tester.tap(find.text('模糊匹配'));
      await tester.pumpAndSettle();
      expect(find.text('源四'), findsOneWidget);
      expect(find.text('源三'), findsNothing);
      expect(searches, 1);
    },
  );
}
