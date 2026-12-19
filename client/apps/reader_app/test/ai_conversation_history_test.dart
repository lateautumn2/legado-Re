import 'package:core_domain/core_domain.dart';
import 'package:core_network/core_network.dart';
import 'package:core_storage/core_storage.dart';
import 'package:feature_ai/feature_ai.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reader_app/app/ai_conversation_store.dart';
import 'package:reader_app/app/legado_app.dart';
import 'package:reader_app/app/providers.dart';

class _NoNetwork implements HttpClientPort {
  @override
  Future<NetworkResponse> send(NetworkRequest request) =>
      throw StateError('The test should not make network requests');
}

class _TestAiService extends AiChatService {
  _TestAiService() : super(httpClient: _NoNetwork());

  final requests = <List<String>>[];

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
    requests.add(history.map((message) => message.content).toList());
    yield const AiStreamEvent(deltaText: '本地测试回复');
    yield const AiStreamEvent(isDone: true);
  }
}

void main() {
  testWidgets(
    'AI route restores history after app restart and resumes the model context',
    (tester) async {
      tester.view.physicalSize = const Size(420, 880);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final db = LegadoDatabase.openInMemory();
      addTearDown(db.dispose);
      final ai = _TestAiService();
      Future<void> boot() async {
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              databaseProvider.overrideWithValue(db),
              aiChatServiceProvider.overrideWithValue(ai),
              initialSettingsProvider.overrideWithValue(
                const AppSettings(
                  aiBaseUrl: 'https://local.test',
                  aiApiKey: 'test-placeholder',
                  aiModel: 'test-model',
                ),
              ),
            ],
            child: const LegadoApp(),
          ),
        );
        await tester.pumpAndSettle();
        await tester.longPress(find.byIcon(Icons.search_rounded));
        await tester.pumpAndSettle();
      }

      Future<void> send(String text) async {
        await tester.enterText(find.byType(TextField), text);
        await tester.tap(find.text('发送'));
        await tester.pumpAndSettle();
      }

      await boot();
      await send('整理这一章');
      expect(ai.requests.single, ['整理这一章']);
      expect(find.text('本地测试回复'), findsOneWidget);
      expect(SqliteAiConversationHistory(db).readAll().single.title, '整理这一章');

      await boot();
      expect(find.text('本地测试回复'), findsNothing);
      await tester.tap(find.byTooltip('历史对话'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('整理这一章'));
      await tester.pumpAndSettle();
      expect(find.text('本地测试回复'), findsOneWidget);

      await send('接着分析作者伏笔');
      expect(ai.requests.last, ['整理这一章', '本地测试回复', '接着分析作者伏笔']);
      expect(
        SqliteAiConversationHistory(db).readAll().single.messages,
        hasLength(4),
      );

      await tester.tap(find.byTooltip('历史对话'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('新建对话'));
      await tester.pumpAndSettle();
      expect(find.text('本地测试回复'), findsNothing);
      await send('推荐别的书');
      expect(ai.requests.last, ['推荐别的书']);
      expect(SqliteAiConversationHistory(db).readAll(), hasLength(2));
    },
  );
}
