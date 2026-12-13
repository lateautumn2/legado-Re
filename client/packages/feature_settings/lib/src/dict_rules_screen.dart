import 'dart:convert';

import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

class DictRulesScreen extends StatefulWidget {
  const DictRulesScreen({
    super.key,
    required this.rules,
    required this.onChanged,
    this.onPickImportFile,
  });

  final List<DictionaryRule> rules;
  final ValueChanged<List<DictionaryRule>> onChanged;
  final Future<String?> Function()? onPickImportFile;

  @override
  State<DictRulesScreen> createState() => _DictRulesScreenState();
}

class _DictRulesScreenState extends State<DictRulesScreen> {
  final _menu = GlobalKey();

  void _save(List<DictionaryRule> rules) {
    widget.onChanged(
      List.unmodifiable([
        for (final (index, rule) in rules.indexed)
          rule.copyWith(sortNumber: index),
      ]),
    );
  }

  void _notice(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _edit([DictionaryRule? original]) async {
    var name = original?.name ?? '';
    var url = original?.urlRule ?? '';
    var show = original?.showRule ?? '';
    String? error;
    final result = await showFloatingSheet<DictionaryRule>(
      context: context,
      title: original == null ? '新增字典规则' : '编辑字典规则',
      builder: (context) => StatefulBuilder(
        builder: (context, refresh) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FloatingInput(
              label: '字典名称',
              initialValue: name,
              onChanged: (value) => name = value,
            ),
            const SizedBox(height: 12),
            FloatingInput(
              label: '查询地址',
              hint: 'https://example.com/?q={{key}}',
              initialValue: url,
              minLines: 2,
              maxLines: 5,
              literal: true,
              onChanged: (value) => url = value,
            ),
            const SizedBox(height: 12),
            FloatingInput(
              label: '显示规则（选填）',
              hint: '如 #definition@text，留空则打开查询网页',
              initialValue: show,
              minLines: 2,
              maxLines: 5,
              literal: true,
              onChanged: (value) => show = value,
            ),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  error!,
                  style: TextStyle(color: context.tokens.inkPrimary),
                ),
              ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: MinimalPill(
                label: '保存',
                selected: true,
                onTap: () {
                  try {
                    final rule = DictionaryRule.fromJson({
                      'name': name,
                      'urlRule': url,
                      'showRule': show,
                      'enabled': original?.enabled ?? true,
                    });
                    final duplicate = widget.rules.any(
                      (item) =>
                          item.name != original?.name &&
                          item.name.toLowerCase() == rule.name.toLowerCase(),
                    );
                    if (duplicate) throw const FormatException('字典名称已存在');
                    if (!rule.isSupported &&
                        (original == null || original.isSupported)) {
                      throw const FormatException(
                        '请填写包含 {{key}} 的 HTTP(S) 地址，不支持脚本规则',
                      );
                    }
                    Navigator.of(context).pop(rule);
                  } on FormatException catch (e) {
                    refresh(() => error = e.message);
                  }
                },
              ),
            ),
          ],
        ),
      ),
    );
    if (!mounted || result == null) return;
    _save([
      for (final rule in widget.rules)
        if (rule.name == original?.name) result else rule,
      if (original == null) result,
    ]);
  }

  Future<void> _delete(DictionaryRule rule) async {
    final confirmed = await showAppDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('删除字典规则'),
        content: Text(rule.name),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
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
      _save(widget.rules.where((item) => item.name != rule.name).toList());
    }
  }

  Future<void> _import() async {
    var raw = '';
    String? error;
    var picking = false;
    final imported = await showFloatingSheet<List<DictionaryRule>>(
      context: context,
      title: '导入字典规则',
      builder: (context) => StatefulBuilder(
        builder: (context, refresh) {
          void submit(String value) {
            try {
              final rules = DictionaryRule.decode(value);
              if (rules.isEmpty) throw const FormatException('没有可导入的字典规则');
              Navigator.of(context).pop(rules);
            } on FormatException {
              refresh(() => error = '无法导入，请检查字典规则 JSON');
            }
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FloatingInput(
                hint: '粘贴阅读 R 字典规则 JSON',
                minLines: 4,
                maxLines: 8,
                literal: true,
                onChanged: (value) => raw = value,
              ),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              const SizedBox(height: 12),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                children: [
                  if (widget.onPickImportFile != null)
                    MinimalPill(
                      label: '本地文件',
                      onTap: picking
                          ? null
                          : () async {
                              refresh(() {
                                picking = true;
                                error = null;
                              });
                              try {
                                final json = await widget.onPickImportFile!();
                                if (!context.mounted) return;
                                if (json != null) submit(json);
                              } on FormatException catch (e) {
                                if (context.mounted) {
                                  refresh(() => error = e.message);
                                }
                              } catch (_) {
                                if (context.mounted) {
                                  refresh(() => error = '无法读取 JSON 文件');
                                }
                              } finally {
                                if (context.mounted) {
                                  refresh(() => picking = false);
                                }
                              }
                            },
                    ),
                  MinimalPill(
                    label: '导入',
                    selected: true,
                    onTap: picking ? null : () => submit(raw),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
    if (!mounted || imported == null) return;
    final ordered = imported.indexed.toList()
      ..sort((a, b) {
        final order = a.$2.sortNumber.compareTo(b.$2.sortNumber);
        return order != 0 ? order : a.$1.compareTo(b.$1);
      });
    final names = widget.rules.map((item) => item.name.toLowerCase()).toSet();
    final added = [
      for (final (_, rule) in ordered)
        if (names.add(rule.name.toLowerCase()))
          rule.isSupported ? rule : rule.copyWith(enabled: false),
    ];
    if (widget.rules.length + added.length > DictionaryRule.maxRules) {
      _notice('字典规则最多 256 条');
      return;
    }
    if (added.isEmpty) {
      _notice('没有新规则，已跳过同名字典');
      return;
    }
    _save([...widget.rules, ...added]);
    final unsupported = added.where((rule) => !rule.isSupported).length;
    _notice(
      '已导入 ${added.length} 条${unsupported == 0 ? '' : '，其中 $unsupported 条不兼容，已停用'}',
    );
  }

  Future<void> _more() async {
    final action = await showFloatingMenu<String>(
      context: context,
      anchorKey: _menu,
      items: const [
        FloatingMenuItem(
          value: 'import',
          label: '导入规则',
          icon: Icons.file_download_outlined,
        ),
        FloatingMenuItem(
          value: 'export',
          label: '复制规则 JSON',
          icon: Icons.copy_outlined,
        ),
      ],
    );
    if (!mounted) return;
    if (action == 'import') await _import();
    if (action == 'export') {
      final json = const JsonEncoder.withIndent(
        '  ',
      ).convert(widget.rules.map((rule) => rule.toJson()).toList());
      await Clipboard.setData(ClipboardData(text: json));
      if (mounted) _notice('已复制字典规则 JSON');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.tokens.canvasBg,
    appBar: AppBar(
      title: const Text('字典规则'),
      actions: [
        IconButton(
          tooltip: '新增字典规则',
          onPressed: () {
            if (widget.rules.length >= DictionaryRule.maxRules) {
              _notice('字典规则最多 256 条');
            } else {
              _edit();
            }
          },
          icon: const Icon(Icons.add_rounded),
        ),
        IconButton(
          key: _menu,
          tooltip: '更多',
          onPressed: _more,
          icon: const Icon(Icons.more_vert),
        ),
      ],
    ),
    body: widget.rules.isEmpty
        ? const Center(child: Text('没有字典规则，可新增或导入'))
        : ReorderableListView.builder(
            buildDefaultDragHandles: false,
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
            itemCount: widget.rules.length,
            onReorderItem: (from, to) {
              final next = widget.rules.toList();
              next.insert(to, next.removeAt(from));
              _save(next);
            },
            itemBuilder: (context, index) {
              final rule = widget.rules[index];
              final supported =
                  rule.isSupported &&
                  (rule.showRule.isNotEmpty || rule.browserUrl('word') != null);
              return Padding(
                key: ValueKey(rule.name),
                padding: const EdgeInsets.only(bottom: 10),
                child: FloatingCard(
                  padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
                  child: Row(
                    children: [
                      ReorderableDragStartListener(
                        index: index,
                        child: const Padding(
                          padding: EdgeInsets.all(6),
                          child: Icon(Icons.drag_handle_rounded, size: 18),
                        ),
                      ),
                      Expanded(
                        child: MinimalSettingRow(
                          title: rule.name,
                          subtitle: !supported
                              ? '当前版本不兼容此规则'
                              : rule.showRule.isEmpty
                              ? '打开查询网页'
                              : '应用内释义',
                          onTap: () => _edit(rule),
                        ),
                      ),
                      IconButton(
                        tooltip: '删除 ${rule.name}',
                        icon: const Icon(
                          Icons.delete_outline_rounded,
                          size: 19,
                        ),
                        onPressed: () => _delete(rule),
                      ),
                      Semantics(
                        label: '启用 ${rule.name}',
                        child: Switch.adaptive(
                          value: supported && rule.enabled,
                          onChanged: supported
                              ? (enabled) => _save([
                                  for (final item in widget.rules)
                                    if (item.name == rule.name)
                                      item.copyWith(enabled: enabled)
                                    else
                                      item,
                                ])
                              : null,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
  );
}
