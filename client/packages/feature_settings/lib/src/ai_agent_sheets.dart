import 'dart:async';

import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';

typedef RemoteAgentMdImporter = Future<String> Function(String url);
typedef LocalAgentMdPicker = Future<({String name, String content})?> Function();

/// A compact encapsulated selector using [showFloatingMenu] to pick an `Agent.md`.
class AgentSelectField extends StatefulWidget {
  const AgentSelectField({
    super.key,
    required this.agents,
    required this.value,
    required this.onChanged,
    this.allowFollowDefault = false,
    this.followDefaultLabel = '跟随全局默认',
  });

  static const String _followDefaultValue = '';

  final List<AiAgentProfile> agents;
  final String? value;
  final ValueChanged<String?> onChanged;
  final bool allowFollowDefault;
  final String followDefaultLabel;

  @override
  State<AgentSelectField> createState() => _AgentSelectFieldState();
}

class _AgentSelectFieldState extends State<AgentSelectField> {
  final GlobalKey _anchorKey = GlobalKey();

  String _effectiveValue() {
    final availableIds = widget.agents.map((a) => a.id).toSet();
    if (widget.value != null && availableIds.contains(widget.value)) {
      return widget.value!;
    }
    if (widget.allowFollowDefault) {
      return AgentSelectField._followDefaultValue;
    }
    return widget.agents.isNotEmpty
        ? widget.agents.first.id
        : AiAgentProfile.builtInDefaultId;
  }

  String _displayLabel(String effectiveValue) {
    if (effectiveValue == AgentSelectField._followDefaultValue) {
      return widget.followDefaultLabel;
    }
    for (final agent in widget.agents) {
      if (agent.id == effectiveValue) {
        return agent.name;
      }
    }
    return AiAgentProfile.builtInDefault.name;
  }

  Future<void> _openMenu() async {
    final effectiveValue = _effectiveValue();
    final picked = await showFloatingMenu<String>(
      context: context,
      anchorKey: _anchorKey,
      minWidth: 168,
      maxWidth: 240,
      items: <FloatingMenuItem<String>>[
        if (widget.allowFollowDefault)
          FloatingMenuItem<String>(
            value: AgentSelectField._followDefaultValue,
            label: widget.followDefaultLabel,
            selected: effectiveValue == AgentSelectField._followDefaultValue,
          ),
        for (final agent in widget.agents)
          FloatingMenuItem<String>(
            value: agent.id,
            label: agent.builtIn ? '${agent.name}（内置）' : agent.name,
            selected: effectiveValue == agent.id,
          ),
      ],
    );
    if (!mounted || picked == null) {
      return;
    }
    if (picked == AgentSelectField._followDefaultValue) {
      widget.onChanged(null);
    } else {
      widget.onChanged(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final effectiveValue = _effectiveValue();
    final currentLabel = _displayLabel(effectiveValue);

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 176),
      child: FloatingCard(
        key: _anchorKey,
        onTap: () => unawaited(_openMenu()),
        role: AppSurfaceRole.pill,
        elevated: false,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Flexible(
              child: Text(
                currentLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: tokens.inkPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 17,
              color: tokens.accent,
            ),
          ],
        ),
      ),
    );
  }
}

