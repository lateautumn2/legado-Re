import 'package:feature_ai/feature_ai.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('reader AI only shows model and book in the header', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: AiFloatingPanel(
              modelName: 'reader-model',
              compact: true,
              readerPresentation: true,
              bookTitle: '当前小说',
              chapterTitle: '第一章',
              readingContext: '阅读片段',
              onOpenAiConfig: () => fail('Reader settings shortcut was tapped'),
            ),
          ),
        ),
      ),
    );

    expect(find.text('reader-model'), findsOneWidget);
    expect(find.text('《当前小说》'), findsOneWidget);
    expect(find.text('内置工具就绪'), findsNothing);
    expect(find.text('AI 设置'), findsNothing);
    expect(find.text('配置 AI'), findsNothing);
    expect(find.byType(TextField), findsOneWidget);

    await tester.enterText(find.byType(TextField), '一句话总结本章');
    await tester.tap(find.text('发送'));
    await tester.pumpAndSettle();
    expect(find.text('一句话总结本章'), findsOneWidget);
    expect(find.textContaining('「设置 → AI 设置」'), findsOneWidget);
    expect(find.byTooltip('清空对话'), findsOneWidget);
    await tester.tap(find.byTooltip('清空对话'));
    await tester.pumpAndSettle();
    expect(find.text('一句话总结本章'), findsNothing);
  });

  testWidgets('standalone AI keeps readiness and settings shortcut', (
    tester,
  ) async {
    var opened = false;
    await tester.pumpWidget(
      MaterialApp(
        home: AiAssistantScreen(
          modelName: 'center-model',
          onOpenSettings: () => opened = true,
        ),
      ),
    );
    expect(find.text('内置工具就绪'), findsOneWidget);
    expect(find.byTooltip('AI 设置'), findsOneWidget);
    expect(find.text('配置 AI'), findsOneWidget);
    await tester.tap(find.byTooltip('AI 设置'));
    expect(opened, isTrue);
  });
}
