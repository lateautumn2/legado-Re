import 'dart:async';

import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:feature_ai/src/ai_chat_service.dart';
import 'package:feature_ai/src/ai_conversation_history.dart';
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
    this.history,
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
  final AiConversationHistory? history;

  @override
  AiFloatingPanelState createState() => AiFloatingPanelState();
}

class AiFloatingPanelState extends State<AiFloatingPanel> {
  final TextEditingController _promptController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  static const _welcome = AiChatMessage(
    id: 'welcome',
    role: AiRole.assistant,
    content: '你好，我是阅读 Re AI 助手。可以帮你总结章节、梳理人物关系，也可以从书架和书源中找书。',
  );
  final List<AiChatMessage> _messages = <AiChatMessage>[_welcome];

  String? _conversationId;
  int _requestGeneration = 0;
  bool _historyOpen = false;

  StreamSubscription<AiStreamEvent>? _streamSub;
  bool _streaming = false;
  String? _statusBanner;

  @override
  void dispose() {
    if (_streaming) _persistConversation(showFailure: false);
    unawaited(_streamSub?.cancel());
    _promptController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scrollController.hasClients) {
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
    if (_streaming || _historyOpen) {
      return;
    }
    final text = (presetPrompt ?? _promptController.text).trim();
    if (text.isEmpty) {
      return;
    }

    if (presetPrompt == null) {
      _promptController.clear();
    }

    final timestamp = DateTime.now();
    final now = timestamp.millisecondsSinceEpoch;
    _conversationId ??= timestamp.microsecondsSinceEpoch.toString();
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
            content:
                '尚未配置 OpenAI 兼容服务或 API Key。\n请到「设置 → AI 设置」填写 Base URL、API Key 与模型。',
            createdAtMs: now + 1,
          ),
        );
      });
      _persistConversation();
      _scrollToBottom();
      return;
    }

    final generation = ++_requestGeneration;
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
    _persistConversation();
    _scrollToBottom();

    var resolvedTools = const <AiToolDefinition>[];
    if (widget.resolveTools != null) {
      try {
        resolvedTools = await widget.resolveTools!();
      } catch (_) {
        resolvedTools = const <AiToolDefinition>[];
      }
    }

    if (!mounted || generation != _requestGeneration) return;
    await _streamSub?.cancel();
    if (!mounted || generation != _requestGeneration) return;

    final history = _messages
        .where(
          (m) =>
              m.id != 'welcome' &&
              m.id != assistantId &&
              !m.id.startsWith('unconfigured_') &&
              m.content.isNotEmpty,
        )
        .toList(growable: false);

    final stream = service.streamChat(
      baseUrl: baseUrl,
      apiKey: apiKey,
      model: activeModel,
      history: history,
      systemPrompt: _buildSystemPrompt(),
      tools: resolvedTools,
    );

    _streamSub = stream.listen(
      (event) {
        if (!mounted || generation != _requestGeneration) {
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
        if (event.error != null || event.isDone) _persistConversation();
        _scrollToBottom();
      },
      onError: (Object error) {
        if (!mounted || generation != _requestGeneration) {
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
        _persistConversation();
        _scrollToBottom();
      },
      onDone: () {
        if (!mounted || generation != _requestGeneration) return;
        _streamSub = null;
        if (_streaming) {
          setState(() {
            _streaming = false;
            _statusBanner = null;
          });
          _persistConversation();
        }
      },
    );
  }

  Future<void> _stopStreaming() async {
    ++_requestGeneration;
    await _streamSub?.cancel();
    _streamSub = null;
    if (mounted) {
      setState(() {
        _streaming = false;
        _statusBanner = null;
        _messages.removeWhere((message) => message.content.isEmpty);
      });
      _persistConversation();
    }
  }

  void _persistConversation({bool showFailure = true}) {
    final id = _conversationId;
    final history = widget.history;
    if (id == null || history == null) return;
    final messages = _messages
        .where(
          (message) => message.id != 'welcome' && message.content.isNotEmpty,
        )
        .toList(growable: false);
    if (!messages.any((message) => message.role == AiRole.user)) return;
    try {
      history.write(
        AiConversation(
          id: id,
          updatedAtMs: DateTime.now().millisecondsSinceEpoch,
          messages: messages,
        ),
      );
    } catch (_) {
      if (showFailure) _showHistoryError('无法保存历史对话');
    }
  }

  void _showHistoryError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(
      context,
    )?.showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> openHistory() async {
    final history = widget.history;
    if (history == null || _historyOpen) return;
    if (_streaming) {
      _showHistoryError('请等待回复完成，或先停止生成');
      return;
    }
    List<AiConversation> entries;
    try {
      entries = history.readAll();
    } catch (_) {
      _showHistoryError('无法读取历史对话');
      return;
    }

    FocusScope.of(context).unfocus();
    _historyOpen = true;
    try {
      final selection = await showFloatingSheet<(bool, AiConversation?)>(
        context: context,
        title: '历史对话',
        builder: (sheetContext) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            FilledButton.icon(
              onPressed: () => Navigator.of(sheetContext).pop((true, null)),
              icon: const Icon(Icons.add_rounded),
              label: const Text('新建对话'),
            ),
            const SizedBox(height: 12),
            if (entries.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 18),
                child: Center(child: Text('暂无历史对话')),
              )
            else
              SizedBox(
                height: (entries.length * 72.0)
                    .clamp(0.0, MediaQuery.sizeOf(sheetContext).height * .45)
                    .toDouble(),
                child: ListView.builder(
                  padding: EdgeInsets.zero,
                  primary: false,
                  itemCount: entries.length,
                  itemBuilder: (_, index) {
                    final entry = entries[index];
                    final when = DateTime.fromMillisecondsSinceEpoch(
                      entry.updatedAtMs,
                    );
                    final localizations = MaterialLocalizations.of(
                      sheetContext,
                    );
                    return ListTile(
                      leading: Icon(
                        entry.id == _conversationId
                            ? Icons.mark_chat_read_outlined
                            : Icons.chat_bubble_outline_rounded,
                      ),
                      title: Text(
                        entry.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        '${localizations.formatShortDate(when)} '
                        '${localizations.formatTimeOfDay(TimeOfDay.fromDateTime(when))}',
                      ),
                      trailing: IconButton(
                        tooltip: '删除对话',
                        onPressed: () =>
                            Navigator.of(sheetContext).pop((false, entry)),
                        icon: const Icon(Icons.delete_outline_rounded),
                      ),
                      onTap: () =>
                          Navigator.of(sheetContext).pop((true, entry)),
                    );
                  },
                ),
              ),
          ],
        ),
      );
      if (!mounted || selection == null) return;
      final (open, entry) = selection;
      if (open) {
        _switchConversation(entry);
      } else if (entry != null) {
        final confirmed = await showAppDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('删除对话？'),
            content: Text(
              entry.title,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: const Text('删除'),
              ),
            ],
          ),
        );
        if (!mounted || confirmed != true) return;
        try {
          history.delete(entry.id);
          if (_conversationId == entry.id) _switchConversation(null);
        } catch (_) {
          _showHistoryError('无法删除对话');
        }
      }
    } finally {
      _historyOpen = false;
    }
  }

  void _switchConversation(AiConversation? entry) {
    if (entry != null && entry.id == _conversationId) return;
    _promptController.clear();
    setState(() {
      _conversationId = entry?.id;
      _messages
        ..clear()
        ..add(_welcome)
        ..addAll(entry?.messages ?? const <AiChatMessage>[]);
    });
    _scrollToBottom();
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
            if (widget.bookTitle != null && widget.bookTitle!.isNotEmpty)
              MinimalPill(
                label: '《${widget.bookTitle!}》',
                icon: Icons.menu_book_outlined,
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
                    hintText: '输入阅读问题，或试试让助手帮你找书…',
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
