import 'dart:async';

import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:feature_ai/src/ai_chat_service.dart';
import 'package:feature_ai/src/ai_models.dart';
import 'package:material_ui/material_ui.dart';

class AiFloatingPanel extends StatefulWidget {
  const AiFloatingPanel({
    super.key,
    required this.modelName,
    this.compact = false,
    this.readerPresentation = false,
    this.bookTitle,
    this.chapterTitle,
    this.readingContext,
    this.settings,
    this.chatService,
    this.resolveTools,
    this.onOpenAiConfig,
  });

  final String modelName;
  final bool compact;
  final bool readerPresentation;
  final String? bookTitle;
  final String? chapterTitle;
  final String? readingContext;
  final AppSettings? settings;
  final AiChatService? chatService;
  final Future<List<AiToolDefinition>> Function()? resolveTools;
  final VoidCallback? onOpenAiConfig;

  @override
  State<AiFloatingPanel> createState() => _AiFloatingPanelState();
}

class _AiFloatingPanelState extends State<AiFloatingPanel> {
  final TextEditingController _promptController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  final List<AiChatMessage> _messages = <AiChatMessage>[
    const AiChatMessage(
      id: 'welcome',
      role: AiRole.assistant,
      content: '你好，我是阅读R AI 助手。你可以让我总结章节、分析人物关系，或调用书架与书源工具帮你找书。',
    ),
  ];

  StreamSubscription<AiStreamEvent>? _streamSub;
  bool _streaming = false;
  String? _statusBanner;

