import 'dart:async';

import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';

class McpServersScreen extends StatefulWidget {
  const McpServersScreen({
    super.key,
    required this.settings,
    required this.onUpdateSettings,
    this.onTestMcpServer,
  });

  final AppSettings settings;
  final ValueChanged<AppSettings> onUpdateSettings;
  final Future<int> Function(AiMcpServerConfig server)? onTestMcpServer;

  @override
  State<McpServersScreen> createState() => _McpServersScreenState();
}

class _McpServersScreenState extends State<McpServersScreen> {
  String? _statusMessage;
  String? _testingServerId;

  void _openEditor({AiMcpServerConfig? existing}) {
    unawaited(
      showFloatingSheet<void>(
        context: context,
        title: existing == null ? '添加 MCP 服务器' : '编辑 MCP 服务器',
        builder: (sheetContext) => _McpServerEditorBody(
          initial: existing,
          onSave: (name, endpoint, authHeader) {
            final s = widget.settings;
            final updated = List<AiMcpServerConfig>.from(s.mcpServers);
            if (existing == null) {
              updated.add(
                AiMcpServerConfig(
                  id: 'mcp-${DateTime.now().microsecondsSinceEpoch}',
                  name: name,
                  endpoint: endpoint,
                  authHeader: authHeader,
                  enabled: true,
                ),
              );
            } else {
              final idx = updated.indexWhere((e) => e.id == existing.id);
              if (idx >= 0) {
                updated[idx] = existing.copyWith(
                  name: name,
                  endpoint: endpoint,
                  authHeader: authHeader,
                );
              }
            }
            widget.onUpdateSettings(s.copyWith(mcpServers: updated));
            Navigator.of(sheetContext).pop();
          },
        ),
      ),
    );
  }

  Future<void> _testServer(AiMcpServerConfig server) async {
    final tester = widget.onTestMcpServer;
    if (tester == null || _testingServerId != null) return;
    setState(() {
      _testingServerId = server.id;
      _statusMessage = '正在探测「${server.name}」...';
    });
    try {
      final count = await tester(server);
      if (mounted) {
        setState(() {
          _testingServerId = null;
          _statusMessage = '「${server.name}」连接正常，发现 $count 个工具';
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _testingServerId = null;
          _statusMessage = '「${server.name}」连接失败: $error';
        });
      }
    }
  }

