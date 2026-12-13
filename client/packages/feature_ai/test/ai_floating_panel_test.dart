import 'package:feature_ai/feature_ai.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('reader AI only shows model and book in the header', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: AiFloatingPanel(
              modelName: 'reader-model',
              compact: true,
              readerPresentation: true,
              bookTitle: '当前小说',
              chapterTitle: '第一章',
              readingContext: '阅读片段',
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

  testWidgets('standalone AI has a clean header and history control', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: AiAssistantScreen(modelName: 'center-model')),
    );
    expect(find.text('center-model'), findsOneWidget);
    expect(find.textContaining('我是阅读 Re AI 助手'), findsOneWidget);
    expect(find.text('内置工具就绪'), findsNothing);
    expect(find.byTooltip('AI 设置'), findsNothing);
    expect(find.text('配置 AI'), findsNothing);
    await tester.tap(find.byTooltip('历史对话'));
    await tester.pumpAndSettle();
    expect(find.text('暂无历史对话'), findsOneWidget);
    await tester.tap(find.text('新建对话'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '要删除的对话');
    await tester.tap(find.text('发送'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('历史对话'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('删除对话'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    expect(find.text('要删除的对话'), findsNothing);
    await tester.tap(find.byTooltip('历史对话'));
    await tester.pumpAndSettle();
    expect(find.text('暂无历史对话'), findsOneWidget);
  });
}
