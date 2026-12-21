import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';

class SourceSettingsScreen extends StatelessWidget {
  const SourceSettingsScreen({
    super.key,
    required this.settings,
    required this.onUpdateSettings,
  });

  final AppSettings settings;
  final ValueChanged<AppSettings> onUpdateSettings;

  Future<void> _editNumber(
    BuildContext context, {
    required String title,
    required int current,
    required int min,
    required int max,
    int step = 1,
    required String unit,
    required ValueChanged<int> save,
  }) async {
    var next = current.clamp(min, max).toDouble();
    final value = await showFloatingSheet<int>(
      context: context,
      title: title,
      builder: (context) => StatefulBuilder(
        builder: (context, refresh) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('${next.round()} $unit', textAlign: TextAlign.center),
            Slider(
              min: min.toDouble(),
              max: max.toDouble(),
              divisions: (max - min) ~/ step,
              value: next,
              label: '${next.round()} $unit',
              onChanged: (v) => refresh(() => next = v),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: MinimalPill(
                label: '保存',
                selected: true,
                onTap: () => Navigator.of(context).pop(next.round()),
              ),
            ),
          ],
        ),
      ),
    );
    if (context.mounted && value != null) save(value);
  }

  Future<void> _editEndpoint(BuildContext context) async {
    var draft = settings.remoteParserEndpoint;
    String? error;
    final endpoint = await showFloatingSheet<String>(
      context: context,
      title: '远程解析地址',
      builder: (context) => StatefulBuilder(
        builder: (context, refresh) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FloatingInput(
              initialValue: draft,
              hint: 'https://your-parser.example.com',
              literal: true,
              onChanged: (value) => draft = value,
            ),
            if (error != null)
              Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: MinimalPill(
                label: '保存',
                selected: true,
                onTap: () {
                  final value = draft.trim();
                  final uri = Uri.tryParse(value);
                  if (value.isNotEmpty &&
                      (uri == null ||
                          uri.host.isEmpty ||
                          uri.userInfo.isNotEmpty ||
                          (uri.scheme != 'https' && uri.scheme != 'http'))) {
                    refresh(() => error = '请输入 HTTP 或 HTTPS 地址');
                    return;
                  }
                  Navigator.of(context).pop(value);
                },
              ),
            ),
          ],
        ),
      ),
    );
    if (context.mounted && endpoint != null) {
      onUpdateSettings(settings.copyWith(remoteParserEndpoint: endpoint));
    }
  }

  @override
  Widget build(BuildContext context) {
    final config = settings.sourceSettings;
    void update(SourceSettings next) {
      onUpdateSettings(settings.copyWith(sourceSettings: next));
    }

    Widget number(
      String title,
      IconData icon,
      int value,
      int min,
      int max,
      String unit,
      ValueChanged<int> save, {
      int step = 1,
      String? subtitle,
    }) => MinimalSettingRow(
      title: title,
      icon: icon,
      subtitle: subtitle,
      trailing: Text('$value $unit'),
      onTap: () => _editNumber(
        context,
        title: title,
        current: value,
        min: min,
        max: max,
        step: step,
        unit: unit,
        save: save,
      ),
    );

    return Scaffold(
      backgroundColor: context.tokens.canvasBg,
      appBar: AppBar(title: const Text('书源设置')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        children: [
          FloatingCard(
            child: Column(
              children: [
                number(
                  '缓存章数',
                  Icons.layers_outlined,
                  settings.preloadChapterCount,
                  0,
                  20,
                  '章',
                  (value) => onUpdateSettings(
                    settings.copyWith(preloadChapterCount: value),
                  ),
                  subtitle: '预缓存接下来的在线小说章节，0 章关闭',
                ),
                const HairlineDivider(),
                MinimalSettingRow(
                  title: '自动更新',
                  subtitle: '在前台空闲时定期更新在线书架目录，阅读中暂停',
                  icon: Icons.update,
                  trailing: Switch.adaptive(
                    value: config.autoUpdate,
                    onChanged: (value) =>
                        update(config.copyWith(autoUpdate: value)),
                  ),
                ),
                const HairlineDivider(),
                number(
                  '更新间隔',
                  Icons.schedule_outlined,
                  config.updateIntervalMinutes,
                  15,
                  1440,
                  '分钟',
                  (value) =>
                      update(config.copyWith(updateIntervalMinutes: value)),
                  step: 15,
                ),
                const HairlineDivider(),
                MinimalSettingRow(
                  title: '远程解析',
                  subtitle: '允许使用配置好的解析代理',
                  icon: Icons.cloud_outlined,
                  trailing: Switch.adaptive(
                    value: config.remoteParsingEnabled,
                    onChanged: (value) =>
                        update(config.copyWith(remoteParsingEnabled: value)),
                  ),
                ),
                MinimalSettingRow(
                  title: '远程解析地址',
                  subtitle: settings.remoteParserEndpoint.isEmpty
                      ? '未配置'
                      : '已配置',
                  onTap: () => _editEndpoint(context),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          FloatingCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const MinimalSectionHeader(title: '并发线程'),
                number(
                  '搜索线程',
                  Icons.search_rounded,
                  config.searchConcurrency,
                  1,
                  16,
                  '个',
                  (value) => update(config.copyWith(searchConcurrency: value)),
                ),
                const HairlineDivider(),
                number(
                  '更新线程',
                  Icons.sync_rounded,
                  config.updateConcurrency,
                  1,
                  16,
                  '个',
                  (value) => update(config.copyWith(updateConcurrency: value)),
                ),
                const HairlineDivider(),
                number(
                  '缓存线程',
                  Icons.download_outlined,
                  config.cacheConcurrency,
                  1,
                  8,
                  '个',
                  (value) => update(config.copyWith(cacheConcurrency: value)),
                ),
                const HairlineDivider(),
                number(
                  '下载线程',
                  Icons.downloading_rounded,
                  config.downloadConcurrency,
                  1,
                  8,
                  '个',
                  (value) => update(config.copyWith(downloadConcurrency: value)),
                  subtitle: '离线下载 TXT / EPUB 时的并发章节数',
                ),
                const HairlineDivider(),
                number(
                  '换源线程',
                  Icons.swap_horiz_rounded,
                  config.switchSourceConcurrency,
                  1,
                  16,
                  '个',
                  (value) =>
                      update(config.copyWith(switchSourceConcurrency: value)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
