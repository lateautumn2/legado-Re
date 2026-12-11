import 'dart:async';

import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';

class ThemeConfigScreen extends StatelessWidget {
  const ThemeConfigScreen({
    super.key,
    required this.settings,
    required this.onUpdateSettings,
  });

  final AppSettings settings;
  final ValueChanged<AppSettings> onUpdateSettings;

  String _themeLabel(ThemePreset preset) {
    switch (preset) {
      case ThemePreset.system:
        return '跟随系统';
      case ThemePreset.paperLight:
        return '纸感浅色';
      case ThemePreset.warmPaper:
        return '护眼暖纸';
      case ThemePreset.inkDark:
        return '暗夜深色';
    }
  }

  String _accentLabel(AccentPreset accent) {
    switch (accent) {
      case AccentPreset.slateTeal:
        return '青黛';
      case AccentPreset.terracotta:
        return '陶土';
      case AccentPreset.indigoInk:
        return '靛蓝';
      case AccentPreset.forestMoss:
        return '苔绿';
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: tokens.canvasBg,
      appBar: AppBar(title: const Text('主题设置')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        children: <Widget>[
          FloatingCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const MinimalSectionHeader(
                  title: '纸感主题与极简线条',
                  subtitle: 'Floating Card + Minimalist Lines',
                ),
                const SizedBox(height: 12),
                Column(
                  children: <Widget>[
                    for (var i = 0;
                        i < ThemePreset.values.length;
                        i += 2) ...<Widget>[
                      if (i > 0) const SizedBox(height: 10),
                      Row(
                        children: <Widget>[
                          for (var j = i;
                              j < i + 2 && j < ThemePreset.values.length;
                              j++) ...<Widget>[
                            if (j > i) const SizedBox(width: 10),
                            Expanded(
                              child: PaperThemeSwatch(
                                preset: ThemePreset.values[j],
                                accentPreset: settings.accentPreset,
                                label: _themeLabel(ThemePreset.values[j]),
                                selected: settings.themePreset ==
                                    ThemePreset.values[j],
                                onTap: () => onUpdateSettings(
                                  settings.copyWith(
                                    themePreset: ThemePreset.values[j],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 14),
                const HairlineDivider(),
                const SizedBox(height: 12),
                Text('低饱和强调色', style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 10),
                Row(
                  children: AccentPreset.values.map((accent) {
                    final selected = settings.accentPreset == accent;
                    final swatch =
                        AppTokens.accentSwatchColor(accent, isDark: isDark);
                    return Expanded(
                      child: InkWell(
                        onTap: () => onUpdateSettings(
                          settings.copyWith(accentPreset: accent),
                        ),
                        borderRadius: BorderRadius.circular(12),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Column(
                            children: <Widget>[
                              Container(
                                width: 32,
                                height: 32,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: tokens.cardSurface,
                                  border: Border.all(
                                    color: selected
                                        ? swatch
                                        : tokens.hairlineBorder,
                                    width: selected ? 2.0 : tokens.hairlineWidth,
                                  ),
                                ),
                                padding: const EdgeInsets.all(4),
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: swatch,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 5),
                              Text(
                                _accentLabel(accent),
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: selected
                                      ? tokens.inkPrimary
                                      : tokens.inkMuted,
                                  fontWeight: selected
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }).toList(growable: false),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class AiConfigScreen extends StatefulWidget {
  const AiConfigScreen({
    super.key,
    required this.settings,
    required this.onUpdateSettings,
    this.onFetchModels,
    this.onTestMcpServer,
  });

  final AppSettings settings;
  final ValueChanged<AppSettings> onUpdateSettings;
  final Future<List<String>> Function(String baseUrl, String apiKey)?
      onFetchModels;
  final Future<int> Function(AiMcpServerConfig server)? onTestMcpServer;

  @override
  State<AiConfigScreen> createState() => _AiConfigScreenState();
}

class _AiConfigScreenState extends State<AiConfigScreen> {
  late final TextEditingController _baseUrlController;
  late final TextEditingController _apiKeyController;
  late final TextEditingController _modelController;
  bool _obscureKey = true;
  bool _fetchingModels = false;
  String? _aiStatus;

  @override
  void initState() {
    super.initState();
    _baseUrlController = TextEditingController(text: widget.settings.aiBaseUrl);
    _apiKeyController = TextEditingController(text: widget.settings.aiApiKey);
    _modelController = TextEditingController(text: widget.settings.aiModel);
  }

  @override
  void dispose() {
    _baseUrlController.dispose();
    _apiKeyController.dispose();
    _modelController.dispose();
    super.dispose();
  }

  Future<void> _handleFetchModels() async {
    final fetcher = widget.onFetchModels;
    if (fetcher == null) {
      return;
    }
    final baseUrl = _baseUrlController.text.trim();
    final apiKey = _apiKeyController.text.trim();
    if (baseUrl.isEmpty) {
      setState(() => _aiStatus = '请先填写 Base URL');
      return;
    }
    setState(() {
      _fetchingModels = true;
      _aiStatus = null;
    });
    try {
      final models = await fetcher(baseUrl, apiKey);
      if (!mounted) {
        return;
      }
      setState(() {
        _fetchingModels = false;
        _aiStatus = models.isEmpty ? '服务端未返回可用模型列表' : '已获取 ${models.length} 个模型';
      });
      if (models.isNotEmpty) {
        _openModelPickerSheet(models);
      }
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _fetchingModels = false;
        _aiStatus = '获取模型失败: $error';
      });
    }
  }

  void _openModelPickerSheet(List<String> models) {
    unawaited(
      showFloatingSheet<void>(
        context: context,
        title: '选择可用模型 (${models.length})',
        builder: (sheetContext) => SizedBox(
          height: 360,
          child: ListView.separated(
            itemCount: models.length,
            separatorBuilder: (_, _) => const HairlineDivider(),
            itemBuilder: (ctx, index) {
              final id = models[index];
              final selected = id == widget.settings.aiModel;
              return MinimalSettingRow(
                title: id,
                trailing: selected
                    ? Icon(Icons.check_rounded, color: ctx.tokens.accent)
                    : null,
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _modelController.text = id;
                  widget.onUpdateSettings(
                    widget.settings.copyWith(aiModel: id),
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }

  void _openAddMcpSheet() {
    unawaited(
      showFloatingSheet<void>(
        context: context,
        title: '添加 MCP 工具服务器',
        builder: (sheetContext) => _AddMcpSheetBody(
          onSave: (name, endpoint, authHeader) {
            final nextItem = AiMcpServerConfig(
              id: 'mcp-${DateTime.now().millisecondsSinceEpoch}',
              name: name,
              endpoint: endpoint,
              enabled: true,
              authHeader: authHeader,
            );
            widget.onUpdateSettings(
              widget.settings.copyWith(
                mcpServers: <AiMcpServerConfig>[
                  ...widget.settings.mcpServers,
                  nextItem,
                ],
              ),
            );
            Navigator.of(sheetContext).pop();
          },
        ),
      ),
    );
  }

  Future<void> _testMcp(AiMcpServerConfig server) async {
    final tester = widget.onTestMcpServer;
    if (tester == null) {
      return;
    }
    setState(() => _aiStatus = '正在探测 MCP 服务器「${server.name}」...');
    try {
      final count = await tester(server);
      if (mounted) {
        setState(() => _aiStatus = '「${server.name}」连接成功，发现 $count 个可用工具');
      }
    } catch (error) {
      if (mounted) {
        setState(() => _aiStatus = '「${server.name}」连接失败: $error');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final s = widget.settings;

    return Scaffold(
      backgroundColor: tokens.canvasBg,
      appBar: AppBar(title: const Text('AI 设置')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        children: <Widget>[
          FloatingCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                MinimalSettingRow(
                  icon: Icons.touch_app_outlined,
                  title: '长按右下角搜索键打开 AI 助手',
                  trailing: Switch.adaptive(
                    value: s.aiAssistantEnabled,
                    onChanged: (v) => widget.onUpdateSettings(
                      s.copyWith(aiAssistantEnabled: v),
                    ),
                  ),
                ),
                const HairlineDivider(),
                const SizedBox(height: 12),
                Text(
                  'OpenAI 兼容 Base URL',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: 6),
                _ConfigTextField(
                  controller: _baseUrlController,
                  hint: '例如: https://api.openai.com/v1',
                  onChanged: (v) =>
                      widget.onUpdateSettings(s.copyWith(aiBaseUrl: v.trim())),
                ),
                const SizedBox(height: 12),
                Text('API Key', style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 6),
                _ConfigTextField(
                  controller: _apiKeyController,
                  hint: 'sk-...',
                  obscureText: _obscureKey,
                  suffix: IconButton(
                    icon: Icon(
                      _obscureKey
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                      size: 18,
                    ),
                    onPressed: () => setState(() => _obscureKey = !_obscureKey),
                  ),
                  onChanged: (v) =>
                      widget.onUpdateSettings(s.copyWith(aiApiKey: v.trim())),
                ),
                const SizedBox(height: 12),
                Row(
                  children: <Widget>[
                    Text(
                      '默认模型名称',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const Spacer(),
                    if (widget.onFetchModels != null)
                      MinimalPill(
                        label: _fetchingModels ? '获取中...' : '获取模型列表',
                        selected: true,
                        onTap: _fetchingModels ? null : _handleFetchModels,
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                _ConfigTextField(
                  controller: _modelController,
                  hint: 'gpt-4o-mini',
                  onChanged: (v) => widget.onUpdateSettings(
                    s.copyWith(
                      aiModel: v.trim().isEmpty ? 'gpt-4o-mini' : v.trim(),
                    ),
                  ),
                ),
                if (_aiStatus != null) ...<Widget>[
                  const SizedBox(height: 10),
                  Text(
                    _aiStatus!,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: tokens.accent,
                        ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          FloatingCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                MinimalSectionHeader(
                  title: 'MCP 工具服务器',
                  subtitle: 'Streamable HTTP JSON-RPC 2.0 外部工具扩展',
                  trailingLabel: '添加',
                  onTrailingTap: _openAddMcpSheet,
                ),
                const SizedBox(height: 10),
                if (s.mcpServers.isEmpty)
                  Text(
                    '尚未配置外部 MCP 服务器。阅读R已内置书架查询、阅读统计与全网搜书工具。',
                    style: Theme.of(context).textTheme.bodySmall,
                  )
                else
                  for (var i = 0; i < s.mcpServers.length; i++) ...<Widget>[
                    if (i > 0) const HairlineDivider(),
                    Builder(
                      builder: (context) {
                        final server = s.mcpServers[i];
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Row(
                            children: <Widget>[
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Text(
                                      server.name,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleSmall,
                                    ),
                                    Text(
                                      server.endpoint,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                              if (widget.onTestMcpServer != null)
                                MinimalPill(
                                  label: '测试',
                                  onTap: () => unawaited(_testMcp(server)),
                                ),
                              const SizedBox(width: 6),
                              Switch.adaptive(
                                value: server.enabled,
                                onChanged: (val) {
                                  final updated = List<AiMcpServerConfig>.from(
                                    s.mcpServers,
                                  );
                                  updated[i] = server.copyWith(enabled: val);
                                  widget.onUpdateSettings(
                                    s.copyWith(mcpServers: updated),
                                  );
                                },
                              ),
                              IconButton(
                                tooltip: '删除',
                                icon: const Icon(
                                  Icons.delete_outline_rounded,
                                  size: 18,
                                ),
                                onPressed: () {
                                  final updated = List<AiMcpServerConfig>.from(
                                    s.mcpServers,
                                  )..removeAt(i);
                                  widget.onUpdateSettings(
                                    s.copyWith(mcpServers: updated),
                                  );
                                },
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class BackupConfigScreen extends StatefulWidget {
  const BackupConfigScreen({
    super.key,
    required this.settings,
    required this.onUpdateSettings,
    this.onTestWebDav,
    this.onPushWebDav,
    this.onPullWebDav,
    this.onExportLocalJson,
    this.onImportLocalJson,
  });

  final AppSettings settings;
  final ValueChanged<AppSettings> onUpdateSettings;
  final Future<bool> Function()? onTestWebDav;
  final Future<String> Function()? onPushWebDav;
  final Future<String> Function()? onPullWebDav;
  final Future<String> Function()? onExportLocalJson;
  final Future<String> Function()? onImportLocalJson;

  @override
  State<BackupConfigScreen> createState() => _BackupConfigScreenState();
}

class _BackupConfigScreenState extends State<BackupConfigScreen> {
  late final TextEditingController _webDavController;
  late final TextEditingController _accountController;
  late final TextEditingController _passwordController;
  bool _obscurePassword = true;
  bool _busy = false;
  String? _statusMessage;
  bool _webDavBusy = false;

  @override
  void initState() {
    super.initState();
    _webDavController = TextEditingController(text: widget.settings.webDavUrl);
    _accountController = TextEditingController(
      text: widget.settings.webDavAccount,
    );
    _passwordController = TextEditingController(
      text: widget.settings.webDavPassword,
    );
  }

  @override
  void dispose() {
    _webDavController.dispose();
    _accountController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _runAction(
    Future<String> Function() task, {
    bool webDav = false,
  }) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _webDavBusy = webDav;
      if (!webDav) _statusMessage = null;
    });
    String message;
    try {
      message = await task();
    } catch (error) {
      message = '操作失败: $error';
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _webDavBusy = false;
      if (!webDav) _statusMessage = message;
    });
    if (webDav && ModalRoute.of(context)?.isCurrent != false) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(message),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final s = widget.settings;

    return Scaffold(
      backgroundColor: tokens.canvasBg,
      appBar: AppBar(title: const Text('备份与恢复')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        children: <Widget>[
          FloatingCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const MinimalSectionHeader(
                  title: 'WebDAV 云端同步',
                  subtitle: '支持坚果云、Nextcloud 等标准 WebDAV Basic Auth 服务',
                ),
                const SizedBox(height: 12),
                Text('服务器目录地址', style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 6),
                _ConfigTextField(
                  controller: _webDavController,
                  hint: 'https://dav.jianguoyun.com/dav/legado/',
                  onChanged: (v) =>
                      widget.onUpdateSettings(s.copyWith(webDavUrl: v.trim())),
                ),
                const SizedBox(height: 10),
                Text('账号', style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 6),
                _ConfigTextField(
                  controller: _accountController,
                  hint: 'WebDAV 用户名/邮箱',
                  onChanged: (v) => widget.onUpdateSettings(
                    s.copyWith(webDavAccount: v.trim()),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  '密码 / 应用密码',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: 6),
                _ConfigTextField(
                  controller: _passwordController,
                  hint: '输入 WebDAV 密码或应用专用密码',
                  obscureText: _obscurePassword,
                  suffix: IconButton(
                    icon: Icon(
                      _obscurePassword
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                      size: 18,
                    ),
                    onPressed: () =>
                        setState(() => _obscurePassword = !_obscurePassword),
                  ),
                  onChanged: (v) => widget.onUpdateSettings(
                    s.copyWith(webDavPassword: v),
                  ),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    MinimalPill(
                      label: '测试连接',
                      onTap: _busy || widget.onTestWebDav == null
                          ? null
                          : () => unawaited(
                                _runAction(() async {
                                  final ok = await widget.onTestWebDav!();
                                  return ok
                                      ? 'WebDAV 连接测试通过'
                                      : 'WebDAV 服务未返回成功状态';
                                }, webDav: true),
                              ),
                    ),
                    MinimalPill(
                      label: '上传到 WebDAV',
                      selected: true,
                      onTap: _busy || widget.onPushWebDav == null
                          ? null
                          : () => unawaited(_runAction(widget.onPushWebDav!, webDav: true)),
                    ),
                    MinimalPill(
                      label: '从 WebDAV 恢复',
                      onTap: _busy || widget.onPullWebDav == null
                          ? null
                          : () => unawaited(_runAction(widget.onPullWebDav!, webDav: true)),
                    ),
                  ],
                ),
                if (_webDavBusy) ...<Widget>[
                  const SizedBox(height: 12),
                  const LinearProgressIndicator(minHeight: 2),
                ],
                const SizedBox(height: 16),
                const HairlineDivider(),
                const SizedBox(height: 12),
                const MinimalSectionHeader(title: '同步时机'),
                MinimalSettingRow(
                  title: '打开应用时同步',
                  subtitle: '启动后拉取已勾选的内容',
                  trailing: Switch.adaptive(
                    value: s.webDavSync.syncOnOpen,
                    onChanged: (value) => widget.onUpdateSettings(
                      s.copyWith(webDavSync: s.webDavSync.copyWith(syncOnOpen: value)),
                    ),
                  ),
                ),
                MinimalSettingRow(
                  title: '退出应用前同步',
                  subtitle: '关闭时上传；移动端也会在进入后台时尝试上传',
                  trailing: Switch.adaptive(
                    value: s.webDavSync.syncOnClose,
                    onChanged: (value) => widget.onUpdateSettings(
                      s.copyWith(webDavSync: s.webDavSync.copyWith(syncOnClose: value)),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                const MinimalSectionHeader(title: '同步内容'),
                MinimalSettingRow(
                  title: '同步在线书籍',
                  subtitle: '书架与阅读进度，不上传在线章节缓存',
                  trailing: Switch.adaptive(
                    value: s.webDavSync.onlineBooks,
                    onChanged: (value) => widget.onUpdateSettings(
                      s.copyWith(webDavSync: s.webDavSync.copyWith(onlineBooks: value)),
                    ),
                  ),
                ),
                MinimalSettingRow(
                  title: '同步本地书籍',
                  subtitle: '上传已导入的正文，不含原始文件和 EPUB 图片',
                  trailing: Switch.adaptive(
                    value: s.webDavSync.localBooks,
                    onChanged: (value) => widget.onUpdateSettings(
                      s.copyWith(webDavSync: s.webDavSync.copyWith(localBooks: value)),
                    ),
                  ),
                ),
                MinimalSettingRow(
                  title: '同步书源',
                  subtitle: '仅同步书源规则，不同步运行变量',
                  trailing: Switch.adaptive(
                    value: s.webDavSync.bookSources,
                    onChanged: (value) => widget.onUpdateSettings(
                      s.copyWith(webDavSync: s.webDavSync.copyWith(bookSources: value)),
                    ),
                  ),
                ),
                MinimalSettingRow(
                  title: '同步书签与笔记',
                  subtitle: '恢复时需要对应的书已在书架中',
                  trailing: Switch.adaptive(
                    value: s.webDavSync.annotations,
                    onChanged: (value) => widget.onUpdateSettings(
                      s.copyWith(webDavSync: s.webDavSync.copyWith(annotations: value)),
                    ),
                  ),
                ),
                MinimalSettingRow(
                  title: '同步阅读记录',
                  subtitle: '书籍阅读时长和每日统计',
                  trailing: Switch.adaptive(
                    value: s.webDavSync.readRecords,
                    onChanged: (value) => widget.onUpdateSettings(
                      s.copyWith(webDavSync: s.webDavSync.copyWith(readRecords: value)),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          FloatingCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const MinimalSectionHeader(
                  title: '本地 JSON 备份与恢复',
                  subtitle: '导出完整书架、分组、书源、书签、替换规则、阅读记录与设置',
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    MinimalPill(
                      label: '导出备份 JSON',
                      selected: true,
                      onTap: _busy || widget.onExportLocalJson == null
                          ? null
                          : () =>
                              unawaited(_runAction(widget.onExportLocalJson!)),
                    ),
                    MinimalPill(
                      label: '导入备份 JSON',
                      onTap: _busy || widget.onImportLocalJson == null
                          ? null
                          : () =>
                              unawaited(_runAction(widget.onImportLocalJson!)),
                    ),
                  ],
                ),
                if (_busy && !_webDavBusy) ...<Widget>[
                  const SizedBox(height: 12),
                  const LinearProgressIndicator(minHeight: 2),
                ],
                if (_statusMessage != null) ...<Widget>[
                  const SizedBox(height: 12),
                  Text(
                    _statusMessage!,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: tokens.accent,
                        ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ConfigTextField extends StatelessWidget {
  const _ConfigTextField({
    required this.controller,
    required this.hint,
    required this.onChanged,
    this.obscureText = false,
    this.suffix,
  });

  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onChanged;
  final bool obscureText;
  final Widget? suffix;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: tokens.cardSurfaceSubtle,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: tokens.hairlineBorder,
          width: tokens.hairlineWidth,
        ),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: TextField(
              controller: controller,
              obscureText: obscureText,
              onChanged: onChanged,
              decoration: InputDecoration(
                hintText: hint,
                hintStyle: TextStyle(color: tokens.inkMuted, fontSize: 12.5),
                border: InputBorder.none,
                isDense: true,
              ),
              style: TextStyle(color: tokens.inkPrimary, fontSize: 13),
            ),
          ),
          if (suffix != null) suffix!,
        ],
      ),
    );
  }
}

class _AddMcpSheetBody extends StatefulWidget {
  const _AddMcpSheetBody({required this.onSave});

  final void Function(String name, String endpoint, String authHeader) onSave;

  @override
  State<_AddMcpSheetBody> createState() => _AddMcpSheetBodyState();
}

class _AddMcpSheetBodyState extends State<_AddMcpSheetBody> {
  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _endpointCtrl = TextEditingController();
  final TextEditingController _authCtrl = TextEditingController();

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
      children: <Widget>[
        TextField(
          controller: _nameCtrl,
          decoration: const InputDecoration(
            labelText: '名称',
            hintText: '例如: 本地检索 MCP',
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
          decoration: const InputDecoration(
            labelText: 'Authorization 请求头 (可选)',
            hintText: 'Bearer xxx',
            border: OutlineInputBorder(),
            isDense: true,
          ),
        ),
        const SizedBox(height: 14),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: <Widget>[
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
                if (endpoint.isEmpty) {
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
