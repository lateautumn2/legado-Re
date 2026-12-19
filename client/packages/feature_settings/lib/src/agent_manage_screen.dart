import 'dart:async';

import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:feature_settings/src/ai_agent_sheets.dart';
import 'package:material_ui/material_ui.dart';

/// Dedicated screen for listing and managing `Agent.md` specifications
/// (including the built-in Reading Re spec) using card-based items.
class AgentManageScreen extends StatefulWidget {
  const AgentManageScreen({
    super.key,
    required this.settings,
    required this.onUpdateSettings,
    this.onImportRemoteAgentMd,
    this.onPickLocalAgentMd,
  });

  final AppSettings settings;
  final ValueChanged<AppSettings> onUpdateSettings;
  final RemoteAgentMdImporter? onImportRemoteAgentMd;
  final LocalAgentMdPicker? onPickLocalAgentMd;

  @override
  State<AgentManageScreen> createState() => _AgentManageScreenState();
}

class _AgentManageScreenState extends State<AgentManageScreen> {
  String? _refreshingAgentId;
  String? _statusMessage;

  void _openAgentEditor([AiAgentProfile? existing]) {
    unawaited(
      showAgentProfileEditorSheet(
        context: context,
        initialAgent: existing,
        onImportRemoteAgentMd: widget.onImportRemoteAgentMd,
        onPickLocalAgentMd: widget.onPickLocalAgentMd,
        onSave: (profile) {
          final current = widget.settings.aiAgents;
          final idx = current.indexWhere((a) => a.id == profile.id);
          final updated = idx >= 0
              ? (List<AiAgentProfile>.from(current)..[idx] = profile)
              : <AiAgentProfile>[...current, profile];
          widget.onUpdateSettings(widget.settings.copyWith(aiAgents: updated));
          if (mounted) {
            setState(() => _statusMessage = '已保存 Agent.md「${profile.name}」');
          }
        },
      ),
    );
  }

  void _openBuiltInPreview() {
    unawaited(
      showBuiltInAgentPreviewSheet(
        context: context,
        onForkAsCustom: () => _openAgentEditor(
          AiAgentProfile(
            id: '',
            name: '${AiAgentProfile.builtInDefault.name}（自定义）',
            content: AiAgentProfile.builtInDefault.content,
          ),
        ),
      ),
    );
  }

  Future<void> _refreshRemoteAgent(AiAgentProfile agent) async {
    final importer = widget.onImportRemoteAgentMd;
    if (importer == null || !agent.hasRemoteSource) {
      return;
    }
    setState(() {
      _refreshingAgentId = agent.id;
      _statusMessage = '正在同步「${agent.name}」...';
    });
    try {
      final fetched = (await importer(agent.sourceUrl)).trim();
      if (!mounted) {
        return;
      }
      if (fetched.isEmpty) {
        setState(() {
          _refreshingAgentId = null;
          _statusMessage = '「${agent.name}」远程内容为空，保留原内容';
        });
        return;
      }
      final updatedAgents = widget.settings.aiAgents
          .map(
            (item) => item.id == agent.id
                ? item.copyWith(
                    content: fetched,
                    updatedAtMs: DateTime.now().millisecondsSinceEpoch,
                  )
                : item,
          )
          .toList(growable: false);
      widget.onUpdateSettings(
        widget.settings.copyWith(aiAgents: updatedAgents),
      );
      setState(() {
        _refreshingAgentId = null;
        _statusMessage = '已从远程同步「${agent.name}」';
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _refreshingAgentId = null;
        _statusMessage = '同步「${agent.name}」失败: $error';
      });
    }
  }

  Future<void> _deleteAgent(AiAgentProfile agent) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('删除 Agent.md'),
        content: Text('确定删除「${agent.name}」吗？绑定到该规范的模型将回退到默认规范。'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    final s = widget.settings;
    final updatedAgents = s.aiAgents
        .where((item) => item.id != agent.id)
        .toList(growable: false);
    final updatedBindings = Map<String, String>.from(s.modelAgentBindings)
      ..removeWhere((_, value) => value == agent.id);
    widget.onUpdateSettings(
      s.copyWith(
        aiAgents: updatedAgents,
        clearDefaultAiAgentId: s.defaultAiAgentId == agent.id,
        modelAgentBindings: updatedBindings,
      ),
    );
    if (mounted) {
      setState(() => _statusMessage = '已删除 Agent.md「${agent.name}」');
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final s = widget.settings;

    return Scaffold(
      backgroundColor: tokens.canvasBg,
      appBar: AppBar(
        title: const Text('Agent.md 列表'),
        actions: <Widget>[
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: MinimalPill(
              label: '新增',
              icon: Icons.add_rounded,
              selected: true,
              onTap: () => _openAgentEditor(),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        children: <Widget>[
          if (_statusMessage != null) ...<Widget>[
            FloatingCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Text(
                _statusMessage!,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: tokens.accent),
              ),
            ),
            const SizedBox(height: 12),
          ],
          _AgentProfileCard(
            agent: AiAgentProfile.builtInDefault,
            onTap: _openBuiltInPreview,
            trailing: <Widget>[
              const MinimalPill(label: '内置', selected: true),
              const SizedBox(width: 6),
              MinimalPill(label: '查看', onTap: _openBuiltInPreview),
            ],
          ),
          for (final agent in s.aiAgents) ...<Widget>[
            const SizedBox(height: 12),
            _AgentProfileCard(
              agent: agent,
              onTap: () => _openAgentEditor(agent),
              trailing: <Widget>[
                MinimalPill(
                  label: agent.hasRemoteSource ? '远程' : '自定义',
                ),
                if (agent.hasRemoteSource && widget.onImportRemoteAgentMd != null)
                  IconButton(
                    tooltip: '刷新远程规范',
                    icon: _refreshingAgentId == agent.id
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.refresh_rounded, size: 18),
                    onPressed: _refreshingAgentId == agent.id
                        ? null
                        : () => unawaited(_refreshRemoteAgent(agent)),
                  ),
                IconButton(
                  tooltip: '编辑规范',
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  onPressed: () => _openAgentEditor(agent),
                ),
                IconButton(
                  tooltip: '删除规范',
                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                  onPressed: () => _deleteAgent(agent),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _AgentProfileCard extends StatelessWidget {
  const _AgentProfileCard({
    required this.agent,
    required this.onTap,
    required this.trailing,
  });

  final AiAgentProfile agent;
  final VoidCallback onTap;
  final List<Widget> trailing;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;

    return FloatingCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: <Widget>[
          Icon(
            agent.builtIn
                ? Icons.auto_awesome_outlined
                : (agent.hasRemoteSource
                      ? Icons.cloud_outlined
                      : Icons.description_outlined),
            size: 18,
            color: tokens.accent,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              agent.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ),
          ...trailing,
        ],
      ),
    );
  }
}
