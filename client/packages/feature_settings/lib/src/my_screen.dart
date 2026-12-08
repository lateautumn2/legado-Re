import 'dart:async';

import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';

class MyScreen extends StatefulWidget {
  const MyScreen({
    super.key,
    required this.settings,
    required this.sourceCount,
    required this.replaceRuleCount,
    required this.bookmarkCount,
    required this.onUpdateSettings,
    required this.onOpenSources,
    required this.onOpenTxtTocRules,
    required this.onOpenReplaceRules,
    required this.onOpenDictRules,
    required this.onOpenThemeSettings,
    required this.onOpenAiSettings,
    required this.onOpenBackupRestore,
    required this.onOpenCacheManage,
    required this.onOpenOtherSettings,
    required this.onOpenBookmarks,
    required this.onOpenReadRecord,
    required this.onOpenAbout,
  });

  final AppSettings settings;
  final int sourceCount;
  final int replaceRuleCount;
  final int bookmarkCount;
  final ValueChanged<AppSettings> onUpdateSettings;
  final VoidCallback onOpenSources;
  final VoidCallback onOpenTxtTocRules;
  final VoidCallback onOpenReplaceRules;
  final VoidCallback onOpenDictRules;
  final VoidCallback onOpenThemeSettings;
  final VoidCallback onOpenAiSettings;
  final VoidCallback onOpenBackupRestore;
  final VoidCallback onOpenCacheManage;
  final VoidCallback onOpenOtherSettings;
  final VoidCallback onOpenBookmarks;
  final VoidCallback onOpenReadRecord;
  final VoidCallback onOpenAbout;

  @override
  State<MyScreen> createState() => _MyScreenState();
}

class _MyEntry {
  const _MyEntry({
    required this.group,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.searchKeywords,
    required this.onTap,
    this.trailing,
  });

  final String group;
  final String title;
  final String subtitle;
  final IconData icon;
  final String searchKeywords;
  final VoidCallback onTap;
  final Widget? trailing;
}

