import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';

class TxtTocRulesScreen extends StatefulWidget {
  const TxtTocRulesScreen({
    super.key,
    required this.rules,
    required this.onChanged,
    this.onPickImportFile,
  });

  final List<TxtTocRule> rules;
  final ValueChanged<List<TxtTocRule>> onChanged;
  final Future<String?> Function()? onPickImportFile;

  @override
  State<TxtTocRulesScreen> createState() => _TxtTocRulesScreenState();
}

class _TxtTocRulesScreenState extends State<TxtTocRulesScreen> {
  void _save(List<TxtTocRule> rules) =>
      widget.onChanged(List.unmodifiable(rules));

  int _nextId(List<TxtTocRule> rules) {
    var id = DateTime.now().microsecondsSinceEpoch;
    while (rules.any((rule) => rule.id == id)) {
      id++;
    }
    return id;
  }

  Future<void> _edit([TxtTocRule? rule]) async {
    var name = rule?.name ?? '';
    var pattern = rule?.pattern ?? '';
    var example = rule?.example ?? '';
    String? error;
    final result = await showFloatingSheet<TxtTocRule>(
      context: context,
      title: rule == null ? '新增规则' : '编辑规则',
      builder: (context) => StatefulBuilder(
        builder: (context, setDraft) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FloatingInput(
              label: '规则名称',
              initialValue: name,
              onChanged: (value) => name = value,
            ),
            const SizedBox(height: 12),
            FloatingInput(
              label: '正则表达式',
              hint: rule?.isFallback == true ? '按长度切分，无需正则表达式' : null,
              initialValue: pattern,
              readOnly: rule?.isFallback == true,
              maxLines: 4,
              minLines: 2,
              literal: true,
              onChanged: (value) => pattern = value,
            ),
            const SizedBox(height: 12),
            FloatingInput(
              label: '示例（选填）',
              initialValue: example,
              maxLines: 2,
              onChanged: (value) => example = value,
            ),
            if (error != null) ...[
              const SizedBox(height: 8),
              Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            const SizedBox(height: 14),
            FilledButton(
              onPressed: () {
                try {
                  if (name.trim().isEmpty) {
                    throw const FormatException('请输入规则名称');
                  }
                  if (rule?.isFallback != true || pattern.isNotEmpty) {
                    TxtTocRule.compile(pattern);
                  }
                  if (widget.rules.any(
                    (entry) => entry.id != rule?.id && entry.pattern == pattern,
                  )) {
                    throw const FormatException('这条正则表达式已存在');
                  }
                  final next =
                      rule ??
                      TxtTocRule(
                        id: _nextId(widget.rules),
                        order: widget.rules.length,
                        name: '',
                        pattern: '',
                      );
                  Navigator.of(context).pop(
                    next.copyWith(
                      name: name.trim(),
                      pattern: pattern,
                      example: example,
                    ),
                  );
                } on FormatException catch (e) {
                  setDraft(() => error = e.message);
                }
              },
              child: const Text('保存'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || result == null) return;
    _save([
      for (final entry in widget.rules)
        if (entry.id == result.id) result else entry,
      if (rule == null) result,
    ]);
  }

  Future<void> _delete(TxtTocRule rule) async {
    final confirmed = await showAppDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('删除规则？'),
        content: Text(rule.name),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (mounted && confirmed == true) {
      _save(widget.rules.where((entry) => entry.id != rule.id).toList());
    }
  }

  Future<void> _import() async {
    var input = '';
    String? error;
    var picking = false;
    final result = await showFloatingSheet<List<TxtTocRule>>(
      context: context,
      title: '导入规则',
      builder: (context) => StatefulBuilder(
        builder: (context, setDraft) {
          void submit(String raw) {
            try {
              final rules = TxtTocRule.decode(raw);
              if (rules.isEmpty) throw const FormatException('没有可导入的规则');
              Navigator.of(context).pop(rules);
            } on FormatException catch (e) {
              setDraft(() => error = e.message);
            }
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FloatingInput(
                hint: '粘贴阅读 R 的目录规则 JSON',
                minLines: 4,
                maxLines: 8,
                literal: true,
                onChanged: (value) => input = value,
              ),
              if (error != null) ...[
                const SizedBox(height: 8),
                Text(
                  error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
              const SizedBox(height: 12),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                children: [
                  if (widget.onPickImportFile != null)
                    OutlinedButton(
                      onPressed: picking
                          ? null
                          : () async {
                              setDraft(() {
                                picking = true;
                                error = null;
                              });
                              try {
                                final raw = await widget.onPickImportFile!();
                                if (!context.mounted) return;
                                setDraft(() => picking = false);
                                if (raw != null) submit(raw);
                              } catch (e) {
                                if (context.mounted) {
                                  setDraft(() {
                                    picking = false;
                                    error = e is FormatException
                                        ? e.message
                                        : '无法读取 JSON 文件';
                                  });
                                }
                              }
                            },
                      child: const Text('本地文件'),
                    ),
                  FilledButton(
                    onPressed: picking ? null : () => submit(input.trim()),
                    child: const Text('导入'),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
    if (!mounted || result == null) return;
    final next = widget.rules.toList();
    final patterns = next.map((rule) => rule.pattern).toSet();
    final ordered = result.indexed.toList()
      ..sort((a, b) {
        final comparison = a.$2.order.compareTo(b.$2.order);
        return comparison != 0 ? comparison : a.$1.compareTo(b.$1);
      });
    for (final (_, rule) in ordered) {
      if (!patterns.add(rule.pattern)) continue;
      next.add(
        rule.copyWith(
          id: rule.isFallback ? -100 : _nextId(next),
          order: next.length,
        ),
      );
    }
    final added = next.length - widget.rules.length;
    if (added > 0) _save(next);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(added == 0 ? '没有新规则，重复规则已跳过' : '已导入 $added 条规则')),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.tokens.canvasBg,
    appBar: AppBar(
      title: const Text('TXT 目录规则'),
      actions: [
        IconButton(
          tooltip: '导入规则',
          icon: const Icon(Icons.file_download_outlined),
          onPressed: _import,
        ),
        IconButton(
          tooltip: '新增规则',
          icon: const Icon(Icons.add_rounded),
          onPressed: () => _edit(),
        ),
      ],
    ),
    body: ListView.separated(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
      itemCount: widget.rules.length + 1,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        if (index == 0) {
          return Text(
            widget.rules.isEmpty
                ? '暂无规则。可新增规则或导入 JSON。'
                : '规则用于之后导入的 TXT，不改变已导入书籍。',
            style: Theme.of(context).textTheme.bodySmall,
          );
        }
        final rule = widget.rules[index - 1];
        return FloatingCard(
          key: ValueKey(rule.id),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      rule.name,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    Text(
                      rule.isFallback ? '按字数分节' : rule.pattern,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: '编辑规则',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => _edit(rule),
              ),
              IconButton(
                tooltip: '删除规则',
                icon: const Icon(Icons.delete_outline_rounded),
                onPressed: () => _delete(rule),
              ),
              Semantics(
                label: '启用 ${rule.name}',
                child: Switch.adaptive(
                  value: rule.enabled,
                  onChanged: (enabled) => _save([
                    for (final entry in widget.rules)
                      if (entry.id == rule.id)
                        entry.copyWith(enabled: enabled)
                      else
                        entry,
                  ]),
                ),
              ),
            ],
          ),
        );
      },
    ),
  );
}
