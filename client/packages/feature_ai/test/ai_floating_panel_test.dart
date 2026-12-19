import 'package:core_domain/core_domain.dart';
import 'package:core_network/core_network.dart';
import 'package:feature_ai/feature_ai.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _CapturingAiChatService extends AiChatService {
  _CapturingAiChatService() : super(httpClient: _NoopHttp());

  String? lastSystemPrompt;
  String? lastModel;
  List<AiChatMessage> lastHistory = const <AiChatMessage>[];

  @override
  Stream<AiStreamEvent> streamChat({
    required String baseUrl,
    required String apiKey,
    required String model,
    required List<AiChatMessage> history,
    String? systemPrompt,
    List<AiToolDefinition> tools = const <AiToolDefinition>[],
    int maxToolRounds = 5,
    void Function(void Function())? onAbortReady,
  }) async* {
    lastModel = model;
    lastSystemPrompt = systemPrompt;
    lastHistory = history;
    yield const AiStreamEvent(deltaText: '已收到');
    yield const AiStreamEvent(isDone: true);
  }
}

class _NoopHttp implements HttpClientPort {
  @override
  Future<NetworkResponse> send(NetworkRequest request) async {
    return const NetworkResponse(statusCode: 200, body: '{}');
  }
}

void main() {
  testWidgets('reader AI omits model, agent, and book pills in the header', (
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

    expect(find.text('reader-model'), findsNothing);
    expect(find.text('《当前小说》'), findsNothing);
    expect(find.text(AiAgentProfile.builtInDefault.name), findsNothing);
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
    expect(find.text('center-model'), findsNothing);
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

  testWidgets('AI resolves bound Agent.md system prompt cleanly without header pills', (
    tester,
  ) async {
    final chatService = _CapturingAiChatService();
    const agentA = AiAgentProfile(
      id: 'a1',
      name: '细读助手.md',
      content: '# 细读 Agent\n只分析文学修辞与伏笔。',
    );
    const agentB = AiAgentProfile(
      id: 'a2',
      name: '推理侦探.md',
      content: '# 推理 Agent\n只梳理时间线与不在场证明。',
    );
    var settings = const AppSettings(
      aiBaseUrl: 'https://api.example.com/v1',
      aiApiKey: 'sk-test',
      aiModel: 'model-a',
      aiAgents: <AiAgentProfile>[agentA, agentB],
      modelAgentBindings: <String, String>{
        'model-a': 'a1',
        'model-b': 'a2',
      },
    );

    late StateSetter updateHost;
    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) {
            updateHost = setState;
            return Scaffold(
              body: SingleChildScrollView(
                child: AiFloatingPanel(
                  modelName: settings.aiModel,
                  settings: settings,
                  chatService: chatService,
                ),
              ),
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('model-a'), findsNothing);
    expect(find.text('细读助手.md'), findsNothing);

    await tester.enterText(find.byType(TextField), '分析这章');
    await tester.tap(find.text('发送'));
    await tester.pumpAndSettle();
    expect(chatService.lastModel, 'model-a');
    expect(chatService.lastSystemPrompt, startsWith('# 细读 Agent'));

    updateHost(() => settings = settings.copyWith(aiModel: 'model-b'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '再分析一次');
    await tester.tap(find.text('发送'));
    await tester.pumpAndSettle();
    expect(chatService.lastModel, 'model-b');
    expect(chatService.lastSystemPrompt, startsWith('# 推理 Agent'));
  });

  testWidgets(
    'reader AI keeps Agent.md pure in system prompt and passes entire chapter in user context',
    (tester) async {
      final chatService = _CapturingAiChatService();
      final longMiddle = '甲' * 3500;
      final fullChapter = '章节开头标志：$longMiddle：章节结尾彩蛋。';
      const customAgent = AiAgentProfile(
        id: 'custom-1',
        name: 'PureAgent',
        content: '# Pure Agent\nFollow instructions strictly.',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: AiFloatingPanel(
                modelName: 'reader-model',
                compact: true,
                readerPresentation: true,
                bookTitle: '测试长章',
                chapterTitle: '第十章',
                readingContext: fullChapter,
                settings: const AppSettings(
                  aiBaseUrl: 'https://api.example.com/v1',
                  aiApiKey: 'sk-test',
                  aiModel: 'reader-model',
                  aiAgents: <AiAgentProfile>[customAgent],
                  defaultAiAgentId: 'custom-1',
                ),
                chatService: chatService,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), '总结本章结尾');
      await tester.tap(find.text('发送'));
      await tester.pumpAndSettle();

      expect(chatService.lastSystemPrompt, customAgent.content);
      expect(chatService.lastSystemPrompt, isNot(contains('章节开头标志：')));
      expect(chatService.lastHistory, hasLength(1));
      final sentUser = chatService.lastHistory.single;
      expect(sentUser.content, '总结本章结尾');
      expect(sentUser.attachments, hasLength(1));
      final txtAttachment = sentUser.attachments.single;
      expect(txtAttachment.filename, '测试长章_第十章.txt');
      expect(txtAttachment.content, contains('章节开头标志：'));
      expect(txtAttachment.content, contains('：章节结尾彩蛋。'));
      final openAiUser = sentUser.toOpenAiJson();
      final parts = openAiUser['content'] as List<Object?>;
      expect(parts, hasLength(2));
      expect((parts[1] as Map)['type'], 'file');
      expect(
        ((parts[1] as Map)['file'] as Map)['file_data'],
        startsWith('data:text/plain;base64,'),
      );
      expect(find.text('总结本章结尾'), findsOneWidget);
    },
  );
}
