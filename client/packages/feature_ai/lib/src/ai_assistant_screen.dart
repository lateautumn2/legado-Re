import 'package:design_system/design_system.dart';
import 'package:feature_ai/src/ai_floating_panel.dart';
import 'package:material_ui/material_ui.dart';

class AiAssistantScreen extends StatelessWidget {
  const AiAssistantScreen({
    super.key,
    required this.modelName,
  });

  final String modelName;

  @override
  Widget build(BuildContext context) {
    final bottomPadding = MediaQuery.paddingOf(context).bottom + 24;

    return ListView(
      padding: EdgeInsets.fromLTRB(20, 18, 20, bottomPadding),
      children: <Widget>[
        Text('AI 助手', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 2),
        Text(
          '极简悬浮卡片对话 - 支持阅读上下文与 MCP 工具调用',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 16),
        FloatingCard(
          child: AiFloatingPanel(
            modelName: modelName,
            compact: false,
          ),
        ),
      ],
    );
  }
}
