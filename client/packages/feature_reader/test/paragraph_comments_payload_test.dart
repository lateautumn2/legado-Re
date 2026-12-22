import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:feature_reader/feature_reader.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('resolveParagraphCommentUrl', () {
    test('keeps absolute http/https urls untouched', () {
      expect(
        resolveParagraphCommentUrl(
          'https://book.example.com/list',
          'https://cdn.example.com/get_para_review?para=0',
        ),
        'https://cdn.example.com/get_para_review?para=0',
      );
    });

    test('resolves relative url against source url without fragment', () {
      expect(
        resolveParagraphCommentUrl(
          'https://book.example.com/api/index#qysg',
          '/get_para_review?para=2',
        ),
        'https://book.example.com/get_para_review?para=2',
      );
    });

    test('returns null for empty or non-http urls', () {
      expect(resolveParagraphCommentUrl('https://book.example.com', ''), isNull);
      expect(resolveParagraphCommentUrl('', 'javascript:void(0)'), isNull);
    });
  });

  testWidgets('showParagraphCommentsSheet embeds original webpage builder', (
    tester,
  ) async {
    String? receivedUrl;
    String? receivedTitle;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(
          ThemePreset.paperLight,
          AccentPreset.values.first,
        ),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () {
                showParagraphCommentsSheet(
                  context: context,
                  paragraphText: '这是一段正文示例',
                  marker: const ParagraphCommentMarker(
                    label: '99+',
                    action:
                        '{"js":"showCmt(\'/get_para_review?para=0\',\'番茄\',\'段评\')"}',
                  ),
                  sourceUrl: 'https://book.example.com/home#qysg',
                  webViewBuilder: (_, url, title, _, _) {
                    receivedUrl = url;
                    receivedTitle = title;
                    return const Text('embedded-webview-placeholder');
                  },
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(receivedUrl, 'https://book.example.com/get_para_review?para=0');
    expect(receivedTitle, '段评');
    expect(find.text('段评 · 99+'), findsNothing);
    expect(find.text('这是一段正文示例'), findsNothing);
    expect(find.text('embedded-webview-placeholder'), findsOneWidget);

    // Tapping blank space above the bottom popup dismisses it.
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.text('embedded-webview-placeholder'), findsNothing);
  });
}
