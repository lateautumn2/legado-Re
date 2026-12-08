import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:feature_ai/src/ai_chat_service.dart';
import 'package:feature_ai/src/ai_floating_panel.dart';
import 'package:feature_ai/src/ai_models.dart';
import 'package:material_ui/material_ui.dart';

class AiAssistantScreen extends StatelessWidget {
  const AiAssistantScreen({
    super.key,
    required this.modelName,
    this.settings,
    this.chatService,
    this.resolveTools,
    this.onOpenSettings,
  });

  final String modelName;
  final AppSettings? settings;
  final AiChatService? chatService;
  final Future<List<AiToolDefinition>> Function()? resolveTools;
  final VoidCallback? onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Scaffold(
      backgroundColor: tokens.canvasBg,
      appBar: AppBar(
        title: const Text('AI 阅读助手'),
        actions: <Widget>[
          if (onOpenSettings != null)
            IconButton(
              tooltip: 'AI 设置',
              onPressed: onOpenSettings,
              icon: const Icon(Icons.tune_rounded),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
        children: <Widget>[
          const MinimalSectionHeader(
            title: '伴读与工具调用',
            subtitle: '流式对话 - 内置书架/统计工具 - MCP 扩展',
          ),
          const SizedBox(height: 12),
          FloatingCard(
            child: AiFloatingPanel(
              modelName: modelName,
              compact: false,
              settings: settings,
              chatService: chatService,
              resolveTools: resolveTools,
              onOpenAiConfig: onOpenSettings,
            ),
          ),
        ],
      ),
    );
  }
}
