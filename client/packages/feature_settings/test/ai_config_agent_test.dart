import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:feature_settings/feature_settings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _AgentManageHarness extends StatefulWidget {
  const _AgentManageHarness({
    required this.initialSettings,
    required this.onSettingsChanged,
    this.onImportRemoteAgentMd,
  });

  final AppSettings initialSettings;
  final ValueChanged<AppSettings> onSettingsChanged;
  final Future<String> Function(String url)? onImportRemoteAgentMd;

  @override
  State<_AgentManageHarness> createState() => _AgentManageHarnessState();
}

class _AgentManageHarnessState extends State<_AgentManageHarness> {
  late AppSettings _settings;

  @override
  void initState() {
    super.initState();
    _settings = widget.initialSettings;
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      theme: AppTheme.build(ThemePreset.paperLight, AccentPreset.slateTeal),
      home: AgentManageScreen(
        settings: _settings,
        onUpdateSettings: (next) {
          setState(() => _settings = next);
          widget.onSettingsChanged(next);
        },
        onImportRemoteAgentMd: widget.onImportRemoteAgentMd,
      ),
    );
  }
}

void main() {
  testWidgets(
    'AiConfigScreen configures global spec via Select, omits bindings/MCP, and links to Agent management',
    (tester) async {
      var openAgentManageCalls = 0;
      const customAgent = AiAgentProfile(
        id: 'agent-custom',
        name: '精读考据.md',
        content: '# 精读考据',
      );
      var latest = const AppSettings(
        aiModel: 'gpt-4o',
        aiAgents: <AiAgentProfile>[customAgent],
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(ThemePreset.paperLight, AccentPreset.slateTeal),
          home: StatefulBuilder(
            builder: (context, setState) => AiConfigScreen(
              settings: latest,
              onUpdateSettings: (next) => setState(() => latest = next),
              onOpenAgentManage: () => openAgentManageCalls += 1,
            ),
          ),
        ),
      );

      // Per-model bindings and MCP server cards are removed; top-right links to Agent list.
      expect(find.text('Agent.md 列表'), findsNothing);
      expect(find.text('模型规范绑定'), findsNothing);
      expect(find.text('MCP 工具服务器'), findsNothing);

      await tester.tap(find.text('Agent 管理'));
      await tester.pumpAndSettle();
      expect(openAgentManageCalls, 1);

      // Encapsulated floating selector sits in a left-right MinimalSettingRow for 'Agent规范'.
      expect(find.text('长按搜索打开'), findsOneWidget);
      expect(find.text('Agent规范'), findsOneWidget);
      await tester.tap(find.text(AiAgentProfile.builtInDefault.name));
      await tester.pumpAndSettle();

      await tester.tap(find.text('精读考据.md').last);
      await tester.pumpAndSettle();
      expect(latest.defaultAiAgentId, 'agent-custom');
      expect(latest.resolveAgentForModel('gpt-4o').id, 'agent-custom');
    },
  );

  testWidgets(
    'AiConfigScreen displays Providers in SourceManageScreen list style with switch, edit, and more menu',
    (tester) async {
      var latest = const AppSettings(
        aiBaseUrl: 'https://legacy.example.com/v1',
        aiApiKey: 'sk-legacy',
        aiModel: 'legacy-model',
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(ThemePreset.paperLight, AccentPreset.slateTeal),
          home: StatefulBuilder(
            builder: (context, setState) => AiConfigScreen(
              settings: latest,
              onUpdateSettings: (next) => setState(() => latest = next),
              onFetchModels: (_, _) async => <String>['ds-chat', 'ds-r1'],
            ),
          ),
        ),
      );

      // Existing legacy credentials show as a source-style card row.
      expect(find.text('AI Provider 列表 (1)'), findsOneWidget);
      expect(find.text('legacy.example.com'), findsOneWidget);
      expect(find.text('当前启用'), findsOneWidget);

      // Adding a new provider preserves legacy as provider #1 and activates the new one.
      await tester.tap(find.text('新增'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextField, '配置名称'),
        'DeepSeek 节点',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'OpenAI 兼容 Base URL'),
        'https://api.deepseek.com/v1',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'API Key'),
        'sk-ds-123',
      );
      await tester.tap(find.text('获取模型列表'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ds-r1'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('保存配置'));
      await tester.pumpAndSettle();

      expect(find.text('AI Provider 列表 (2)'), findsOneWidget);
      expect(latest.aiProviders, hasLength(2));
      expect(latest.aiProviders[0].baseUrl, 'https://legacy.example.com/v1');
      expect(latest.aiProviders[1].name, 'DeepSeek 节点');
      expect(latest.aiBaseUrl, 'https://api.deepseek.com/v1');
      expect(latest.aiModel, 'ds-r1');

      // Toggle the first provider's row Switch to switch active provider.
      final rowSwitches = find.byType(Switch);
      // Index 0 is the global AI assistant toggle; index 1 is provider #0.
      await tester.ensureVisible(rowSwitches.at(1));
      await tester.tap(rowSwitches.at(1));
      await tester.pumpAndSettle();

      expect(latest.activeAiProviderId, latest.aiProviders[0].id);
      expect(latest.aiBaseUrl, 'https://legacy.example.com/v1');
      expect(latest.aiApiKey, 'sk-legacy');
      expect(latest.aiModel, 'legacy-model');

      // Delete provider #0 via the row 'more' menu.
      final moreBtns = find.byTooltip('Provider 更多操作');
      await tester.ensureVisible(moreBtns.first);
      await tester.tap(moreBtns.first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('删除'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, '删除'));
      await tester.pumpAndSettle();

      expect(latest.aiProviders, hasLength(1));
      expect(latest.aiBaseUrl, 'https://api.deepseek.com/v1');
      expect(latest.aiModel, 'ds-r1');
    },
  );

  testWidgets(
    'AgentManageScreen renders compact Agent.md cards without list details and supports built-in preview & remote/manual CRUD',
    (tester) async {
      const customId = 'agent-manual-1';
      var latest = const AppSettings(
        aiModel: 'gpt-4o',
        defaultAiAgentId: customId,
        aiAgents: <AiAgentProfile>[
          AiAgentProfile(
            id: customId,
            name: '预设自定义',
            content: '# 预设隐藏细节正文',
          ),
        ],
        modelAgentBindings: <String, String>{'gpt-4o': customId},
      );
      var remoteVersion = 1;

      await tester.pumpWidget(
        _AgentManageHarness(
          initialSettings: latest,
          onSettingsChanged: (next) => latest = next,
          onImportRemoteAgentMd: (url) async {
            expect(url, 'https://example.com/specs/scholar.md');
            final content = '# Scholar v$remoteVersion\nStrict citations.';
            remoteVersion += 1;
            return content;
          },
        ),
      );

      // Other settings & list content details are omitted; each item is a compact FloatingCard.
      expect(find.text('全局默认规范'), findsNothing);
      expect(find.text('模型规范绑定'), findsNothing);
      expect(find.text('Agent.md 列表'), findsOneWidget);
      expect(find.byType(FloatingCard), findsNWidgets(2));
      expect(find.text(AiAgentProfile.builtInDefault.name), findsOneWidget);
      expect(find.text('预设自定义'), findsOneWidget);
      expect(find.textContaining('预设隐藏细节正文'), findsNothing);
      expect(find.textContaining('字'), findsNothing);

      // Preview built-in Reading Re Agent.md content.
      await tester.tap(find.text('查看'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.textContaining('阅读 Re 内置 AI 阅读助手规范'),
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('关闭'));
      await tester.pumpAndSettle();

      // Add manual + remote Agent.md entries.
      await tester.tap(find.text('新增').first);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, '规范名称'),
        '剧情精读助手',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Agent.md Markdown 内容'),
        '# 剧情精读\n只根据已读内容梳理伏笔。',
      );
      await tester.tap(find.text('保存规范'));
      await tester.pumpAndSettle();
      expect(latest.aiAgents, hasLength(2));

      await tester.tap(find.text('新增').first);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, '远程 Agent.md 链接（可选）'),
        'https://example.com/specs/scholar.md',
      );
      await tester.tap(find.text('拉取链接'));
      await tester.pumpAndSettle();
      expect(find.text('已导入远程 Agent.md（30 字）'), findsOneWidget);
      await tester.tap(find.text('保存规范'));
      await tester.pumpAndSettle();
      expect(latest.aiAgents, hasLength(3));
      expect(latest.aiAgents[2].content, contains('Scholar v1'));

      // Refresh remote Agent.md in place.
      final refreshBtn = find.byTooltip('刷新远程规范');
      await tester.ensureVisible(refreshBtn);
      await tester.tap(refreshBtn);
      await tester.pumpAndSettle();
      expect(latest.aiAgents[2].content, contains('Scholar v2'));

      // Deleting an Agent.md clears matching defaultAiAgentId and model bindings.
      final deleteBtns = find.byTooltip('删除规范');
      await tester.ensureVisible(deleteBtns.first);
      await tester.tap(deleteBtns.first);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, '删除'));
      await tester.pumpAndSettle();

      expect(latest.defaultAiAgentId, isNull);
      expect(latest.modelAgentBindings, isEmpty);
      expect(
        latest.resolveAgentForModel('gpt-4o').id,
        AiAgentProfile.builtInDefaultId,
      );
    },
  );
}
