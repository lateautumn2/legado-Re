import 'dart:async';

import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

class ReaderDictionaryBody extends StatefulWidget {
  const ReaderDictionaryBody({
    super.key,
    required this.word,
    required this.rules,
    this.onLookup,
    this.onOpen,
    this.onManage,
  });

  final String word;
  final List<DictionaryRule> rules;
  final Future<String> Function(DictionaryRule rule, String word)? onLookup;
  final Future<void> Function(Uri url)? onOpen;
  final VoidCallback? onManage;

  @override
  State<ReaderDictionaryBody> createState() => _ReaderDictionaryBodyState();
}

class _ReaderDictionaryBodyState extends State<ReaderDictionaryBody> {
  DictionaryRule? _selected;
  final _results = <DictionaryRule, Future<String>>{};

  @override
  void initState() {
    super.initState();
    for (final rule in widget.rules) {
      if (!rule.enabled ||
          rule.name != DictionaryRule.zdic.name ||
          rule.showRule.isEmpty) {
        continue;
      }
      final url = rule.browserUrl(widget.word);
      // Never auto-send a word to a different website posing as the preset.
      if (url?.scheme == 'https' &&
          (url?.host == 'zdic.net' || url?.host == 'www.zdic.net')) {
        _select(rule);
        break;
      }
    }
  }

  void _choose(DictionaryRule rule, {bool retry = false}) {
    if (_selected == rule && !retry) return;
    setState(() {
      if (retry) _results.remove(rule);
      _select(rule);
    });
  }

  void _select(DictionaryRule rule) {
    _selected = rule;
    final lookup = widget.onLookup;
    if (rule.showRule.isNotEmpty && lookup != null) {
      _results.putIfAbsent(rule, () {
        final future = Future.sync(() => lookup(rule, widget.word));
        // It may finish before this tab's FutureBuilder subscribes.
        unawaited(future.then<void>((_) {}, onError: (Object _) {}));
        return future;
      });
    }
  }

  String _tabLabel(DictionaryRule rule) => switch (rule.name) {
    '汉典词典 (ZDIC)' => '汉典',
    'Free Dictionary（英英）' => '英英词典',
    _ => rule.name,
  };

  @override
  Widget build(BuildContext context) {
    final selected = _selected;
    final web = selected?.browserUrl(widget.word);
    final result = _results[selected];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: SelectableText(
                widget.word,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            if (widget.onManage != null) ...[
              const SizedBox(width: 8),
              IconButton(
                tooltip: '管理字典',
                onPressed: widget.onManage,
                icon: const Icon(Icons.settings_outlined, size: 20),
              ),
            ],
          ],
        ),
        if (widget.rules.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text('没有已启用的可用字典'),
          )
        else ...[
          const SizedBox(height: 8),
          LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: ConstrainedBox(
                constraints: BoxConstraints(minWidth: constraints.maxWidth),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    for (final rule in widget.rules)
                      MinimalFlatTab(
                        label: _tabLabel(rule),
                        selected: selected == rule,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        showIndicator: true,
                        onTap: () => _choose(rule),
                      ),
                  ],
                ),
              ),
            ),
          ),
          const HairlineDivider(),
          if (selected == null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                '点击词典标签查询，词句只会发送给所选词典。',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
        ],
        if (result != null) ...[
          const SizedBox(height: 12),
          FutureBuilder<String>(
            key: ValueKey(result),
            future: result,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const SizedBox(
                  height: 132,
                  child: CenteredLoading(semanticLabel: '正在查询词典'),
                );
              }
              if (snapshot.hasError) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('暂时无法获取释义'),
                    MinimalPill(
                      label: '重试',
                      onTap: () => _choose(selected!, retry: true),
                    ),
                  ],
                );
              }
              final text = snapshot.data ?? '';
              return text.isEmpty ? const Text('没有查到释义') : SelectableText(text);
            },
          ),
        ],
        if (selected?.showRule.isEmpty == true) ...[
          const SizedBox(height: 12),
          const Text('这条规则只有查询网址，不提供浮层释义。'),
        ],
        if (selected != null && web != null) ...[
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: MinimalPill(
              label: widget.onOpen != null ? '打开网页' : '复制查询链接',
              onTap: () async {
                if (widget.onOpen != null) {
                  Navigator.of(context).pop();
                  await widget.onOpen!(web);
                } else {
                  await Clipboard.setData(ClipboardData(text: web.toString()));
                  if (context.mounted) {
                    ScaffoldMessenger.of(
                      context,
                    ).showSnackBar(const SnackBar(content: Text('已复制查询链接')));
                  }
                }
              },
            ),
          ),
        ],
      ],
    );
  }
}
