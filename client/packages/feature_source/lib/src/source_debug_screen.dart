import 'dart:async';

import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rule_engine/rule_engine.dart';

class BookSourceDebugScreen extends StatefulWidget {
  const BookSourceDebugScreen({
    super.key,
    required this.source,
    required this.onDebug,
  });

  final BookSource source;
  final Future<void> Function(
    BookSource source,
    String queryOrUrl,
    void Function(SourceDebugEvent event) onEvent,
  ) onDebug;

  @override
  State<BookSourceDebugScreen> createState() => _BookSourceDebugScreenState();
}

class _BookSourceDebugScreenState extends State<BookSourceDebugScreen> {
  static const int _maxEvents = 500;

  late final TextEditingController _inputController;
  final ScrollController _scrollController = ScrollController();
  final List<SourceDebugEvent> _events = <SourceDebugEvent>[];
  bool _running = false;
  int _runGeneration = 0;

  @override
  void initState() {
    super.initState();
    final kinds = BookSource.parseExploreKinds(widget.source.exploreUrl);
    String initial = '我的';
    if (widget.source.searchUrl == null ||
        widget.source.searchUrl!.trim().isEmpty) {
      var foundUrl = false;
      for (final kind in kinds) {
        if (kind.hasUrl) {
          initial = '${kind.title}::${kind.url}';
          foundUrl = true;
          break;
        }
      }
      if (!foundUrl && (widget.source.isQysg || widget.source.hasJsExplore)) {
        initial = '';
      }
    }
    _inputController = TextEditingController(text: initial);
    unawaited(_startDebug());
  }

  @override
  void dispose() {
    _runGeneration++;
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _appendEvent(SourceDebugEvent evt) {
    setState(() {
      if (_events.length >= _maxEvents) {
        _events.removeAt(0);
      }
      _events.add(evt);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scrollController.hasClients) {
        _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
      }
    });
  }

  Future<void> _startDebug() async {
    if (_running) {
      return;
    }
    final generation = ++_runGeneration;
    setState(() {
      _running = true;
      _events.clear();
    });
    try {
      await widget.onDebug(widget.source, _inputController.text.trim(), (evt) {
        if (!mounted || generation != _runGeneration) {
          return;
        }
        _appendEvent(evt);
      });
    } catch (error) {
      if (mounted && generation == _runGeneration) {
        _appendEvent(
          SourceDebugEvent(
            stepIndex: _events.length + 1,
            message: '调试异常: $error',
            isError: true,
          ),
        );
      }
    } finally {
      if (mounted && generation == _runGeneration) {
        setState(() => _running = false);
      }
    }
  }

  void _stopDebug() {
    if (!_running) return;
    _runGeneration++;
    setState(() => _running = false);
    _appendEvent(
      SourceDebugEvent(
        stepIndex: _events.length + 1,
        message: '已停止接收后续调试日志',
      ),
    );
  }

  Future<void> _copyLogs() async {
    if (_events.isEmpty) return;
    final text = _events
        .map((e) => '[${e.stepIndex}]${e.isError ? ' [ERROR]' : ''} ${e.message}')
        .join('\n');
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text('已复制调试日志到剪贴板'),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;

    return Scaffold(
      backgroundColor: tokens.canvasBg,
      appBar: AppBar(
        title: Text('调试: ${widget.source.name}'),
        actions: <Widget>[
          IconButton(
            tooltip: '复制日志',
            onPressed: _events.isEmpty ? null : () => unawaited(_copyLogs()),
            icon: const Icon(Icons.copy_rounded, size: 19),
          ),
        ],
      ),
      body: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
            child: FloatingCard(
              elevated: false,
              padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
              borderRadius: 14,
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: TextField(
                      controller: _inputController,
                      decoration: InputDecoration(
                        hintText: '搜索关键词 或 分类::发现URL',
                        hintStyle: TextStyle(
                          color: tokens.inkMuted,
                          fontSize: 13,
                        ),
                        border: InputBorder.none,
                        isDense: true,
                      ),
                      style: TextStyle(color: tokens.inkPrimary, fontSize: 13),
                    ),
                  ),
                  const SizedBox(width: 8),
                  MinimalPill(
                    label: _running ? '停止' : '开始调试',
                    selected: true,
                    onTap: _running ? _stopDebug : _startDebug,
                  ),
                ],
              ),
            ),
          ),
          if (_running)
            LinearProgressIndicator(minHeight: 2, color: tokens.accent)
          else
            const HairlineDivider(),
          Expanded(
            child: _events.isEmpty
                ? Center(
                    child: Text(
                      '暂无调试日志',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  )
                : ListView.separated(
                    controller: _scrollController,
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                    itemCount: _events.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final evt = _events[index];
                      return FloatingCard(
                        elevated: false,
                        padding: const EdgeInsets.all(12),
                        borderRadius: 12,
                        child: SelectableText(
                          '[${evt.stepIndex}] ${evt.message}',
                          style: TextStyle(
                            color: evt.isError
                                ? Theme.of(context).colorScheme.error
                                : tokens.inkPrimary,
                            fontSize: 12.5,
                            fontFamily: 'monospace',
                            height: 1.45,
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