class _MyScreenState extends State<MyScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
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

  void _openThemeModePicker() {
    unawaited(
      showFloatingSheet<void>(
        context: context,
        title: '主题模式',
        builder: (sheetContext) {
          final tokens = sheetContext.tokens;
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: ThemePreset.values.map((preset) {
              final selected = widget.settings.themePreset == preset;
              return MinimalSettingRow(
                title: _themeLabel(preset),
                trailing: selected
                    ? Icon(Icons.check_rounded, size: 18, color: tokens.accent)
                    : null,
                onTap: () {
                  widget.onUpdateSettings(
                    widget.settings.copyWith(themePreset: preset),
                  );
                  Navigator.of(sheetContext).pop();
                },
              );
            }).toList(growable: false),
          );
        },
      ),
    );
  }

  List<_MyEntry> _buildEntries() {
    return <_MyEntry>[
      _MyEntry(
        group: '内容与规则',
        title: '书源管理',
        subtitle: '导入、启用或移除 Legado 书源 (${widget.sourceCount})',
        icon: Icons.hub_outlined,
        searchKeywords: '书源 导入 json url legado',
        onTap: widget.onOpenSources,
      ),
      _MyEntry(
        group: '内容与规则',
        title: 'TXT 目录规则',
        subtitle: '查看本地 TXT 分章识别正则规则',
        icon: Icons.format_list_bulleted_rounded,
        searchKeywords: 'txt 目录 分章 正则',
        onTap: widget.onOpenTxtTocRules,
      ),
      _MyEntry(
        group: '内容与规则',
        title: '替换净化',
        subtitle: '正文广告与乱码净化规则 (${widget.replaceRuleCount})',
        icon: Icons.cleaning_services_outlined,
        searchKeywords: '替换 净化 广告 正则',
        onTap: widget.onOpenReplaceRules,
      ),
      _MyEntry(
        group: '内容与规则',
        title: '字典规则',
        subtitle: '查词与扩展词典接口配置',
        icon: Icons.menu_book_outlined,
        searchKeywords: '字典 词典 查词',
        onTap: widget.onOpenDictRules,
      ),
      _MyEntry(
        group: '外观与 AI',
        title: '主题模式',
        subtitle: _themeLabel(widget.settings.themePreset),
        icon: Icons.brightness_6_outlined,
        searchKeywords: '主题 日间 夜间 纸感 暖纸 暗夜',
        onTap: _openThemeModePicker,
        trailing: MinimalPill(
          label: _themeLabel(widget.settings.themePreset),
          selected: true,
        ),
      ),
      _MyEntry(
        group: '外观与 AI',
        title: '主题设置',
        subtitle: '纸张质感底色与低饱和强调色定制',
        icon: Icons.palette_outlined,
        searchKeywords: '外观 颜色 强调色 青黛 陶土 靛蓝 苔绿',
        onTap: widget.onOpenThemeSettings,
      ),
      _MyEntry(
        group: '外观与 AI',
        title: 'AI 设置',
        subtitle: '模型 ${widget.settings.aiModel} - 长按搜索键开关与接口配置',
        icon: Icons.auto_awesome_outlined,
        searchKeywords: 'ai 助手 模型 api key baseurl mcp',
        onTap: widget.onOpenAiSettings,
      ),
      _MyEntry(
        group: '同步与存储',
        title: '备份与恢复',
        subtitle: widget.settings.webDavUrl.isEmpty
            ? 'WebDAV 云同步与本地备份'
            : widget.settings.webDavUrl,
        icon: Icons.cloud_sync_outlined,
        searchKeywords: 'webdav 备份 恢复 同步 导出 导入',
        onTap: widget.onOpenBackupRestore,
      ),
      _MyEntry(
        group: '同步与存储',
        title: '缓存管理',
        subtitle: '清理在线书籍章节正文缓存',
        icon: Icons.storage_outlined,
        searchKeywords: '缓存 清理 空间 正文',
        onTap: widget.onOpenCacheManage,
      ),
      _MyEntry(
        group: '工具与其他',
        title: '其他设置',
        subtitle: '书架排序、列数、预加载章数、自动换源与远端代理',
        icon: Icons.tune_rounded,
        searchKeywords: '预加载 换源 列数 排序 远端 代理 替换开关',
        onTap: widget.onOpenOtherSettings,
      ),
      _MyEntry(
        group: '工具与其他',
        title: '书签',
        subtitle: '查看全部书籍书签与笔记 (${widget.bookmarkCount})',
        icon: Icons.bookmarks_outlined,
        searchKeywords: '书签 笔记 摘录',
        onTap: widget.onOpenBookmarks,
      ),
      _MyEntry(
        group: '工具与其他',
        title: '阅读记录',
        subtitle: '查看每日统计、热力图与阅读目标',
        icon: Icons.bar_chart_rounded,
        searchKeywords: '阅读 记录 统计 热力图 目标',
        onTap: widget.onOpenReadRecord,
      ),
      _MyEntry(
        group: '工具与其他',
        title: '关于',
        subtitle: '阅读R 多端重构版说明与模块精简清单',
        icon: Icons.info_outline_rounded,
        searchKeywords: '关于 版本 架构 开源',
        onTap: widget.onOpenAbout,
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final bottomPadding =
        MediaQuery.paddingOf(context).bottom +
        AdaptiveShell.floatingDockReserveHeight +
        24;

    final allEntries = _buildEntries();
    final q = _query.trim().toLowerCase();
    final visible = q.isEmpty
        ? allEntries
        : allEntries
            .where(
              (item) =>
                  item.title.toLowerCase().contains(q) ||
                  item.subtitle.toLowerCase().contains(q) ||
                  item.searchKeywords.toLowerCase().contains(q),
            )
            .toList(growable: false);

    final grouped = <String, List<_MyEntry>>{};
    for (final entry in visible) {
      grouped.putIfAbsent(entry.group, () => <_MyEntry>[]).add(entry);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Text(
                    '我的',
                    style: Theme.of(context)
                        .textTheme
                        .headlineMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              FloatingCard(
                elevated: false,
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                borderRadius: 16,
                child: Row(
                  children: <Widget>[
                    Icon(
                      Icons.search_rounded,
                      size: 18,
                      color: tokens.inkMuted,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _searchController,
                        onChanged: (value) => setState(() => _query = value),
                        decoration: InputDecoration(
                          hintText: '搜索设置与功能',
                          hintStyle:
                              TextStyle(color: tokens.inkMuted, fontSize: 13),
                          border: InputBorder.none,
                          isDense: true,
                        ),
                        style:
                            TextStyle(color: tokens.inkPrimary, fontSize: 13.5),
                      ),
                    ),
                    if (_query.isNotEmpty)
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        icon: Icon(
                          Icons.close_rounded,
                          size: 17,
                          color: tokens.inkMuted,
                        ),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _query = '');
                        },
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const HairlineDivider(),
        Expanded(
          child: ListView(
            padding: EdgeInsets.fromLTRB(20, 14, 20, bottomPadding),
            children: <Widget>[
              if (grouped.isEmpty)
                FloatingCard(
                  child: Text(
                    '未找到匹配的设置项',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                )
              else
                ...grouped.entries.map((section) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: FloatingCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          MinimalSectionHeader(title: section.key),
                          const SizedBox(height: 4),
                          ...List<Widget>.generate(section.value.length, (index) {
                            final entry = section.value[index];
                            return Column(
                              children: <Widget>[
                                if (index > 0) const HairlineDivider(),
                                MinimalSettingRow(
                                  icon: entry.icon,
                                  title: entry.title,
                                  subtitle: entry.subtitle,
                                  trailing: entry.trailing,
                                  onTap: entry.onTap,
                                ),
                              ],
                            );
                          }),
                        ],
                      ),
                    ),
                  );
                }),
            ],
          ),
        ),
      ],
    );
  }
}
