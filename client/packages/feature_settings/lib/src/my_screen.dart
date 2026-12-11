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
    required this.onOpenSources,
    required this.onOpenTxtTocRules,
    required this.onOpenReplaceRules,
    required this.onOpenDictRules,
    required this.onOpenThemeSettings,
    required this.onOpenReadingSettings,
    required this.onOpenSourceSettings,
    required this.onOpenAiSettings,
    required this.onOpenBackupRestore,
    required this.onOpenCacheManage,
    required this.onOpenBookmarks,
    required this.onOpenAbout,
  });

  final AppSettings settings;
  final int sourceCount;
  final int replaceRuleCount;
  final int bookmarkCount;
  final VoidCallback onOpenSources;
  final VoidCallback onOpenTxtTocRules;
  final VoidCallback onOpenReplaceRules;
  final VoidCallback onOpenDictRules;
  final VoidCallback onOpenThemeSettings;
  final VoidCallback onOpenReadingSettings;
  final VoidCallback onOpenSourceSettings;
  final VoidCallback onOpenAiSettings;
  final VoidCallback onOpenBackupRestore;
  final VoidCallback onOpenCacheManage;
  final VoidCallback onOpenBookmarks;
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
  });

  final String group;
  final String title;
  final String subtitle;
  final IconData icon;
  final String searchKeywords;
  final VoidCallback onTap;
}

class _MyScreenState extends State<MyScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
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
        title: '主题设置',
        subtitle: '纸张质感底色与低饱和强调色定制',
        icon: Icons.palette_outlined,
        searchKeywords: '主题模式 日间 夜间 纸感 暖纸 暗夜 外观 颜色 强调色 青黛 陶土 靛蓝 苔绿',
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
        subtitle: '查看和清理各类缓存与本机备份',
        icon: Icons.storage_outlined,
        searchKeywords: '缓存 清理 空间 正文',
        onTap: widget.onOpenCacheManage,
      ),
      _MyEntry(
        group: '工具与其他',
        title: '阅读设置',
        subtitle: '书架排序、显示类型与继续阅读',
        icon: Icons.chrome_reader_mode_outlined,
        searchKeywords: '书架 排序 小说 漫画 视频 听书 动画 继续阅读 净化 正文替换 开关',
        onTap: widget.onOpenReadingSettings,
      ),
      _MyEntry(
        group: '工具与其他',
        title: '书源设置',
        subtitle: '缓存、自动更新、远程解析与线程数',
        icon: Icons.settings_ethernet_rounded,
        searchKeywords: '缓存 章数 自动更新 搜索线程 更新线程 远端 代理 换源',
        onTap: widget.onOpenSourceSettings,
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
        title: '关于',
        subtitle: '阅读 Re 项目介绍、用户协议与隐私声明',
        icon: Icons.info_outline_rounded,
        searchKeywords: '关于 阅读 Re 版本 开源 用户协议 隐私声明',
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
