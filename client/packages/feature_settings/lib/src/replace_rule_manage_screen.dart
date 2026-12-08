import 'dart:async';

import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';

class ReplaceRuleManageScreen extends StatefulWidget {
  const ReplaceRuleManageScreen({
    super.key,
    required this.rules,
    required this.onUpsertRule,
    required this.onToggleRule,
    required this.onDeleteRule,
  });

  final List<ReplaceRule> rules;
  final Future<void> Function(ReplaceRule rule) onUpsertRule;
  final Future<void> Function(String id, bool enabled) onToggleRule;
  final Future<void> Function(String id) onDeleteRule;

  @override
  State<ReplaceRuleManageScreen> createState() =>
      _ReplaceRuleManageScreenState();
}

class _ReplaceRuleManageScreenState extends State<ReplaceRuleManageScreen> {
  void _openEditSheet([ReplaceRule? existing]) {
    unawaited(
      showFloatingSheet<void>(
        context: context,
        title: existing == null ? '新增替换规则' : '编辑替换规则',
        builder: (sheetContext) => _ReplaceRuleEditBody(
          existing: existing,
          onSave: (rule) async {
            await widget.onUpsertRule(rule);
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;

    return Scaffold(
      backgroundColor: tokens.canvasBg,
      appBar: AppBar(
        title: const Text('替换净化'),
        actions: <Widget>[
          Padding(
            padding: const EdgeInsets.only(right: 14),
            child: MinimalPill(
              label: '新增规则',
              icon: Icons.add_rounded,
              selected: true,
              onTap: () => _openEditSheet(),
            ),
          ),
        ],
      ),
      body: widget.rules.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: FloatingCard(
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        '暂无替换净化规则',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '点击右上角新增规则，可在阅读在线或本地章节正文时自动净化水印、广告语与多余排版字符。',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
              itemCount: widget.rules.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final rule = widget.rules[index];
                return FloatingCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  onTap: () => _openEditSheet(rule),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Row(
                              children: <Widget>[
                                Expanded(
                                  child: Text(
                                    rule.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style:
                                        Theme.of(context).textTheme.titleSmall,
                                  ),
                                ),
                                MinimalPill(
                                  label: rule.isRegex ? '正则' : '文本',
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '匹配: ${rule.pattern}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            if (rule.replacement.isNotEmpty) ...<Widget>[
                              const SizedBox(height: 2),
                              Text(
                                '替换为: ${rule.replacement}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: '删除',
                        onPressed: () => unawaited(widget.onDeleteRule(rule.id)),
                        icon: Icon(
                          Icons.delete_outline_rounded,
                          size: 18,
                          color: tokens.inkMuted,
                        ),
                      ),
                      Switch.adaptive(
                        value: rule.enabled,
                        onChanged: (value) => unawaited(
                          widget.onToggleRule(rule.id, value),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}

class _ReplaceRuleEditBody extends StatefulWidget {
  const _ReplaceRuleEditBody({
    this.existing,
    required this.onSave,
  });

  final ReplaceRule? existing;
  final Future<void> Function(ReplaceRule rule) onSave;

  @override
  State<_ReplaceRuleEditBody> createState() => _ReplaceRuleEditBodyState();
}

class _ReplaceRuleEditBodyState extends State<_ReplaceRuleEditBody> {
  late final TextEditingController _nameController;
  late final TextEditingController _patternController;
  late final TextEditingController _replacementController;
  late final TextEditingController _scopeController;
  late bool _isRegex;
  String? _error;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameController = TextEditingController(text: e?.name ?? '');
    _patternController = TextEditingController(text: e?.pattern ?? '');
    _replacementController = TextEditingController(text: e?.replacement ?? '');
    _scopeController = TextEditingController(text: e?.scope ?? '');
    _isRegex = e?.isRegex ?? true;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _patternController.dispose();
    _replacementController.dispose();
    _scopeController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    final pattern = _patternController.text;
    if (name.isEmpty || pattern.isEmpty) {
      setState(() => _error = '规则名称与匹配表达式均不能为空');
      return;
    }
    if (_isRegex) {
      try {
        RegExp(pattern);
      } catch (err) {
        setState(() => _error = '正则表达式语法有误: $err');
        return;
      }
    }
    final rule = ReplaceRule(
      id: widget.existing?.id ??
          'rr-${DateTime.now().microsecondsSinceEpoch}',
      name: name,
      pattern: pattern,
      replacement: _replacementController.text,
      isRegex: _isRegex,
      enabled: widget.existing?.enabled ?? true,
      scope: _scopeController.text.trim(),
    );
    await widget.onSave(rule);
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _FieldBox(controller: _nameController, hint: '规则名称 (例如: 过滤求收藏)'),
        const SizedBox(height: 10),
        _FieldBox(controller: _patternController, hint: '匹配表达式'),
        const SizedBox(height: 10),
        _FieldBox(controller: _replacementController, hint: '替换为 (留空则删除)'),
        const SizedBox(height: 10),
        _FieldBox(controller: _scopeController, hint: '作用域书名/源 URL (可选)'),
        const SizedBox(height: 8),
        MinimalSettingRow(
          title: '启用正则表达式',
          trailing: Switch.adaptive(
            value: _isRegex,
            onChanged: (v) => setState(() => _isRegex = v),
          ),
        ),
        if (_error != null) ...<Widget>[
          const SizedBox(height: 6),
          Text(
            _error!,
            style: TextStyle(
              color: Theme.of(context).colorScheme.error,
              fontSize: 12,
            ),
          ),
        ],
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: <Widget>[
            MinimalPill(
              label: '保存规则',
              selected: true,
              onTap: _save,
            ),
          ],
        ),
        SizedBox(height: tokens.hairlineWidth),
      ],
    );
  }
}

class _FieldBox extends StatelessWidget {
  const _FieldBox({required this.controller, required this.hint});

  final TextEditingController controller;
  final String hint;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return FloatingCard(
      elevated: false,
      backgroundColor: tokens.cardSurfaceSubtle,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      borderRadius: 12,
      child: TextField(
        controller: controller,
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: TextStyle(color: tokens.inkMuted, fontSize: 12.5),
          border: InputBorder.none,
          isDense: true,
        ),
        style: TextStyle(color: tokens.inkPrimary, fontSize: 13),
      ),
    );
  }
}