  @override
  void dispose() {
    unawaited(_streamSub?.cancel());
    _promptController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        unawaited(
          _scrollController.animateTo(
            _scrollController.position.maxScrollExtent,
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
          ),
        );
      }
    });
  }

  String _buildSystemPrompt() {
    final buffer = StringBuffer('你是阅读 Re 的内置 AI 阅读助手，回答简洁清晰、中文优先。');
    if (widget.bookTitle != null && widget.bookTitle!.trim().isNotEmpty) {
      buffer.write('\n当前阅读书籍：《${widget.bookTitle!.trim()}》');
    }
    if (widget.chapterTitle != null && widget.chapterTitle!.trim().isNotEmpty) {
      buffer.write('\n当前章节：${widget.chapterTitle!.trim()}');
    }
    if (widget.readingContext != null &&
        widget.readingContext!.trim().isNotEmpty) {
      final raw = widget.readingContext!.trim();
      final clipped = raw.length > 2600 ? raw.substring(0, 2600) : raw;
      buffer.write('\n以下是当前章节片段供参考：\n$clipped');
    }
    return buffer.toString();
  }

  Future<void> _send([String? presetPrompt]) async {
    if (_streaming) {
      return;
    }
    final text = (presetPrompt ?? _promptController.text).trim();
    if (text.isEmpty) {
      return;
    }

    if (presetPrompt == null) {
      _promptController.clear();
    }

    final now = DateTime.now().millisecondsSinceEpoch;
    final userMsg = AiChatMessage(
      id: 'user_$now',
      role: AiRole.user,
      content: text,
      createdAtMs: now,
    );

    final settings = widget.settings;
    final service = widget.chatService;
    final baseUrl = settings?.aiBaseUrl.trim() ?? '';
    final apiKey = settings?.aiApiKey.trim() ?? '';
    final activeModel = (settings?.aiModel.trim().isNotEmpty ?? false)
        ? settings!.aiModel.trim()
        : widget.modelName;

    if (service == null || baseUrl.isEmpty || apiKey.isEmpty) {
      setState(() {
        _messages.add(userMsg);
        _messages.add(
          AiChatMessage(
            id: 'unconfigured_$now',
            role: AiRole.assistant,
            content: widget.readerPresentation || widget.onOpenAiConfig == null
                ? '尚未配置 OpenAI 兼容服务或 API Key。\n请到「设置 → AI 设置」填写 Base URL、API Key 与模型。'
                : '尚未配置 OpenAI 兼容服务或 API Key。\n请点击上方「配置 AI」填写 Base URL、API Key 与模型后即可开启流式对话与 MCP 工具调用。',
            createdAtMs: now + 1,
          ),
        );
      });
      _scrollToBottom();
      return;
    }

    final assistantId = 'assistant_$now';
    setState(() {
      _messages.add(userMsg);
      _messages.add(
        AiChatMessage(
          id: assistantId,
          role: AiRole.assistant,
          content: '',
          createdAtMs: now + 1,
        ),
      );
      _streaming = true;
      _statusBanner = '正在思考...';
    });
    _scrollToBottom();

    var resolvedTools = const <AiToolDefinition>[];
    if (widget.resolveTools != null) {
      try {
        resolvedTools = await widget.resolveTools!();
      } catch (_) {
        resolvedTools = const <AiToolDefinition>[];
      }
    }

    final history = _messages
        .where((m) => m.id != 'welcome' && m.id != assistantId)
        .toList(growable: false);

    final stream = service.streamChat(
      baseUrl: baseUrl,
      apiKey: apiKey,
      model: activeModel,
      history: history,
      systemPrompt: _buildSystemPrompt(),
      tools: resolvedTools,
    );

    await _streamSub?.cancel();
    _streamSub = stream.listen(
      (event) {
        if (!mounted) {
          return;
        }
        setState(() {
          if (event.statusMessage != null) {
            _statusBanner = event.statusMessage;
          }
          if (event.deltaText.isNotEmpty) {
            final idx = _messages.indexWhere((m) => m.id == assistantId);
            if (idx >= 0) {
              final prev = _messages[idx];
              _messages[idx] = prev.copyWith(
                content: '${prev.content}${event.deltaText}',
              );
            }
          }
          if (event.error != null) {
            final idx = _messages.indexWhere((m) => m.id == assistantId);
            if (idx >= 0) {
              final prev = _messages[idx];
              final prefix = prev.content.isEmpty ? '' : '${prev.content}\n\n';
              _messages[idx] = prev.copyWith(
                content: '$prefix请求失败: ${event.error}',
              );
            }
            _streaming = false;
            _statusBanner = null;
          }
          if (event.isDone) {
            _streaming = false;
            _statusBanner = null;
          }
        });
        _scrollToBottom();
      },
      onError: (Object error) {
        if (!mounted) {
          return;
        }
        setState(() {
          final idx = _messages.indexWhere((m) => m.id == assistantId);
          if (idx >= 0) {
            _messages[idx] = _messages[idx].copyWith(content: '流式连接异常: $error');
          }
          _streaming = false;
          _statusBanner = null;
        });
      },
      onDone: () {
        if (mounted) {
          setState(() {
            _streaming = false;
            _statusBanner = null;
          });
        }
      },
    );
  }

  Future<void> _stopStreaming() async {
    await _streamSub?.cancel();
    _streamSub = null;
    if (mounted) {
      setState(() {
        _streaming = false;
        _statusBanner = null;
      });
    }
  }

  void _clearConversation() {
    if (_streaming) {
      return;
    }
    setState(() {
      _messages
        ..clear()
        ..add(
          const AiChatMessage(
            id: 'welcome',
            role: AiRole.assistant,
            content: '对话已清空，请问需要协助处理什么内容？',
          ),
        );
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final hasConfig =
        (widget.settings?.aiBaseUrl.trim().isNotEmpty ?? false) &&
        (widget.settings?.aiApiKey.trim().isNotEmpty ?? false);
    final mcpCount =
        widget.settings?.mcpServers.where((s) => s.enabled).length ?? 0;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            MinimalPill(
              label: widget.modelName,
              icon: Icons.auto_awesome_outlined,
              selected: true,
            ),
            if (!widget.readerPresentation)
              MinimalPill(
                label: mcpCount > 0 ? 'MCP ($mcpCount)' : '内置工具就绪',
                icon: Icons.extension_outlined,
              ),
            if (widget.bookTitle != null && widget.bookTitle!.isNotEmpty)
              MinimalPill(
                label: '《${widget.bookTitle!}》',
                icon: Icons.menu_book_outlined,
              ),
            if (!widget.readerPresentation && widget.onOpenAiConfig != null)
              MinimalPill(
                label: hasConfig ? 'AI 设置' : '配置 AI',
                icon: Icons.tune_rounded,
                selected: !hasConfig,
                onTap: widget.onOpenAiConfig,
              ),
            if (!widget.readerPresentation &&
                _messages.length > 1 &&
                !_streaming)
              MinimalPill(
                label: '清空对话',
                icon: Icons.delete_sweep_outlined,
                onTap: _clearConversation,
              ),
          ],
        ),
        if (_statusBanner != null) ...<Widget>[
          const SizedBox(height: 10),
          Row(
            children: <Widget>[
              SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: tokens.accent,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _statusBanner!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: tokens.accent, fontSize: 12),
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 12),
        ConstrainedBox(
          constraints: BoxConstraints(maxHeight: widget.compact ? 250 : 410),
          child: ListView.separated(
            controller: _scrollController,
            shrinkWrap: true,
            itemCount: _messages.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final message = _messages[index];
              final isUser = message.role == AiRole.user;
              final display = message.content.isEmpty && _streaming
                  ? '正在生成回复...'
                  : message.content;

              return Align(
                alignment: isUser
                    ? Alignment.centerRight
                    : Alignment.centerLeft,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: FloatingCard(
                    elevated: false,
                    backgroundColor: isUser
                        ? tokens.accentSoft
                        : tokens.cardSurfaceSubtle,
                    borderColor: isUser ? tokens.accent : tokens.hairlineBorder,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    borderRadius: 14,
                    child: isUser
                        ? SelectableText(
                            display,
                            style: TextStyle(
                              color: tokens.inkPrimary,
                              fontSize: 13.5,
                              height: 1.5,
                            ),
                          )
                        : IntrinsicHeight(
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: <Widget>[
                                Container(
                                  width: 2,
                                  decoration: BoxDecoration(
                                    color: tokens.accent,
                                    borderRadius: BorderRadius.circular(2),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Flexible(
                                  child: SelectableText(
                                    display,
                                    style: TextStyle(
                                      color: tokens.inkPrimary,
                                      fontSize: 13.5,
                                      height: 1.55,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: widget.readingContext != null
              ? <Widget>[
                  MinimalPill(
                    label: '总结本章',
                    onTap: _streaming
                        ? null
                        : () => unawaited(_send('请简明总结当前章节核心情节。')),
                  ),
                  MinimalPill(
                    label: '人物关系',
                    onTap: _streaming
                        ? null
                        : () => unawaited(_send('梳理当前片段涉及的主要人物与关系。')),
                  ),
                  MinimalPill(
                    label: '细读解读',
                    onTap: _streaming
                        ? null
                        : () => unawaited(_send('赏析当前章节的伏笔与写作细节。')),
                  ),
                ]
              : <Widget>[
                  MinimalPill(
                    label: '推荐书架好书',
                    onTap: _streaming
                        ? null
                        : () => unawaited(_send('查看我的书架并结合阅读进度给出阅读建议。')),
                  ),
                  MinimalPill(
                    label: '本周阅读统计',
                    onTap: _streaming
                        ? null
                        : () => unawaited(_send('查询我的近期阅读记录并做简短复盘。')),
                  ),
                  MinimalPill(
                    label: '搜书',
                    onTap: _streaming
                        ? null
                        : () => unawaited(_send('帮我搜索一部评分高的科幻小说并列出结果。')),
                  ),
                ],
        ),
        const SizedBox(height: 12),
        Row(
          children: <Widget>[
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 2,
                ),
                decoration: BoxDecoration(
                  color: tokens.cardSurfaceSubtle,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: tokens.hairlineBorder,
                    width: tokens.hairlineWidth,
                  ),
                ),
                child: TextField(
                  controller: _promptController,
                  minLines: 1,
                  maxLines: 3,
                  onSubmitted: (_) => unawaited(_send()),
                  decoration: InputDecoration(
                    hintText: '输入阅读问题、MCP 指令或书源查询...',
                    hintStyle: TextStyle(color: tokens.inkMuted, fontSize: 13),
                    border: InputBorder.none,
                  ),
                  style: TextStyle(color: tokens.inkPrimary, fontSize: 13.5),
                ),
              ),
            ),
            const SizedBox(width: 8),
            if (widget.readerPresentation &&
                _messages.length > 1 &&
                !_streaming)
              IconButton(
                tooltip: '清空对话',
                onPressed: _clearConversation,
                icon: const Icon(Icons.delete_sweep_outlined),
              ),
            MinimalPill(
              label: _streaming ? '停止' : '发送',
              icon: _streaming ? Icons.stop_rounded : Icons.send_rounded,
              selected: true,
              onTap: _streaming
                  ? () => unawaited(_stopStreaming())
                  : () => unawaited(_send()),
            ),
          ],
        ),
      ],
    );
  }
}
