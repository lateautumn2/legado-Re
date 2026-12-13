import 'package:design_system/design_system.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('long Chinese title fits a narrow thumbnail at 2x text scale', (
    tester,
  ) async {
    const title = '一部横跨山川海洋与星空的漫长幻想小说';
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: const Scaffold(
          body: Center(
            child: MinimalBookCover(
              title: title,
              author: '长篇小说作者',
              mediaLabel: 'EPUB',
              width: 42,
              height: 56,
              compact: true,
              local: true,
            ),
          ),
        ),
      ),
    );

    final cover = tester.getRect(find.byType(MinimalBookCover));
    final text = tester.getRect(find.text(title));
    expect(cover.contains(text.topLeft), isTrue);
    expect(cover.contains(text.bottomRight), isTrue);
    expect(
      tester.widget<Text>(find.text(title)).overflow,
      TextOverflow.ellipsis,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'network image remains above local fallback and failure adds no duplicate title',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Center(
              child: MinimalBookCover(
                title: '有封面的书',
                author: '',
                mediaLabel: 'TXT',
                coverUrl: 'https://example.invalid/cover.png',
                width: 90,
                height: 124,
                local: true,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<Image>(find.byType(Image)).image,
        isA<NetworkImage>(),
      );
      expect(find.text('有封面的书'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
