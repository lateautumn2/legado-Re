import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:feature_settings/src/appearance_panel.dart';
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

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final bottomPadding = MediaQuery.paddingOf(context).bottom + 24;
    final settings = widget.settings;

    return ListView(
      padding: EdgeInsets.fromLTRB(20, 18, 20, bottomPadding),
      children: <Widget>[
        const MinimalPageHeader(
          eyebrow: 'PREFERENCES',
          title: '设置',
          subtitle: '外观、阅读与书源偏好',
        ),
        const SizedBox(height: 18),
        AppearancePanel(settings: settings, onUpdateSettings: widget.onUpdateSettings),
        const SizedBox(height: 18),
        // Card 2: 阅读与书架默认设置
        FloatingCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const MinimalSectionHeader(title: '阅读与书架默认设置'),
              const SizedBox(height: 6),
              MinimalSettingRow(
                icon: Icons.dashboard_outlined,
                title: '书架布局',
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    MinimalPill(
                      label: '网格',
                      selected:
                          settings.bookshelfLayout == BookshelfLayout.grid,
                      onTap: () => widget.onUpdateSettings(
                        settings.copyWith(
                          bookshelfLayout: BookshelfLayout.grid,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    MinimalPill(
                      label: '列表',
                      selected:
                          settings.bookshelfLayout == BookshelfLayout.list,
                      onTap: () => widget.onUpdateSettings(
                        settings.copyWith(
                          bookshelfLayout: BookshelfLayout.list,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const HairlineDivider(),
              MinimalSettingRow(
                icon: Icons.layers_outlined,
                title: '预加载章数',
                subtitle: '当前预加载 ${settings.preloadChapterCount} 章',
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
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
                    const SizedBox(width: 6),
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
              ),
              const HairlineDivider(),
              MinimalSettingRow(
                icon: Icons.cleaning_services_outlined,
                title: '正文净化替换规则',
                subtitle: '自动过滤常见网页广告与乱码片段',
                trailing: Switch.adaptive(
                  value: settings.enableReplaceRules,
                  onChanged: (value) => widget.onUpdateSettings(
                    settings.copyWith(enableReplaceRules: value),
                  ),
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
              const SizedBox(height: 4),
              MinimalSettingRow(
                icon: Icons.hub_outlined,
                title: '书源导入与解析规则',
                subtitle: '支持标准 Legado JSON 书源导入与路由',
                onTap: widget.onOpenSources,
              ),
              const HairlineDivider(),
              MinimalSettingRow(
                icon: Icons.cloud_sync_outlined,
                title: 'WebDAV 同步状态',
                trailing: MinimalPill(
                  label: settings.webDavUrl.isEmpty ? '待 M4 配置' : '已连接',
                ),
              ),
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
              const SizedBox(height: 6),
              MinimalSettingRow(
                icon: Icons.auto_awesome_outlined,
                title: '默认 AI 模型',
                trailing: MinimalPill(label: settings.aiModel, selected: true),
              ),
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
