import 'dart:async';

import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';

/// Safety classification shown on [CacheManageScreen].
enum CacheGroup {
  /// Re-creatable caches that can be safely cleared individually or in bulk.
  safe,

  /// User-facing files that require explicit confirmation before deletion.
  caution,

  /// OS-managed or protected items that the app intentionally never clears.
  protected,
}

class CacheCategory {
  const CacheCategory({
    required this.title,
    required this.description,
    required this.icon,
    this.group = CacheGroup.safe,
    this.measure,
    this.measureBytes,
    this.clear,
    this.unavailableLabel,
    this.confirmClear,
    this.actionLabel,
  });

  final String title;
  final String description;
  final IconData icon;
  final CacheGroup group;
  final Future<String> Function()? measure;
  final Future<int> Function()? measureBytes;
  final Future<String> Function()? clear;
  final String? unavailableLabel;
  final String? confirmClear;
  final String? actionLabel;

  CacheGroup get effectiveGroup {
    if (confirmClear != null) return CacheGroup.caution;
    if (clear == null && group == CacheGroup.safe) return CacheGroup.protected;
    return group;
  }
}

class CacheManageScreen extends StatefulWidget {
  const CacheManageScreen({
    super.key,
    required this.categories,
    this.protectedHints = const <({IconData icon, String title, String detail})>[],
  });

  final List<CacheCategory> categories;
  final List<({IconData icon, String title, String detail})> protectedHints;

  @override
  State<CacheManageScreen> createState() => _CacheManageScreenState();
}

class _CacheManageScreenState extends State<CacheManageScreen> {
  final _usage = <String, String>{};
  final _bytes = <String, int>{};
  String? _active;
  bool _clearingAll = false;
  bool _refreshing = false;

  bool get _isBusy => _active != null || _clearingAll;

  List<CacheCategory> get _safeCategories => widget.categories
      .where((c) => c.effectiveGroup == CacheGroup.safe)
      .toList(growable: false);

  List<CacheCategory> get _cautionCategories => widget.categories
      .where((c) => c.effectiveGroup == CacheGroup.caution)
      .toList(growable: false);

  List<CacheCategory> get _protectedCategories => widget.categories
      .where((c) => c.effectiveGroup == CacheGroup.protected)
      .toList(growable: false);

  int get _totalSafeBytes {
    var total = 0;
    for (final category in _safeCategories) {
      total += _bytes[category.title] ?? 0;
    }
    return total;
  }

  bool get _hasMeasuredSafeBytes =>
      _safeCategories.any((c) => _bytes.containsKey(c.title));

  @override
  void initState() {
    super.initState();
    unawaited(_reloadAll());
  }

  Future<void> _reloadAll() async {
    if (_refreshing) return;
    setState(() => _refreshing = true);
    try {
      await Future.wait(widget.categories.map(_reload));
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  Future<void> _reload(CacheCategory category) async {
    final measure = category.measure;
    final measureBytes = category.measureBytes;
    if (measure == null && measureBytes == null) return;
    String? usage;
    int? bytes;
    if (measure != null) {
      try {
        usage = await measure();
      } catch (_) {
        usage = '无法统计';
      }
    }
    if (measureBytes != null) {
      try {
        bytes = await measureBytes();
      } catch (_) {
        bytes = null;
      }
    }
    if (!mounted) return;
    setState(() {
      if (usage != null) _usage[category.title] = usage;
      if (bytes != null) _bytes[category.title] = bytes;
    });
  }

  Future<void> _clear(CacheCategory category) async {
    final operation = category.clear;
    if (_isBusy || operation == null) return;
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
                child: Text(category.actionLabel ?? '删除备份'),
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

  /// Clears only [CacheGroup.safe] categories; never touches backups or user data.
  Future<void> _clearAllSafe() async {
    if (_isBusy) return;
    final targets = _safeCategories
        .where((c) => c.clear != null)
        .toList(growable: false);
    if (targets.isEmpty) return;

    setState(() => _clearingAll = true);
    var succeeded = 0;
    var failed = 0;
    try {
      for (final category in targets) {
        if (!mounted) return;
        setState(() => _active = category.title);
        try {
          await category.clear!();
          succeeded++;
        } catch (_) {
          failed++;
        }
        await _reload(category);
      }
      if (mounted) {
        _showResult(
          failed == 0
              ? '已安全清理 $succeeded 项缓存'
              : '已清理 $succeeded 项，另有 $failed 项未完成',
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _active = null;
          _clearingAll = false;
        });
      }
    }
  }

  void _showResult(String message) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(behavior: SnackBarBehavior.floating, content: Text(message)),
    );

  static String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KiB';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MiB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GiB';
  }