  Future<void> _deleteServer(AiMcpServerConfig server) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除 MCP 服务器'),
        content: Text('确定删除「${server.name}」吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final s = widget.settings;
    widget.onUpdateSettings(
      s.copyWith(
        mcpServers: s.mcpServers
            .where((item) => item.id != server.id)
            .toList(growable: false),
      ),
    );
    setState(() => _statusMessage = '已删除「${server.name}」');
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final servers = widget.settings.mcpServers;

    return Scaffold(
      backgroundColor: tokens.canvasBg,
      appBar: AppBar(
        title: const Text('MCP 服务管理'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: MinimalPill(
              label: '添加',
              icon: Icons.add_rounded,
              selected: true,
              onTap: _openEditor,
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
        children: [
          if (_statusMessage != null) ...[
            FloatingCard(
              elevated: false,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Text(
                _statusMessage!,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (servers.isEmpty)
            FloatingCard(
              child: Text(
                '尚未配置外部 MCP 服务器。阅读 Re 已内置书架查询、阅读统计与全网搜书工具。',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            )
          else
            for (var i = 0; i < servers.length; i++) ...[
              if (i > 0) const SizedBox(height: 10),
              Builder(
                builder: (context) {
                  final server = servers[i];
                  return FloatingCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                server.name,
                                style: Theme.of(context).textTheme.titleSmall,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                server.endpoint,
                                style: Theme.of(context).textTheme.bodySmall,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        if (widget.onTestMcpServer != null)
                          MinimalPill(
                            label: _testingServerId == server.id ? '探测中' : '测试',
                            onTap: _testingServerId != null
                                ? null
                                : () => unawaited(_testServer(server)),
                          ),
                        const SizedBox(width: 4),
                        Switch.adaptive(
                          value: server.enabled,
                          onChanged: (val) {
                            final updated = List<AiMcpServerConfig>.from(servers);
                            updated[i] = server.copyWith(enabled: val);
                            widget.onUpdateSettings(
                              widget.settings.copyWith(mcpServers: updated),
                            );
                          },
                        ),
                        IconButton(
                          tooltip: '编辑',
                          visualDensity: VisualDensity.compact,
                          icon: Icon(
                            Icons.edit_outlined,
                            size: 18,
                            color: tokens.inkMuted,
                          ),
                          onPressed: () => _openEditor(existing: server),
                        ),
                        IconButton(
                          tooltip: '删除',
                          visualDensity: VisualDensity.compact,
                          icon: Icon(
                            Icons.delete_outline_rounded,
                            size: 18,
                            color: tokens.inkMuted,
                          ),
                          onPressed: () => unawaited(_deleteServer(server)),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],
        ],
      ),
    );
  }
}

class _McpServerEditorBody extends StatefulWidget {
  const _McpServerEditorBody({
    this.initial,
    required this.onSave,
  });

  final AiMcpServerConfig? initial;
  final void Function(String name, String endpoint, String authHeader) onSave;

  @override
  State<_McpServerEditorBody> createState() => _McpServerEditorBodyState();
}

class _McpServerEditorBodyState extends State<_McpServerEditorBody> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _endpointCtrl;
  late final TextEditingController _authCtrl;
  bool _obscureAuth = true;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.initial?.name ?? '');
    _endpointCtrl = TextEditingController(text: widget.initial?.endpoint ?? '');
    _authCtrl = TextEditingController(text: widget.initial?.authHeader ?? '');
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _endpointCtrl.dispose();
    _authCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _nameCtrl,
          decoration: const InputDecoration(
            labelText: '名称',
            hintText: '例如：本地检索 MCP',
            border: OutlineInputBorder(),
            isDense: true,
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _endpointCtrl,
          decoration: const InputDecoration(
            labelText: 'Streamable HTTP 地址',
            hintText: 'https://mcp.example.com/mcp',
            border: OutlineInputBorder(),
            isDense: true,
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _authCtrl,
          obscureText: _obscureAuth,
          decoration: InputDecoration(
            labelText: 'Authorization 请求头（可选）',
            hintText: 'Bearer ...',
            border: const OutlineInputBorder(),
            isDense: true,
            suffixIcon: IconButton(
              icon: Icon(
                _obscureAuth
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
                size: 18,
              ),
              onPressed: () => setState(() => _obscureAuth = !_obscureAuth),
            ),
          ),
        ),
        if (_errorText != null) ...[
          const SizedBox(height: 8),
          Text(
            _errorText!,
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(color: Colors.redAccent),
          ),
        ],
        const SizedBox(height: 14),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            MinimalPill(
              label: '取消',
              onTap: () => Navigator.of(context).pop(),
            ),
            const SizedBox(width: 8),
            MinimalPill(
              label: '保存',
              selected: true,
              onTap: () {
                final endpoint = _endpointCtrl.text.trim();
                final parsed = Uri.tryParse(endpoint);
                if (parsed == null ||
                    (parsed.scheme != 'http' && parsed.scheme != 'https') ||
                    parsed.host.isEmpty) {
                  setState(() => _errorText = '请输入有效的 http:// 或 https:// 地址');
                  return;
                }
                widget.onSave(
                  _nameCtrl.text.trim().isEmpty
                      ? 'MCP 服务'
                      : _nameCtrl.text.trim(),
                  endpoint,
                  _authCtrl.text.trim(),
                );
              },
            ),
          ],
        ),
      ],
    );
  }
}
