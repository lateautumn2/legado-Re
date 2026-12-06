import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';

class AiChatMessage {
  const AiChatMessage({
    required this.isUser,
    required this.content,
  });

  final bool isUser;
  final String content;
}

class AiFloatingPanel extends StatefulWidget {
  const AiFloatingPanel({
    super.key,
    required this.modelName,
    this.bookTitle,
    this.compact = true,
  });

  final String modelName;
  final String? bookTitle;
  final bool compact;

  @override
  State<AiFloatingPanel> createState() => _AiFloatingPanelState();
}

class _AiFloatingPanelState extends State<AiFloatingPanel> {
  final TextEditingController _promptController = TextEditingController();
  final List<AiChatMessage> _messages = <AiChatMessage>[
    const AiChatMessage(
      isUser: false,
      content: '你好，我是保留在重构版中的阅读 AI 助手，支持书架检索、章节总结与 MCP 工具调用。',
    ),
  ];

  @override
  void dispose() {
    _promptController.dispose();
    super.dispose();
  }

  void _sendPrompt() {
    final text = _promptController.text.trim();
    if (text.isEmpty) {
      return;
    }
    setState(() {
      _messages.add(AiChatMessage(isUser: true, content: text));
      _messages.add(
        AiChatMessage(
          isUser: false,
          content: '已记录问题：“$text”。完整流式对话与 MCP 工具链将在 M4 迁移接入。',
        ),
      );
      _promptController.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            MinimalPill(
              label: '模型 ${widget.modelName}',
              icon: Icons.auto_awesome_outlined,
              selected: true,
            ),
            const MinimalPill(
              label: 'MCP 工具就绪',
              icon: Icons.extension_outlined,
            ),
            if (widget.bookTitle != null)
              MinimalPill(
                label: '上下文: ${widget.bookTitle!}',
                icon: Icons.menu_book_outlined,
              ),
          ],
        ),
        const SizedBox(height: 14),
        ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: widget.compact ? 240 : 440,
          ),
          child: ListView.separated(
            shrinkWrap: true,
            itemCount: _messages.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final message = _messages[index];
              return Align(
                alignment: message.isUser
                    ? Alignment.centerRight
                    : Alignment.centerLeft,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: FloatingCard(
                    elevated: false,
                    backgroundColor: message.isUser
                        ? tokens.accentSoft
                        : tokens.cardSurfaceSubtle,
                    borderColor:
                        message.isUser ? tokens.accent : tokens.hairlineBorder,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    borderRadius: 14,
                    child: Text(
                      message.content,
                      style: TextStyle(
                        color: tokens.inkPrimary,
                        fontSize: 13.5,
                        height: 1.5,
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 14),
        FloatingCard(
          elevated: false,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          borderRadius: 16,
          child: Row(
            children: <Widget>[
              Expanded(
                child: TextField(
                  controller: _promptController,
                  onSubmitted: (_) => _sendPrompt(),
                  decoration: InputDecoration(
                    hintText: '输入阅读提问或总结指令',
                    hintStyle: TextStyle(color: tokens.inkMuted, fontSize: 13.5),
                    border: InputBorder.none,
                    isDense: true,
                  ),
                  style: TextStyle(color: tokens.inkPrimary, fontSize: 13.5),
                ),
              ),
              IconButton(
                onPressed: _sendPrompt,
                icon: Icon(
                  Icons.arrow_upward_rounded,
                  size: 18,
                  color: tokens.accent,
                ),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