  Widget _buildOverviewCard(BuildContext context) {
    final tokens = context.tokens;
    final text = Theme.of(context).textTheme;
    final canBulkClear = _safeCategories.any((c) => c.clear != null);
    final totalLabel = _hasMeasuredSafeBytes
        ? _formatBytes(_totalSafeBytes)
        : (_refreshing ? '统计中…' : '按项查看');
    final chapterNote = _safeCategories
        .where((c) => c.measure != null && c.measureBytes == null)
        .map((c) => _usage[c.title])
        .whereType<String>()
        .where((v) => v.isNotEmpty && v != '无法统计')
        .join(' · ');

    return FloatingCard(
      key: const ValueKey('cache-overview-card'),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  '可安全释放',
                  style: text.labelMedium?.copyWith(color: tokens.inkMuted),
                ),
                const SizedBox(height: 4),
                Text(
                  totalLabel,
                  style: text.headlineMedium?.copyWith(
                    color: tokens.inkPrimary,
                    fontWeight: FontWeight.w700,
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  chapterNote.isNotEmpty
                      ? '不含本地备份与书架数据 · $chapterNote'
                      : '仅清理可重新生成的缓存，不动备份与数据',
                  style: text.bodySmall?.copyWith(color: tokens.inkMuted),
                ),
              ],
            ),
          ),
          if (canBulkClear) ...<Widget>[
            const SizedBox(width: 12),
            MinimalPill(
              key: const ValueKey('cache-clear-all-safe'),
              label: _clearingAll ? '清理中…' : '一键清理',
              icon: Icons.cleaning_services_outlined,
              selected: true,
              onTap: _isBusy ? null : () => unawaited(_clearAllSafe()),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildGroupSection(
    BuildContext context, {
    required String title,
    required String subtitle,
    required List<CacheCategory> categories,
    bool elevated = true,
  }) {
    if (categories.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        MinimalSectionHeader(title: title, subtitle: subtitle),
        const SizedBox(height: 8),
        FloatingCard(
          elevated: elevated,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          child: Column(
            children: <Widget>[
              for (var i = 0; i < categories.length; i++) ...<Widget>[
                if (i > 0) const HairlineDivider(),
                _buildCategoryRow(context, categories[i]),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCategoryRow(BuildContext context, CacheCategory category) {
    final tokens = context.tokens;
    final text = Theme.of(context).textTheme;
    final usage = category.measure == null
        ? category.unavailableLabel
        : _usage[category.title] ?? '统计中…';
    final isActive = _active == category.title;
    final isCaution = category.effectiveGroup == CacheGroup.caution;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          Icon(
            category.icon,
            size: 20,
            color: isCaution ? Theme.of(context).colorScheme.error : tokens.inkSecondary,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  category.title,
                  style: text.titleSmall?.copyWith(color: tokens.inkPrimary),
                ),
                const SizedBox(height: 2),
                Text(
                  category.description,
                  style: text.bodySmall?.copyWith(color: tokens.inkMuted),
                ),
                if (usage != null && usage.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 4),
                  Text(
                    usage,
                    style: text.labelMedium?.copyWith(
                      color: category.clear == null
                          ? tokens.inkMuted
                          : tokens.accent,
                      fontFeatures: const <FontFeature>[
                        FontFeature.tabularFigures(),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (category.clear != null) ...<Widget>[
            const SizedBox(width: 10),
            MinimalPill(
              label: isActive
                  ? '处理中…'
                  : (category.actionLabel ??
                        (category.confirmClear == null ? '清理' : '删除备份')),
              onTap: _isBusy ? null : () => unawaited(_clear(category)),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildProtectedSection(BuildContext context) {
    final protectedCategories = _protectedCategories;
    final hints = widget.protectedHints;
    if (protectedCategories.isEmpty && hints.isEmpty) {
      return const SizedBox.shrink();
    }
    final tokens = context.tokens;
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const MinimalSectionHeader(
          title: '受保护 · 不会清理',
          subtitle: '保留用户数据、登录态及系统托管目录',
        ),
        const SizedBox(height: 8),
        FloatingCard(
          elevated: false,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          child: Column(
            children: <Widget>[
              for (var i = 0; i < protectedCategories.length; i++) ...<Widget>[
                if (i > 0) const HairlineDivider(),
                _buildCategoryRow(context, protectedCategories[i]),
              ],
              for (var i = 0; i < hints.length; i++) ...<Widget>[
                if (protectedCategories.isNotEmpty || i > 0)
                  const HairlineDivider(),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Icon(hints[i].icon, size: 19, color: tokens.inkMuted),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              hints[i].title,
                              style: text.titleSmall?.copyWith(
                                color: tokens.inkSecondary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              hints[i].detail,
                              style: text.bodySmall?.copyWith(
                                color: tokens.inkMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.tokens.canvasBg,
    appBar: AppBar(
      title: const Text('缓存管理'),
      actions: <Widget>[
        IconButton(
          tooltip: '重新统计',
          icon: _refreshing
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.refresh_rounded),
          onPressed: (_refreshing || _isBusy)
              ? null
              : () => unawaited(_reloadAll()),
        ),
      ],
    ),
    body: ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
      children: <Widget>[
        _buildOverviewCard(context),
        if (_safeCategories.isNotEmpty) ...<Widget>[
          const SizedBox(height: 18),
          _buildGroupSection(
            context,
            title: '可安全清理',
            subtitle: '清理后会在使用过程中自动重新生成或拉取',
            categories: _safeCategories,
          ),
        ],
        if (_cautionCategories.isNotEmpty) ...<Widget>[
          const SizedBox(height: 18),
          _buildGroupSection(
            context,
            title: '需确认删除',
            subtitle: '不包含在一键清理内，删除后不可恢复',
            categories: _cautionCategories,
            elevated: false,
          ),
        ],
        if (_protectedCategories.isNotEmpty ||
            widget.protectedHints.isNotEmpty) ...<Widget>[
          const SizedBox(height: 18),
          _buildProtectedSection(context),
        ],
      ],
    ),
  );
}