/// Shows the read-only Markdown specification for the built-in Reading Re agent,
/// with an option to duplicate it as a custom editable `Agent.md`.
Future<void> showBuiltInAgentPreviewSheet({
  required BuildContext context,
  required VoidCallback onForkAsCustom,
}) {
  return showFloatingSheet<void>(
    context: context,
    title: AiAgentProfile.builtInDefault.name,
    builder: (sheetContext) => ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 500),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Flexible(
            child: SingleChildScrollView(
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: sheetContext.tokens.cardSurfaceSubtle,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: sheetContext.tokens.hairlineBorder,
                    width: sheetContext.tokens.hairlineWidth,
                  ),
                ),
                child: SelectableText(
                  AiAgentProfile.builtInDefault.content,
                  style: Theme.of(sheetContext).textTheme.bodySmall?.copyWith(
                    height: 1.5,
                    color: sheetContext.tokens.inkPrimary,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: <Widget>[
              MinimalPill(
                label: '关闭',
                onTap: () => Navigator.of(sheetContext).pop(),
              ),
              const SizedBox(width: 8),
              MinimalPill(
                label: '复制为自定义',
                selected: true,
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  onForkAsCustom();
                },
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

/// Opens the floating sheet to add or edit an `Agent.md` profile manually,
/// from a remote URL, or from a local Markdown file.
Future<void> showAgentProfileEditorSheet({
  required BuildContext context,
  AiAgentProfile? initialAgent,
  RemoteAgentMdImporter? onImportRemoteAgentMd,
  LocalAgentMdPicker? onPickLocalAgentMd,
  required ValueChanged<AiAgentProfile> onSave,
}) {
  return showFloatingSheet<void>(
    context: context,
    title: (initialAgent == null || initialAgent.id.isEmpty)
        ? '新增 Agent.md 规范'
        : '编辑 Agent.md 规范',
    builder: (sheetContext) => _AgentProfileEditorSheetBody(
      initialAgent: initialAgent,
      onImportRemoteAgentMd: onImportRemoteAgentMd,
      onPickLocalAgentMd: onPickLocalAgentMd,
      onSave: (profile) {
        onSave(profile);
        Navigator.of(sheetContext).pop();
      },
    ),
  );
}

/// Opens the floating sheet to bind a model name to an `Agent.md` profile
/// using a Select dropdown.
Future<void> showModelAgentBindingSheet({
  required BuildContext context,
  required List<AiAgentProfile> agents,
  required List<String> candidateModels,
  String? initialModel,
  String? initialAgentId,
  required void Function(String modelName, String? agentId) onSave,
}) {
  return showFloatingSheet<void>(
    context: context,
    title: '绑定模型与 Agent.md',
    builder: (sheetContext) => _ModelAgentBindingSheetBody(
      agents: agents,
      candidateModels: candidateModels,
      initialModel: initialModel,
      initialAgentId: initialAgentId,
      onSave: (modelName, agentId) {
        onSave(modelName, agentId);
        Navigator.of(sheetContext).pop();
      },
    ),
  );
}

class _AgentProfileEditorSheetBody extends StatefulWidget {
  const _AgentProfileEditorSheetBody({
    this.initialAgent,
    this.onImportRemoteAgentMd,
    this.onPickLocalAgentMd,
    required this.onSave,
  });

  final AiAgentProfile? initialAgent;
  final RemoteAgentMdImporter? onImportRemoteAgentMd;
  final LocalAgentMdPicker? onPickLocalAgentMd;
  final ValueChanged<AiAgentProfile> onSave;

  @override
  State<_AgentProfileEditorSheetBody> createState() =>
      _AgentProfileEditorSheetBodyState();
}

class _AgentProfileEditorSheetBodyState
    extends State<_AgentProfileEditorSheetBody> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _urlCtrl;
  late final TextEditingController _contentCtrl;
  bool _importing = false;
  String? _statusMessage;
  bool _isError = false;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialAgent;
    _nameCtrl = TextEditingController(text: initial?.name ?? '');
    _urlCtrl = TextEditingController(text: initial?.sourceUrl ?? '');
    _contentCtrl = TextEditingController(text: initial?.content ?? '');
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _urlCtrl.dispose();
    _contentCtrl.dispose();
    super.dispose();
  }

  Future<void> _importFromRemoteUrl() async {
    final importer = widget.onImportRemoteAgentMd;
    if (importer == null) {
      return;
    }
    final rawUrl = _urlCtrl.text.trim();
    final uri = Uri.tryParse(rawUrl);
    if (uri == null ||
        !(uri.scheme == 'http' || uri.scheme == 'https') ||
        uri.host.isEmpty) {
      setState(() {
        _statusMessage = '请输入有效的 http/https Agent.md 链接';
        _isError = true;
      });
      return;
    }

    setState(() {
      _importing = true;
      _statusMessage = '正在拉取远程 Agent.md...';
      _isError = false;
    });
    try {
      final fetched = (await importer(rawUrl)).trim();
      if (!mounted) {
        return;
      }
      if (fetched.isEmpty) {
        setState(() {
          _importing = false;
          _statusMessage = '远程链接返回内容为空';
          _isError = true;
        });
        return;
      }
      _contentCtrl.text = fetched;
      if (_nameCtrl.text.trim().isEmpty) {
        _nameCtrl.text = _inferNameFromUri(uri);
      }
      setState(() {
        _importing = false;
        _statusMessage = '已导入远程 Agent.md（${fetched.length} 字）';
        _isError = false;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _importing = false;
        _statusMessage = '导入失败：$error';
        _isError = true;
      });
    }
  }

  Future<void> _importFromLocalFile() async {
    final picker = widget.onPickLocalAgentMd;
    if (picker == null) {
      return;
    }
    setState(() {
      _importing = true;
      _statusMessage = null;
      _isError = false;
    });
    try {
      final picked = await picker();
      if (!mounted) {
        return;
      }
      if (picked == null) {
        setState(() => _importing = false);
        return;
      }
      final content = picked.content.trim();
      if (content.isEmpty) {
        setState(() {
          _importing = false;
          _statusMessage = '所选文件为空';
          _isError = true;
        });
        return;
      }
      _contentCtrl.text = content;
      if (_nameCtrl.text.trim().isEmpty && picked.name.trim().isNotEmpty) {
        _nameCtrl.text = _stripMarkdownSuffix(picked.name.trim());
      }
      setState(() {
        _importing = false;
        _statusMessage = '已从本地文件导入';
        _isError = false;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _importing = false;
        _statusMessage = '读取文件失败：$error';
        _isError = true;
      });
    }
  }

  void _submit() {
    final content = _contentCtrl.text.trim();
    if (content.isEmpty) {
      setState(() {
        _statusMessage = '请先输入或导入 Agent.md 内容';
        _isError = true;
      });
      return;
    }
    final name = _nameCtrl.text.trim().isEmpty
        ? '未命名 Agent.md'
        : _nameCtrl.text.trim();
    final existingId = widget.initialAgent?.id.trim() ?? '';
    widget.onSave(
      AiAgentProfile(
        id: existingId.isNotEmpty
            ? existingId
            : 'agent-${DateTime.now().millisecondsSinceEpoch}',
        name: name,
        content: content,
        sourceUrl: _urlCtrl.text.trim(),
        updatedAtMs: DateTime.now().millisecondsSinceEpoch,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 520),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            TextField(
              controller: _nameCtrl,
              decoration: const InputDecoration(
                labelText: '规范名称',
                hintText: '例如：深度考据助手 / 精简总结 Agent.md',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            if (widget.onImportRemoteAgentMd != null ||
                widget.onPickLocalAgentMd != null) ...<Widget>[
              const SizedBox(height: 10),
              if (widget.onImportRemoteAgentMd != null)
                Row(
                  children: <Widget>[
                    Expanded(
                      child: TextField(
                        controller: _urlCtrl,
                        decoration: const InputDecoration(
                          labelText: '远程 Agent.md 链接（可选）',
                          hintText: 'https://example.com/Agent.md',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    MinimalPill(
                      label: _importing ? '导入中...' : '拉取链接',
                      selected: true,
                      onTap: _importing
                          ? null
                          : () => unawaited(_importFromRemoteUrl()),
                    ),
                  ],
                ),
              if (widget.onPickLocalAgentMd != null) ...<Widget>[
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: MinimalPill(
                    label: '选择本地 .md 文件',
                    icon: Icons.file_open_outlined,
                    onTap: _importing
                        ? null
                        : () => unawaited(_importFromLocalFile()),
                  ),
                ),
              ],
            ],
            const SizedBox(height: 10),
            TextField(
              controller: _contentCtrl,
              minLines: 7,
              maxLines: 14,
              decoration: const InputDecoration(
                labelText: 'Agent.md Markdown 内容',
                alignLabelWithHint: true,
                hintText:
                    '# 角色设定\n你是阅读R内置助手。\n\n## 工作规范\n- 先结合当前章节与工具检索再作答\n- 引用内容标注章节来源',
                border: OutlineInputBorder(),
              ),
            ),
            if (_statusMessage != null) ...<Widget>[
              const SizedBox(height: 8),
              Text(
                _statusMessage!,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: _isError ? Colors.redAccent : tokens.accent,
                ),
              ),
            ],
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: <Widget>[
                MinimalPill(
                  label: '取消',
                  onTap: () => Navigator.of(context).pop(),
                ),
                const SizedBox(width: 8),
                MinimalPill(label: '保存规范', selected: true, onTap: _submit),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ModelAgentBindingSheetBody extends StatefulWidget {
  const _ModelAgentBindingSheetBody({
    required this.agents,
    required this.candidateModels,
    this.initialModel,
    this.initialAgentId,
    required this.onSave,
  });

  final List<AiAgentProfile> agents;
  final List<String> candidateModels;
  final String? initialModel;
  final String? initialAgentId;
  final void Function(String modelName, String? agentId) onSave;

  @override
  State<_ModelAgentBindingSheetBody> createState() =>
      _ModelAgentBindingSheetBodyState();
}

class _ModelAgentBindingSheetBodyState
    extends State<_ModelAgentBindingSheetBody> {
  late final TextEditingController _modelCtrl;
  String? _selectedAgentId;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _modelCtrl = TextEditingController(text: widget.initialModel ?? '');
    _selectedAgentId = widget.initialAgentId;
  }

  @override
  void dispose() {
    _modelCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final modelName = _modelCtrl.text.trim();
    if (modelName.isEmpty) {
      setState(() => _errorText = '请输入或选择模型名称');
      return;
    }
    widget.onSave(modelName, _selectedAgentId);
  }

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 440),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            TextField(
              controller: _modelCtrl,
              decoration: const InputDecoration(
                labelText: '模型名称',
                hintText: '例如：gpt-4o / deepseek-reasoner',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              onChanged: (_) {
                if (_errorText != null) {
                  setState(() => _errorText = null);
                }
              },
            ),
            if (widget.candidateModels.isNotEmpty) ...<Widget>[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: <Widget>[
                  for (final model in widget.candidateModels)
                    MinimalPill(
                      label: model,
                      selected: _modelCtrl.text.trim() == model,
                      onTap: () => setState(() {
                        _modelCtrl.text = model;
                        _errorText = null;
                      }),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 14),
            AgentSelectField(
              agents: widget.agents,
              value: _selectedAgentId,
              allowFollowDefault: true,
              followDefaultLabel: '跟随全局默认规范',
              onChanged: (nextId) => setState(() => _selectedAgentId = nextId),
            ),
            if (_errorText != null) ...<Widget>[
              const SizedBox(height: 8),
              Text(
                _errorText!,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: Colors.redAccent),
              ),
            ],
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: <Widget>[
                MinimalPill(
                  label: '取消',
                  onTap: () => Navigator.of(context).pop(),
                ),
                const SizedBox(width: 8),
                MinimalPill(label: '保存绑定', selected: true, onTap: _submit),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

String _inferNameFromUri(Uri uri) {
  final last = uri.pathSegments.lastWhere(
    (s) => s.trim().isNotEmpty,
    orElse: () => uri.host,
  );
  final clean = _stripMarkdownSuffix(last);
  return clean.isEmpty ? '远程 Agent.md' : clean;
}

String _stripMarkdownSuffix(String value) {
  final lower = value.toLowerCase();
  if (lower.endsWith('.markdown')) {
    return value.substring(0, value.length - '.markdown'.length);
  }
  if (lower.endsWith('.md')) {
    return value.substring(0, value.length - '.md'.length);
  }
  if (lower.endsWith('.txt')) {
    return value.substring(0, value.length - '.txt'.length);
  }
  return value;
}
