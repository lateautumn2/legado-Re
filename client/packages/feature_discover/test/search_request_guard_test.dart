import 'dart:async';

import 'package:feature_discover/feature_discover.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'repeated submit is ignored and a new query invalidates the previous job',
    (tester) async {
      final guards = <String, bool Function()>{};
      final requests = <String>[];
      final first = Completer<List<DiscoverSearchBook>>();
      final second = Completer<List<DiscoverSearchBook>>();
      await tester.pumpWidget(
        MaterialApp(
          home: SearchScreen(
            bookshelfBooks: const [],
            historyKeywords: const [],
            availableSources: const [],
            onRecordKeyword: (_) async {},
            onSearchWithGuard: (keyword, {sourceUrls, required keepRunning}) {
              guards[keyword] = keepRunning;
              requests.add(keyword);
              return keyword == 'old' ? first.future : second.future;
            },
          ),
        ),
      );

      Future<void> submit(String keyword) async {
        await tester.enterText(find.byType(TextField), keyword);
        await tester.testTextInput.receiveAction(TextInputAction.search);
        await tester.pump();
      }

      await submit('old');
      await submit('old');
      expect(requests, ['old']);
      expect(guards['old']!(), isTrue);

      await submit('new');
      expect(requests, ['old', 'new']);
      expect(guards['old']!(), isFalse);
      expect(guards['new']!(), isTrue);
      first.complete([]);
      second.complete([]);
      await tester.pumpAndSettle();
    },
  );
}
