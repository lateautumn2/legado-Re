import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:feature_ai/src/ai_chat_service.dart';
import 'package:feature_ai/src/ai_conversation_history.dart';
import 'package:feature_ai/src/ai_floating_panel.dart';
import 'package:feature_ai/src/ai_models.dart';
import 'package:material_ui/material_ui.dart';

class AiAssistantScreen extends StatefulWidget {
  const AiAssistantScreen({
    super.key,
    required this.modelName,
    this.settings,
    this.chatService,
    this.resolveTools,
    this.history,
    this.onSelectModel,
    this.onOpenAgentManage,
  });

  final String modelName;
  final AppSettings? settings;
  final AiChatService? chatService;
  final Future<List<AiToolDefinition>> Function()? resolveTools;
  final AiConversationHistory? history;
  final ValueChanged<String>? onSelectModel;
  final VoidCallback? onOpenAgentManage;

  @override
  State<AiAssistantScreen> createState() => _AiAssistantScreenState();
}

class _AiAssistantScreenState extends State<AiAssistantScreen> {
  final _panel = GlobalKey<AiFloatingPanelState>();
  final _fallbackHistory = InMemoryAiConversationHistory();

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Scaffold(
      backgroundColor: tokens.canvasBg,
      appBar: AppBar(
        title: const Text('AI 阅读助手'),
        actions: <Widget>[
          if (widget.onOpenAgentManage != null)
            IconButton(
              tooltip: 'Agent.md 管理',
              onPressed: widget.onOpenAgentManage,
              icon: const Icon(Icons.description_outlined),
            ),
          IconButton(
            tooltip: '历史对话',
            onPressed: () => _panel.currentState?.openHistory(),
            icon: const Icon(Icons.history_rounded),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
        children: <Widget>[
          FloatingCard(
            child: AiFloatingPanel(
              key: _panel,
              modelName: widget.modelName,
              settings: widget.settings,
              chatService: widget.chatService,
              resolveTools: widget.resolveTools,
              history: widget.history ?? _fallbackHistory,
              onSelectModel: widget.onSelectModel,
            ),
          ),
        ],
      ),
    );
  }
}
