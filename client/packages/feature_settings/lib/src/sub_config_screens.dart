import 'dart:async';

import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:feature_settings/src/ai_agent_sheets.dart';
import 'package:feature_settings/src/ai_provider_sheet.dart';
import 'package:feature_settings/src/appearance_panel.dart';
import 'package:material_ui/material_ui.dart';

class ThemeConfigScreen extends StatelessWidget {
  const ThemeConfigScreen({
    super.key,
    required this.settings,
    required this.onUpdateSettings,
  });

  final AppSettings settings;
  final ValueChanged<AppSettings> onUpdateSettings;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('主题设置'), centerTitle: true),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 880),
              child: AppearancePanel(
                settings: settings,
                onUpdateSettings: onUpdateSettings,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

enum _ProviderRowAction { fetchModels, delete }

class AiConfigScreen extends StatefulWidget {
  const AiConfigScreen({
    super.key,
    required this.settings,
    required this.onUpdateSettings,
    this.onFetchModels,
    this.onOpenAgentManage,
    this.onOpenMcpManage,
  });

  final AppSettings settings;
  final ValueChanged<AppSettings> onUpdateSettings;
  final Future<List<String>> Function(String baseUrl, String apiKey)?
      onFetchModels;
  final VoidCallback? onOpenAgentManage;
  final VoidCallback? onOpenMcpManage;

  @override
  State<AiConfigScreen> createState() => _AiConfigScreenState();
}

class _AiConfigScreenState extends State<AiConfigScreen> {
  static const String _legacyProviderId = '__legacy_provider__';
  static const EdgeInsets _providerTagPadding = EdgeInsets.symmetric(
    horizontal: 7,
    vertical: 2.5,
  );

  final Map<String, GlobalKey> _rowMenuAnchors = <String, GlobalKey>{};
  final TextEditingController _filterController = TextEditingController();
  String _filter = '';
  bool _fetchingModels = false;
  String? _aiStatus;

  @override
  void dispose() {
    _filterController.dispose();
    super.dispose();
  }

  List<AiProviderConfig> _effectiveProviders(AppSettings s) {
    if (s.aiProviders.isNotEmpty) {
      return s.aiProviders;
    }
    if (s.aiBaseUrl.trim().isNotEmpty || s.aiApiKey.trim().isNotEmpty) {
      return <AiProviderConfig>[
        AiProviderConfig(
          id: _legacyProviderId,
          name: inferProviderName(s.aiBaseUrl),
          baseUrl: s.aiBaseUrl.trim(),
          apiKey: s.aiApiKey.trim(),
          model: s.aiModel.trim().isEmpty ? 'gpt-4o-mini' : s.aiModel.trim(),
        ),
      ];
    }
    return const <AiProviderConfig>[];
  }

  List<AiProviderConfig> _filteredProviders(List<AiProviderConfig> providers) {
    if (_filter.isEmpty) {
      return providers;
    }
    final q = _filter.toLowerCase();
    return providers
        .where(
          (p) =>
              p.name.toLowerCase().contains(q) ||
              p.model.toLowerCase().contains(q) ||
              p.baseUrl.toLowerCase().contains(q),
        )
        .toList(growable: false);
  }

  bool _isProviderActive(AppSettings s, AiProviderConfig provider) {
    if (provider.id == _legacyProviderId) {
      return s.aiBaseUrl.trim().isNotEmpty || s.aiApiKey.trim().isNotEmpty;
    }
    return s.activeAiProviderId == provider.id;
  }

  AppSettings _materializeProviders(AppSettings s) {
    if (s.aiProviders.isNotEmpty) {
      return s;
    }
    if (s.aiBaseUrl.trim().isEmpty && s.aiApiKey.trim().isEmpty) {
      return s;
    }
    final legacy = AiProviderConfig(
      id: 'provider-legacy-${DateTime.now().microsecondsSinceEpoch}',
      name: inferProviderName(s.aiBaseUrl),
      baseUrl: s.aiBaseUrl.trim(),
      apiKey: s.aiApiKey.trim(),
      model: s.aiModel.trim().isEmpty ? 'gpt-4o-mini' : s.aiModel.trim(),
    );
    return s.upsertAiProvider(legacy, activate: true);
  }

  void _toggleProvider(AiProviderConfig provider, bool enabled) {
    final baseSettings = _materializeProviders(widget.settings);
    final target = provider.id == _legacyProviderId
        ? baseSettings.aiProviders.first
        : provider;
    if (enabled) {
      widget.onUpdateSettings(baseSettings.selectAiProvider(target.id));
      return;
    }
    if (baseSettings.activeAiProviderId == target.id) {
      widget.onUpdateSettings(
        baseSettings.copyWith(
          clearActiveAiProviderId: true,
          aiBaseUrl: '',
          aiApiKey: '',
          aiModel: 'gpt-4o-mini',
        ),
      );
    }
  }

  void _openProviderEditor([AiProviderConfig? existing]) {
    final isLegacyEdit = existing?.id == _legacyProviderId;
    final editorInitial = isLegacyEdit
        ? existing!.copyWith(
            id: 'provider-legacy-${DateTime.now().microsecondsSinceEpoch}',
          )
        : existing;

    unawaited(
      showAiProviderEditorSheet(
        context: context,
        initialProvider: editorInitial,
        onFetchModels: widget.onFetchModels,
        onSave: (saved) {
          final baseSettings = isLegacyEdit
              ? widget.settings
              : _materializeProviders(widget.settings);
          final shouldActivate = existing == null ||
              isLegacyEdit ||
              baseSettings.activeAiProviderId == saved.id;
          widget.onUpdateSettings(
            baseSettings.upsertAiProvider(saved, activate: shouldActivate),
          );
          if (mounted) {
            setState(() => _aiStatus = '已保存 Provider「${saved.name}」');
          }
        },
      ),
    );
  }

  Future<void> _fetchModelsForProvider(AiProviderConfig provider) async {
    final fetcher = widget.onFetchModels;
    if (fetcher == null || _fetchingModels) {
      return;
    }
    if (provider.baseUrl.trim().isEmpty) {
      setState(() => _aiStatus = '「${provider.name}」未配置 Base URL');
      return;
    }
    setState(() {
      _fetchingModels = true;
      _aiStatus = '正在拉取「${provider.name}」可用模型...';
    });
    try {
      final models = await fetcher(provider.baseUrl.trim(), provider.apiKey.trim());
      if (!mounted) {
        return;
      }
      setState(() {
        _fetchingModels = false;
        _aiStatus = models.isEmpty
            ? '「${provider.name}」服务端未返回可用模型列表'
            : '「${provider.name}」已获取 ${models.length} 个模型';
      });
      if (models.isNotEmpty) {
        _openModelPickerSheet(provider, models);
      }
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _fetchingModels = false;
        _aiStatus = '「${provider.name}」获取模型失败: $error';
      });
    }
  }

  void _openModelPickerSheet(AiProviderConfig provider, List<String> models) {
    unawaited(
      showFloatingSheet<void>(
        context: context,
        title: '选择模型 · ${provider.name} (${models.length})',
        builder: (sheetContext) => SizedBox(
          height: 360,
          child: ListView.separated(
            itemCount: models.length,
            separatorBuilder: (_, _) => const HairlineDivider(),
            itemBuilder: (ctx, index) {
              final id = models[index];
              final selected = id == provider.model;
              return MinimalSettingRow(
                title: id,
                trailing: selected
                    ? Icon(Icons.check_rounded, color: ctx.tokens.accent)
                    : null,
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  final currentSettings = widget.settings;
                  final baseSettings = _materializeProviders(currentSettings);
                  AiProviderConfig? target;
                  if (provider.id == _legacyProviderId) {
                    if (baseSettings.aiProviders.isNotEmpty) {
                      target = baseSettings.aiProviders.first;
                    }
                  } else {
                    for (final item in baseSettings.aiProviders) {
                      if (item.id == provider.id) {
                        target = item;
                        break;
                      }
                    }
                  }
                  if (target == null) {
                    if (mounted) {
                      setState(
                        () => _aiStatus = 'Provider「${provider.name}」已删除，未应用模型变更',
                      );
                    }
                    return;
                  }
                  widget.onUpdateSettings(
                    baseSettings.upsertAiProvider(
                      target.copyWith(model: id),
                      activate: _isProviderActive(currentSettings, target),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }

  Future<void> _openProviderMenu(AiProviderConfig provider) async {
    final anchorKey = _rowMenuAnchors[provider.id];
    if (anchorKey == null) {
      return;
    }
    final action = await showFloatingMenu<_ProviderRowAction>(
      context: context,
      anchorKey: anchorKey,
      items: <FloatingMenuItem<_ProviderRowAction>>[
        if (widget.onFetchModels != null)
          const FloatingMenuItem(
            value: _ProviderRowAction.fetchModels,
            label: '获取模型列表',
            icon: Icons.view_list_outlined,
          ),
        const FloatingMenuItem(
          value: _ProviderRowAction.delete,
          label: '删除',
          icon: Icons.delete_outline_rounded,
          destructive: true,
        ),
      ],
    );
    if (!mounted || action == null) {
      return;
    }
    switch (action) {
      case _ProviderRowAction.fetchModels:
        await _fetchModelsForProvider(provider);
      case _ProviderRowAction.delete:
        await _deleteProvider(provider);
    }
  }

  Future<void> _deleteProvider(AiProviderConfig provider) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('删除 Provider'),
        content: Text('确定删除「${provider.name}」吗？其配置的 API Key 将一并移除。'),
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
    if (provider.id == _legacyProviderId) {
      widget.onUpdateSettings(
        widget.settings.copyWith(
          clearActiveAiProviderId: true,
          aiBaseUrl: '',
          aiApiKey: '',
          aiModel: 'gpt-4o-mini',
        ),
      );
    } else {
      widget.onUpdateSettings(widget.settings.deleteAiProvider(provider.id));
    }
    _rowMenuAnchors.remove(provider.id);
    setState(() => _aiStatus = '已删除 Provider「${provider.name}」');
  }

  void _setGlobalAgentSpec(String? agentId) {
    final s = widget.settings;
    final useBuiltIn =
        agentId == null || agentId == AiAgentProfile.builtInDefaultId;
    widget.onUpdateSettings(
      useBuiltIn
          ? s.copyWith(clearDefaultAiAgentId: true)
          : s.copyWith(defaultAiAgentId: agentId),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final s = widget.settings;
    final providers = _effectiveProviders(s);
    final visibleProviders = _filteredProviders(providers);

    return Scaffold(
      backgroundColor: tokens.canvasBg,
      appBar: AppBar(
        title: const Text('AI 设置'),
        actions: <Widget>[
          if (widget.onOpenMcpManage != null)
            IconButton(
              tooltip: 'MCP 管理',
              onPressed: widget.onOpenMcpManage,
              icon: const Icon(Icons.extension_outlined, size: 20),
            ),
          if (widget.onOpenAgentManage != null)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: MinimalPill(
                label: 'Agent 管理',
                icon: Icons.description_outlined,
                onTap: widget.onOpenAgentManage,
              ),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        children: <Widget>[
          FloatingCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                MinimalSettingRow(
                  icon: Icons.touch_app_outlined,
                  title: '长按搜索打开',
                  trailing: Switch.adaptive(
                    value: s.aiAssistantEnabled,
                    onChanged: (v) => widget.onUpdateSettings(
                      s.copyWith(aiAssistantEnabled: v),
                    ),
                  ),
                ),
                const HairlineDivider(),
                MinimalSettingRow(
                  icon: Icons.description_outlined,
                  title: 'Agent规范',
                  trailing: AgentSelectField(
                    agents: s.effectiveAiAgents,
                    value: (s.defaultAiAgentId != null &&
                            s.aiAgents.any((a) => a.id == s.defaultAiAgentId))
                        ? s.defaultAiAgentId
                        : AiAgentProfile.builtInDefaultId,
                    onChanged: _setGlobalAgentSpec,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          MinimalSectionHeader(
            title: 'AI Provider 列表 (${providers.length})',
            trailingLabel: '新增',
            onTrailingTap: () => _openProviderEditor(),
          ),
          if (_aiStatus != null) ...<Widget>[
            const SizedBox(height: 6),
            Text(
              _aiStatus!,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: tokens.accent),
            ),
          ],
          if (providers.length > 1) ...<Widget>[
            const SizedBox(height: 10),
            FloatingCard(
              elevated: false,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              borderRadius: 14,
              child: Row(
                children: <Widget>[
                  Icon(Icons.search_rounded, size: 18, color: tokens.inkMuted),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _filterController,
                      onChanged: (value) =>
                          setState(() => _filter = value.trim()),
                      decoration: InputDecoration(
                        hintText: '筛选 Provider 名称、模型或域名 (${providers.length})',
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
                ],
              ),
            ),
          ],
          const SizedBox(height: 10),
          if (visibleProviders.isEmpty)
            FloatingCard(
              child: Text(
                providers.isEmpty
                    ? '尚未添加 API Provider，点击右上方「新增」配置。'
                    : '暂无匹配的 Provider。',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            )
          else
            for (var i = 0; i < visibleProviders.length; i++) ...<Widget>[
              if (i > 0) const SizedBox(height: 12),
              Builder(
                builder: (context) {
                  final provider = visibleProviders[i];
                  final isActive = _isProviderActive(s, provider);
                  final host = inferProviderName(provider.baseUrl, fallback: '');
                  return FloatingCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                provider.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleSmall,
                              ),
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                children: <Widget>[
                                  MinimalPill(
                                    label: provider.model,
                                    padding: _providerTagPadding,
                                  ),
                                  if (host.isNotEmpty && host != provider.name)
                                    MinimalPill(
                                      label: host,
                                      padding: _providerTagPadding,
                                    ),
                                  if (isActive)
                                    const MinimalPill(
                                      label: '当前启用',
                                      selected: true,
                                      padding: _providerTagPadding,
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        Switch.adaptive(
                          value: isActive,
                          onChanged: (enabled) =>
                              _toggleProvider(provider, enabled),
                        ),
                        IconButton(
                          tooltip: '编辑 Provider',
                          onPressed: () => _openProviderEditor(provider),
                          icon: Icon(
                            Icons.edit_outlined,
                            size: 18,
                            color: tokens.inkMuted,
                          ),
                          visualDensity: VisualDensity.compact,
                        ),
                        IconButton(
                          key: _rowMenuAnchors.putIfAbsent(
                            provider.id,
                            GlobalKey.new,
                          ),
                          tooltip: 'Provider 更多操作',
                          onPressed: () =>
                              unawaited(_openProviderMenu(provider)),
                          icon: Icon(
                            Icons.more_vert_rounded,
                            size: 18,
                            color: tokens.inkMuted,
                          ),
                          visualDensity: VisualDensity.compact,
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
  Timer? _webDavDebounce;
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
  void didUpdateWidget(covariant BackupConfigScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!(_webDavDebounce?.isActive ?? false)) {
      if (widget.settings.webDavUrl != oldWidget.settings.webDavUrl &&
          _webDavController.text != widget.settings.webDavUrl) {
        _webDavController.text = widget.settings.webDavUrl;
      }
      if (widget.settings.webDavAccount != oldWidget.settings.webDavAccount &&
          _accountController.text != widget.settings.webDavAccount) {
        _accountController.text = widget.settings.webDavAccount;
      }
      if (widget.settings.webDavPassword != oldWidget.settings.webDavPassword &&
          _passwordController.text != widget.settings.webDavPassword) {
        _passwordController.text = widget.settings.webDavPassword;
      }
    }
  }

  void _scheduleWebDavSave() {
    _webDavDebounce?.cancel();
    _webDavDebounce = Timer(const Duration(milliseconds: 350), _flushWebDav);
  }

  void _commitWebDavEdits() {
    final nextUrl = _webDavController.text.trim();
    final nextAccount = _accountController.text.trim();
    final nextPassword = _passwordController.text;
    final s = widget.settings;
    if (nextUrl != s.webDavUrl ||
        nextAccount != s.webDavAccount ||
        nextPassword != s.webDavPassword) {
      widget.onUpdateSettings(
        s.copyWith(
          webDavUrl: nextUrl,
          webDavAccount: nextAccount,
          webDavPassword: nextPassword,
        ),
      );
    }
  }

  void _flushWebDav() {
    if (!mounted) return;
    _webDavDebounce?.cancel();
    _webDavDebounce = null;
    _commitWebDavEdits();
  }

  @override
  void dispose() {
    if (_webDavDebounce?.isActive == true) {
      _webDavDebounce?.cancel();
      _webDavDebounce = null;
      _commitWebDavEdits();
    } else {
      _webDavDebounce?.cancel();
      _webDavDebounce = null;
    }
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
    if (webDav) _flushWebDav();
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
    final webDavConfigured = s.webDavUrl.trim().isNotEmpty;

    return Scaffold(
      backgroundColor: tokens.canvasBg,
      appBar: AppBar(title: const Text('备份与恢复')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
        children: <Widget>[
          FloatingCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    const Expanded(
                      child: MinimalSectionHeader(
                        title: 'WebDAV 云端同步',
                        subtitle: '支持坚果云、Nextcloud 等标准 WebDAV Basic Auth 服务',
                      ),
                    ),
                    const SizedBox(width: 8),
                    MinimalPill(
                      label: webDavConfigured ? '已配置' : '未配置',
                      selected: webDavConfigured,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  '服务器目录地址',
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: tokens.inkSecondary,
                        fontWeight: FontWeight.w600,
                      ),
                ),
                const SizedBox(height: 6),
                _ConfigTextField(
                  controller: _webDavController,
                  hint: 'https://dav.jianguoyun.com/dav/legado/',
                  keyboardType: TextInputType.url,
                  onChanged: (_) => _scheduleWebDavSave(),
                ),
                const SizedBox(height: 10),
                Text(
                  '账号',
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: tokens.inkSecondary,
                        fontWeight: FontWeight.w600,
                      ),
                ),
                const SizedBox(height: 6),
                _ConfigTextField(
                  controller: _accountController,
                  hint: 'WebDAV 用户名/邮箱',
                  keyboardType: TextInputType.emailAddress,
                  onChanged: (_) => _scheduleWebDavSave(),
                ),
                const SizedBox(height: 10),
                Text(
                  '密码 / 应用密码',
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: tokens.inkSecondary,
                        fontWeight: FontWeight.w600,
                      ),
                ),
                const SizedBox(height: 6),
                _ConfigTextField(
                  controller: _passwordController,
                  hint: '输入 WebDAV 密码或应用专用密码',
                  obscureText: _obscurePassword,
                  suffix: IconButton(
                    tooltip: _obscurePassword ? '显示密码' : '隐藏密码',
                    visualDensity: VisualDensity.compact,
                    icon: Icon(
                      _obscurePassword
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                      size: 18,
                      color: tokens.inkMuted,
                    ),
                    onPressed: () =>
                        setState(() => _obscurePassword = !_obscurePassword),
                  ),
                  onChanged: (_) => _scheduleWebDavSave(),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    MinimalPill(
                      label: '测试连接',
                      icon: Icons.wifi_tethering_rounded,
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
                      icon: Icons.cloud_upload_outlined,
                      selected: true,
                      onTap: _busy || widget.onPushWebDav == null
                          ? null
                          : () => unawaited(
                                _runAction(widget.onPushWebDav!, webDav: true),
                              ),
                    ),
                    MinimalPill(
                      label: '从 WebDAV 恢复',
                      icon: Icons.cloud_download_outlined,
                      onTap: _busy || widget.onPullWebDav == null
                          ? null
                          : () => unawaited(
                                _runAction(widget.onPullWebDav!, webDav: true),
                              ),
                    ),
                  ],
                ),
                if (_webDavBusy) ...<Widget>[
                  const SizedBox(height: 12),
                  const LinearProgressIndicator(minHeight: 2),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
          const MinimalSectionHeader(title: '同步时机'),
          const SizedBox(height: 8),
          FloatingCard(
            elevated: false,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: Column(
              children: <Widget>[
                MinimalSettingRow(
                  icon: Icons.login_rounded,
                  title: '打开应用时同步',
                  subtitle: '启动后拉取已勾选的内容',
                  trailing: Switch.adaptive(
                    value: s.webDavSync.syncOnOpen,
                    onChanged: (value) => widget.onUpdateSettings(
                      s.copyWith(
                        webDavSync: s.webDavSync.copyWith(syncOnOpen: value),
                      ),
                    ),
                  ),
                ),
                const HairlineDivider(),
                MinimalSettingRow(
                  icon: Icons.logout_rounded,
                  title: '退出应用前同步',
                  subtitle: '关闭时上传；移动端也会在进入后台时尝试上传',
                  trailing: Switch.adaptive(
                    value: s.webDavSync.syncOnClose,
                    onChanged: (value) => widget.onUpdateSettings(
                      s.copyWith(
                        webDavSync: s.webDavSync.copyWith(syncOnClose: value),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          const MinimalSectionHeader(title: '同步内容'),
          const SizedBox(height: 8),
          FloatingCard(
            elevated: false,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: Column(
              children: <Widget>[
                MinimalSettingRow(
                  icon: Icons.cloud_outlined,
                  title: '同步在线书籍',
                  subtitle: '书架与阅读进度，不上传在线章节缓存',
                  trailing: Switch.adaptive(
                    value: s.webDavSync.onlineBooks,
                    onChanged: (value) => widget.onUpdateSettings(
                      s.copyWith(
                        webDavSync: s.webDavSync.copyWith(onlineBooks: value),
                      ),
                    ),
                  ),
                ),
                const HairlineDivider(),
                MinimalSettingRow(
                  icon: Icons.book_outlined,
                  title: '同步本地书籍',
                  subtitle: '上传已导入的正文，不含原始文件和 EPUB 图片',
                  trailing: Switch.adaptive(
                    value: s.webDavSync.localBooks,
                    onChanged: (value) => widget.onUpdateSettings(
                      s.copyWith(
                        webDavSync: s.webDavSync.copyWith(localBooks: value),
                      ),
                    ),
                  ),
                ),
                const HairlineDivider(),
                MinimalSettingRow(
                  icon: Icons.extension_outlined,
                  title: '同步书源',
                  subtitle: '仅同步书源规则，不同步运行变量',
                  trailing: Switch.adaptive(
                    value: s.webDavSync.bookSources,
                    onChanged: (value) => widget.onUpdateSettings(
                      s.copyWith(
                        webDavSync: s.webDavSync.copyWith(bookSources: value),
                      ),
                    ),
                  ),
                ),
                const HairlineDivider(),
                MinimalSettingRow(
                  icon: Icons.bookmarks_outlined,
                  title: '同步书签与笔记',
                  subtitle: '恢复时需要对应的书已在书架中',
                  trailing: Switch.adaptive(
                    value: s.webDavSync.annotations,
                    onChanged: (value) => widget.onUpdateSettings(
                      s.copyWith(
                        webDavSync: s.webDavSync.copyWith(annotations: value),
                      ),
                    ),
                  ),
                ),
                const HairlineDivider(),
                MinimalSettingRow(
                  icon: Icons.bar_chart_outlined,
                  title: '同步阅读记录',
                  subtitle: '书籍阅读时长和每日统计',
                  trailing: Switch.adaptive(
                    value: s.webDavSync.readRecords,
                    onChanged: (value) => widget.onUpdateSettings(
                      s.copyWith(
                        webDavSync: s.webDavSync.copyWith(readRecords: value),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          const MinimalSectionHeader(
            title: '本地 JSON 备份与恢复',
            subtitle: '导出完整书架、分组、书源、书签、替换规则、阅读记录与设置',
          ),
          const SizedBox(height: 8),
          FloatingCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    MinimalPill(
                      label: '导出备份 JSON',
                      icon: Icons.upload_file_outlined,
                      selected: true,
                      onTap: _busy || widget.onExportLocalJson == null
                          ? null
                          : () => unawaited(
                                _runAction(widget.onExportLocalJson!),
                              ),
                    ),
                    MinimalPill(
                      label: '导入备份 JSON',
                      icon: Icons.download_outlined,
                      onTap: _busy || widget.onImportLocalJson == null
                          ? null
                          : () => unawaited(
                                _runAction(widget.onImportLocalJson!),
                              ),
                    ),
                  ],
                ),
                if (_busy && !_webDavBusy) ...<Widget>[
                  const SizedBox(height: 12),
                  const LinearProgressIndicator(minHeight: 2),
                ],
                if (_statusMessage != null) ...<Widget>[
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: tokens.accentSoft,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      _statusMessage!,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: tokens.accent,
                          ),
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
    this.keyboardType,
    this.suffix,
  });

  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onChanged;
  final bool obscureText;
  final TextInputType? keyboardType;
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
              autocorrect: false,
              enableSuggestions: false,
              keyboardType: keyboardType,
              onChanged: onChanged,
              decoration: InputDecoration(
                hintText: hint,
                hintStyle: TextStyle(color: tokens.inkMuted, fontSize: 12.5),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                filled: false,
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
