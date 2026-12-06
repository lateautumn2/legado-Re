import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.settings,
    required this.onUpdateSettings,
    required this.onOpenSources,
  });

  final AppSettings settings;
  final ValueChanged<AppSettings> onUpdateSettings;
  final VoidCallback onOpenSources;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController _remoteEndpointController;

  @override
  void initState() {
    super.initState();
    _remoteEndpointController =
        TextEditingController(text: widget.settings.remoteParserEndpoint);
  }

  @override
  void didUpdateWidget(covariant SettingsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.settings.remoteParserEndpoint !=
            widget.settings.remoteParserEndpoint &&
        _remoteEndpointController.text !=
            widget.settings.remoteParserEndpoint) {
      _remoteEndpointController.text = widget.settings.remoteParserEndpoint;
    }
  }

  @override
  void dispose() {
    _remoteEndpointController.dispose();
    super.dispose();
  }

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
    final bottomPadding = MediaQuery.paddingOf(context).bottom + 24;
    final settings = widget.settings;

    return ListView(
      padding: EdgeInsets.fromLTRB(20, 18, 20, bottomPadding),
      children: <Widget>[
        Text('设置', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 2),
        Text(
          '4 张悬浮卡收敛核心偏好 - 告别历史冗余开关',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 16),
        // Card 1: 外观与主题
        FloatingCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const MinimalSectionHeader(
                title: '外观与主题',
                subtitle: 'Floating Card + Minimalist Lines',
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: ThemePreset.values.map((preset) {
                  return MinimalPill(
                    label: _themeLabel(preset),
                    selected: settings.themePreset == preset,
                    onTap: () => widget.onUpdateSettings(
                      settings.copyWith(themePreset: preset),
                    ),
                  );
                }).toList(growable: false),
              ),
              const SizedBox(height: 14),
              const HairlineDivider(),
              const SizedBox(height: 12),
              Text(
                '低饱和强调色',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: AccentPreset.values.map((accent) {
                  return MinimalPill(
                    label: _accentLabel(accent),
                    selected: settings.accentPreset == accent,
                    onTap: () => widget.onUpdateSettings(
                      settings.copyWith(accentPreset: accent),
                    ),
                  );
                }).toList(growable: false),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        // Card 2: 阅读与书架默认设置
        FloatingCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const MinimalSectionHeader(title: '阅读与书架默认设置'),
              const SizedBox(height: 10),
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      '书架布局',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ),
                  MinimalPill(
                    label: '网格',
                    selected:
                        settings.bookshelfLayout == BookshelfLayout.grid,
                    onTap: () => widget.onUpdateSettings(
                      settings.copyWith(bookshelfLayout: BookshelfLayout.grid),
                    ),
                  ),
                  const SizedBox(width: 8),
                  MinimalPill(
                    label: '列表',
                    selected:
                        settings.bookshelfLayout == BookshelfLayout.list,
                    onTap: () => widget.onUpdateSettings(
                      settings.copyWith(bookshelfLayout: BookshelfLayout.list),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const HairlineDivider(),
              const SizedBox(height: 10),
              Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          '预加载章数',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        Text(
                          '当前预加载 ${settings.preloadChapterCount} 章',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  MinimalPill(
                    label: '-1',
                    onTap: settings.preloadChapterCount > 1
                        ? () => widget.onUpdateSettings(
                              settings.copyWith(
                                preloadChapterCount:
                                    settings.preloadChapterCount - 1,
                              ),
                            )
                        : null,
                  ),
                  const SizedBox(width: 8),
                  MinimalPill(
                    label: '+1',
                    onTap: settings.preloadChapterCount < 10
                        ? () => widget.onUpdateSettings(
                              settings.copyWith(
                                preloadChapterCount:
                                    settings.preloadChapterCount + 1,
                              ),
                            )
                        : null,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              const HairlineDivider(),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  '正文净化替换规则',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                subtitle: Text(
                  '自动过滤常见网页广告与乱码片段',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                value: settings.enableReplaceRules,
                onChanged: (value) => widget.onUpdateSettings(
                  settings.copyWith(enableReplaceRules: value),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        // Card 3: 书源与同步
        FloatingCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              MinimalSectionHeader(
                title: '书源与同步',
                trailingLabel: '书源管理',
                onTrailingTap: widget.onOpenSources,
              ),
              const SizedBox(height: 10),
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      'WebDAV 同步状态',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ),
                  MinimalPill(
                    label: settings.webDavUrl.isEmpty ? '待 M4 配置' : '已连接',
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const HairlineDivider(),
              const SizedBox(height: 12),
              Text(
                '远端解析代理地址 (后续扩展预留)',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(
                  color: tokens.cardSurfaceSubtle,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: tokens.hairlineBorder,
                    width: tokens.hairlineWidth,
                  ),
                ),
                child: TextField(
                  controller: _remoteEndpointController,
                  onChanged: (value) => widget.onUpdateSettings(
                    settings.copyWith(remoteParserEndpoint: value.trim()),
                  ),
                  decoration: InputDecoration(
                    hintText: '可选: https://your-parser.example.com',
                    hintStyle: TextStyle(color: tokens.inkMuted, fontSize: 12.5),
                    border: InputBorder.none,
                    isDense: true,
                  ),
                  style: TextStyle(color: tokens.inkPrimary, fontSize: 13),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        // Card 4: AI 与保留扩展模块
        FloatingCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const MinimalSectionHeader(
                title: 'AI 与保留扩展模块',
                subtitle: '已移除弹幕、RSS、订阅源与本地 Web 服务',
              ),
              const SizedBox(height: 10),
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      '默认 AI 模型',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ),
                  MinimalPill(label: settings.aiModel, selected: true),
                ],
              ),
              const SizedBox(height: 12),
              const HairlineDivider(),
              const SizedBox(height: 12),
              const Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  MinimalPill(label: 'AI 助手: 已保留', selected: true),
                  MinimalPill(label: '听书 TTS: 已保留', selected: true),
                  MinimalPill(label: '漫画阅读: 已保留', selected: true),
                  MinimalPill(label: '纯净视频: 已保留 (无弹幕)', selected: true),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
