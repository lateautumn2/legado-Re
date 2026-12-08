import 'dart:async';

import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';

class CacheManageScreen extends StatefulWidget {
  const CacheManageScreen({
    super.key,
    required this.onCountCachedChapters,
    required this.onClearCachedChapters,
  });

  final Future<int> Function() onCountCachedChapters;
  final Future<int> Function() onClearCachedChapters;

  @override
  State<CacheManageScreen> createState() => _CacheManageScreenState();
}

class _CacheManageScreenState extends State<CacheManageScreen> {
  int? _cachedCount;
  bool _clearing = false;

  @override
  void initState() {
    super.initState();
    unawaited(_reloadCount());
  }

  Future<void> _reloadCount() async {
    final count = await widget.onCountCachedChapters();
    if (mounted) {
      setState(() => _cachedCount = count);
    }
  }

  Future<void> _clearCache() async {
    if (_clearing) {
      return;
    }
    setState(() => _clearing = true);
    try {
      final cleared = await widget.onClearCachedChapters();
      await _reloadCount();
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('已清理 $cleared 章在线正文缓存'),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _clearing = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;

    return Scaffold(
      backgroundColor: tokens.canvasBg,
      appBar: AppBar(title: const Text('缓存管理')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        children: <Widget>[
          FloatingCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const MinimalSectionHeader(
                  title: '在线章节正文缓存',
                  subtitle: '清理不会影响本地导入书籍与阅读进度',
                ),
                const SizedBox(height: 12),
                MinimalSettingRow(
                  icon: Icons.article_outlined,
                  title: '当前已缓存在线章节数',
                  trailing: MinimalPill(
                    label: _cachedCount == null ? '统计中...' : '$_cachedCount 章',
                  ),
                ),
                const HairlineDivider(),
                const SizedBox(height: 14),
                Align(
                  alignment: Alignment.centerRight,
                  child: MinimalPill(
                    label: _clearing ? '清理中...' : '清理在线正文缓存',
                    selected: true,
                    onTap: _clearing ? null : _clearCache,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
