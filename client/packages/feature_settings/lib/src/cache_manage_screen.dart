import 'dart:async';

import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';

class CacheCategory {
  const CacheCategory({
    required this.title,
    required this.description,
    required this.icon,
    this.measure,
    this.clear,
    this.unavailableLabel,
    this.confirmClear,
  });

  final String title;
  final String description;
  final IconData icon;
  final Future<String> Function()? measure;
  final Future<String> Function()? clear;
  final String? unavailableLabel;
  final String? confirmClear;
}

class CacheManageScreen extends StatefulWidget {
  const CacheManageScreen({super.key, required this.categories});

  final List<CacheCategory> categories;

  @override
  State<CacheManageScreen> createState() => _CacheManageScreenState();
}

class _CacheManageScreenState extends State<CacheManageScreen> {
  final _usage = <String, String>{};
  String? _active;

  @override
  void initState() {
    super.initState();
    for (final category in widget.categories) {
      unawaited(_reload(category));
    }
  }

  Future<void> _reload(CacheCategory category) async {
    final measure = category.measure;
    if (measure == null) return;
    String usage;
    try {
      usage = await measure();
    } catch (_) {
      usage = '无法统计';
    }
    if (mounted) setState(() => _usage[category.title] = usage);
  }

  Future<void> _clear(CacheCategory category) async {
    final operation = category.clear;
    if (_active != null || operation == null) return;
    setState(() => _active = category.title);
    try {
      if (category.confirmClear case final message?) {
        final approved = await showAppDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: Text('删除${category.title}？'),
            content: Text(message),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('取消'),
              ),
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: const Text('删除备份'),
              ),
            ],
          ),
        );
        if (!mounted || approved != true) return;
      }
      final result = await operation();
      if (mounted) _showResult(result);
    } catch (_) {
      if (mounted) _showResult('清理未完成，请稍后重试');
    } finally {
      await _reload(category);
      if (mounted) setState(() => _active = null);
    }
  }

  void _showResult(String message) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(behavior: SnackBarBehavior.floating, content: Text(message)),
    );

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.tokens.canvasBg,
    appBar: AppBar(title: const Text('缓存管理')),
    body: ListView.separated(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
      itemCount: widget.categories.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final category = widget.categories[index];
        final usage = category.measure == null
            ? category.unavailableLabel
            : _usage[category.title] ?? '统计中…';
        return FloatingCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              MinimalSettingRow(
                icon: category.icon,
                title: category.title,
                subtitle: category.description,
              ),
              if (usage != null || category.clear != null) ...[
                const HairlineDivider(),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        usage ?? '',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                    if (category.clear != null)
                      MinimalPill(
                        label: _active == category.title
                            ? '处理中…'
                            : category.confirmClear == null
                            ? '清理'
                            : '删除备份',
                        onTap: _active == null ? () => _clear(category) : null,
                      ),
                  ],
                ),
              ],
            ],
          ),
        );
      },
    ),
  );
}
