import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';

class MyScreen extends StatelessWidget {
  const MyScreen({
    super.key,
    required this.onOpenSources,
    required this.onOpenTxtTocRules,
    required this.onOpenReplaceRules,
    required this.onOpenDictRules,
    required this.onOpenThemeSettings,
    required this.onOpenReadingSettings,
    required this.onOpenSourceSettings,
    required this.onOpenAiSettings,
    this.onOpenTtsSettings,
    required this.onOpenBackupRestore,
    required this.onOpenCacheManage,
    required this.onOpenBookmarks,
    required this.onOpenAbout,
  });

  final VoidCallback onOpenSources;
  final VoidCallback onOpenTxtTocRules;
  final VoidCallback onOpenReplaceRules;
  final VoidCallback onOpenDictRules;
  final VoidCallback onOpenThemeSettings;
  final VoidCallback onOpenReadingSettings;
  final VoidCallback onOpenSourceSettings;
  final VoidCallback onOpenAiSettings;
  final VoidCallback? onOpenTtsSettings;
  final VoidCallback onOpenBackupRestore;
  final VoidCallback onOpenCacheManage;
  final VoidCallback onOpenBookmarks;
  final VoidCallback onOpenAbout;

  List<_MyEntry> _buildEntries() {
    return <_MyEntry>[
      _MyEntry(
        group: '外观与阅读',
        title: '主题设置',
        icon: Icons.palette_outlined,
        onTap: onOpenThemeSettings,
      ),
      _MyEntry(
        group: '外观与阅读',
        title: '阅读设置',
        icon: Icons.chrome_reader_mode_outlined,
        onTap: onOpenReadingSettings,
      ),
      _MyEntry(
        group: '外观与阅读',
        title: '书签',
        icon: Icons.bookmarks_outlined,
        onTap: onOpenBookmarks,
      ),
      _MyEntry(
        group: '内容与规则',
        title: '书源管理',
        icon: Icons.hub_outlined,
        onTap: onOpenSources,
      ),
      _MyEntry(
        group: '内容与规则',
        title: '书源设置',
        icon: Icons.settings_ethernet_rounded,
        onTap: onOpenSourceSettings,
      ),
      _MyEntry(
        group: '内容与规则',
        title: 'TXT 目录规则',
        icon: Icons.format_list_bulleted_rounded,
        onTap: onOpenTxtTocRules,
      ),
      _MyEntry(
        group: '内容与规则',
        title: '替换净化',
        icon: Icons.cleaning_services_outlined,
        onTap: onOpenReplaceRules,
      ),
      _MyEntry(
        group: '内容与规则',
        title: '字典规则',
        icon: Icons.menu_book_outlined,
        onTap: onOpenDictRules,
      ),
      _MyEntry(
        group: '智能与朗读',
        title: 'AI 设置',
        icon: Icons.auto_awesome_outlined,
        onTap: onOpenAiSettings,
      ),
      if (onOpenTtsSettings != null)
        _MyEntry(
          group: '智能与朗读',
          title: 'TTS 管理',
          icon: Icons.record_voice_over_outlined,
          onTap: onOpenTtsSettings!,
        ),
      _MyEntry(
        group: '数据与存储',
        title: '备份与恢复',
        icon: Icons.cloud_sync_outlined,
        onTap: onOpenBackupRestore,
      ),
      _MyEntry(
        group: '数据与存储',
        title: '缓存管理',
        icon: Icons.storage_outlined,
        onTap: onOpenCacheManage,
      ),
      _MyEntry(
        group: '其他',
        title: '关于',
        icon: Icons.info_outline_rounded,
        onTap: onOpenAbout,
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final topPadding = MediaQuery.paddingOf(context).top;
    final bottomPadding =
        MediaQuery.paddingOf(context).bottom +
        AdaptiveShell.floatingDockReserveHeight +
        24;

    final finish = AppComponentStyle.of(context);
    final gutter = finish.pageGutter;
    final grouped = <String, List<_MyEntry>>{};
    for (final entry in _buildEntries()) {
      grouped.putIfAbsent(entry.group, () => <_MyEntry>[]).add(entry);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        ColoredBox(
          color: context.tokens.canvasBg,
          child: Padding(
            padding: EdgeInsets.fromLTRB(gutter, topPadding + 12, gutter, 12),
            child: Text(
              '设置',
              style: Theme.of(
                context,
              ).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
        ),
        Expanded(
          child: ListView(
            padding: EdgeInsets.fromLTRB(gutter, 8, gutter, bottomPadding),
            children: <Widget>[
              ...grouped.entries.map((section) {
                return Padding(
                  padding: EdgeInsets.only(bottom: finish.cardGap),
                  child: FloatingCard(
                    padding: const EdgeInsets.fromLTRB(8, 16, 8, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: finish.rowGutter,
                          ),
                          child: MinimalSectionHeader(title: section.key),
                        ),
                        const SizedBox(height: 4),
                        ...List<Widget>.generate(section.value.length, (index) {
                          final entry = section.value[index];
                          return Column(
                            children: <Widget>[
                              if (index > 0) const HairlineDivider(),
                              MinimalSettingRow(
                                icon: entry.icon,
                                title: entry.title,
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

class _MyEntry {
  const _MyEntry({
    required this.group,
    required this.title,
    required this.icon,
    required this.onTap,
  });

  final String group;
  final String title;
  final IconData icon;
  final VoidCallback onTap;
}
