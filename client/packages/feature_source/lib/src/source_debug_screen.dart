import 'dart:async';

import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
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
  late final TextEditingController _inputController;
  final List<SourceDebugEvent> _events = <SourceDebugEvent>[];
  bool _running = false;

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
    _inputController.dispose();
    super.dispose();
  }

  Future<void> _startDebug() async {
    if (_running) {
      return;
    }
    setState(() {
      _running = true;
      _events.clear();
    });
    try {
      await widget.onDebug(widget.source, _inputController.text.trim(), (evt) {
        if (!mounted) {
          return;
        }
        setState(() => _events.add(evt));
      });
    } finally {
      if (mounted) {
        setState(() => _running = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;

    return Scaffold(
      backgroundColor: tokens.canvasBg,
      appBar: AppBar(title: Text('调试: ${widget.source.name}')),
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
                    label: _running ? '调试中...' : '开始调试',
                    selected: true,
                    onTap: _running ? null : _startDebug,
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
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                    itemCount: _events.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final evt = _events[index];
                      return FloatingCard(
                        elevated: false,
                        padding: const EdgeInsets.all(12),
                        borderRadius: 12,
                        child: Text(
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
