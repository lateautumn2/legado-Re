import 'dart:async';
import 'dart:ui' show PointerDeviceKind;

import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';

class ReadRecordScreen extends StatefulWidget {
  const ReadRecordScreen({
    super.key,
    required this.bookRecords,
    required this.dailyRecords,
    required this.dailyGoalMinutes,
    required this.onChangeDailyGoal,
    required this.onClearRecords,
    required this.onDeleteBookRecord,
    required this.onLoadBookSessions,
    this.onOpenBook,
    this.chapterTitles = const {},
    this.heatmapFirst = true,
    this.onHeatmapFirstChanged,
    this.localBookIds = const <String>{},
  });

  final Map<String, String> chapterTitles;
  final bool heatmapFirst;
  final ValueChanged<bool>? onHeatmapFirstChanged;
  final List<ReadRecord> bookRecords;
  final Set<String> localBookIds;
  final List<ReadRecordDaily> dailyRecords;
  final int dailyGoalMinutes;
  final ValueChanged<int> onChangeDailyGoal;
  final Future<void> Function() onClearRecords;
  final Future<void> Function(String bookId) onDeleteBookRecord;
  final Future<List<ReadSession>> Function(String bookId) onLoadBookSessions;
  final ValueChanged<String>? onOpenBook;

  @override
  State<ReadRecordScreen> createState() => _ReadRecordScreenState();
}

class _ReadRecordScreenState extends State<ReadRecordScreen> {
  final GlobalKey _moreButtonKey = GlobalKey();
  String? _selectedDaySummary;
  bool _showHint = false;
  bool _hintChecked = false;
  bool _bookMenuOpen = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _checkHint();
  }

  @override
  void didUpdateWidget(covariant ReadRecordScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    _checkHint();
  }

  void _checkHint() {
    if (_hintChecked || widget.bookRecords.isEmpty) return;
    _hintChecked = true;
    const id = 'recent-reading-hint';
    final storage = PageStorage.maybeOf(context);
    _showHint = storage?.readState(context, identifier: id) != true;
    storage?.writeState(context, true, identifier: id);
  }

  void _dismissHint() {
    if (_showHint) setState(() => _showHint = false);
  }

  final Set<String> _pendingDeletes = <String>{};

  String _formatDateKey(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  String _formatDuration(int ms) {
    if (ms <= 0) {
      return '0分钟';
    }
    final totalMinutes = (ms / 60000).floor();
    if (totalMinutes == 0) {
      final seconds = (ms / 1000).round();
      return '$seconds秒';
    }
    if (totalMinutes < 60) {
      return '$totalMinutes分钟';
    }
    final hours = totalMinutes ~/ 60;
    final remMin = totalMinutes % 60;
    if (hours < 24) {
      return remMin == 0 ? '$hours小时' : '$hours小时$remMin分钟';
    }
    final days = hours ~/ 24;
    final remHours = hours % 24;
    return '$days天$remHours小时';
  }

  String _formatTimestamp(int epochMs) {
    if (epochMs <= 0) {
      return '';
    }
    final dt = DateTime.fromMillisecondsSinceEpoch(epochMs);
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    final y = dt.year.toString().padLeft(4, '0');
    return '$y-$m-$d $hh:$mm';
  }

  void _showGoalDialog() {
    unawaited(
      showFloatingSheet<void>(
        context: context,
        title: '设置每日阅读目标',
        builder: (sheetContext) {
          const presets = <int>[15, 30, 45, 60, 90, 120];
          return Wrap(
            spacing: 8,
            runSpacing: 8,
            children: presets
                .map((mins) {
                  return MinimalPill(
                    label: '$mins 分钟',
                    selected: widget.dailyGoalMinutes == mins,
                    onTap: () {
                      widget.onChangeDailyGoal(mins);
                      Navigator.of(sheetContext).pop();
                    },
                  );
                })
                .toList(growable: false),
          );
        },
      ),
    );
  }

  Future<void> _confirmClear() async {
    final confirmed = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('清空阅读记录'),
        content: const Text('将清除全部书籍阅读时长与每日统计热力图数据，是否继续？'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('清空'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await widget.onClearRecords();
    }
  }

  Future<void> _confirmDeleteBookRecord(ReadRecord record) async {
    if (_pendingDeletes.contains(record.bookId)) return;
    setState(() => _pendingDeletes.add(record.bookId));
    try {
      final confirmed = await showAppDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('删除阅读记录'),
          content: Text('从最近阅读中移除《${record.bookTitle}》？书架、阅读进度和每日统计不会改变。'),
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
      if (!mounted || confirmed != true) return;
      await widget.onDeleteBookRecord(record.bookId);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('删除失败，请重试')));
    } finally {
      if (mounted) setState(() => _pendingDeletes.remove(record.bookId));
    }
  }

  Future<void> _showBookMenu(ReadRecord record, GlobalKey anchor) async {
    if (_bookMenuOpen || _pendingDeletes.contains(record.bookId)) return;
    _dismissHint();
    _bookMenuOpen = true;
    try {
      final chosen = await showFloatingMenu<String>(
        context: context,
        anchorKey: anchor,
        items: const [
          FloatingMenuItem(
            value: 'history',
            label: '查看阅读记录',
            icon: Icons.history_rounded,
          ),
          FloatingMenuItem(
            value: 'delete',
            label: '删除',
            icon: Icons.delete_outline_rounded,
            destructive: true,
          ),
        ],
      );
      if (!mounted) return;
      if (chosen == 'history') {
        await _showBookSessions(record);
      } else if (chosen == 'delete') {
        await _confirmDeleteBookRecord(record);
      }
    } finally {
      _bookMenuOpen = false;
    }
  }

  Future<void> _showBookSessions(ReadRecord record) {
    Future<List<ReadSession>>? load;
    return showFloatingSheet<void>(
      context: context,
      title: '阅读记录',
      builder: (sheetContext) => FutureBuilder<List<ReadSession>>(
        future: load ??= Future.sync(
          () => widget.onLoadBookSessions(record.bookId),
        ),
        builder: (context, snapshot) {
          final text = Theme.of(context).textTheme;
          final total = _formatDuration(record.readTimeMs);
          final lastRead = _formatTimestamp(record.lastReadAtEpochMs);
          final sessions = snapshot.data ?? const <ReadSession>[];
          final listHeight = (MediaQuery.sizeOf(context).height * .48).clamp(
            60.0,
            420.0,
          );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(record.bookTitle, style: text.titleMedium),
              const SizedBox(height: 5),
              Text('累计阅读 $total', style: text.bodySmall),
              if (lastRead.isNotEmpty)
                Text('最近阅读 $lastRead', style: text.bodySmall),
              const SizedBox(height: 14),
              if (snapshot.connectionState != ConnectionState.done)
                const Center(child: CircularProgressIndicator())
              else if (snapshot.hasError)
                const Text('读取阅读记录失败，请关闭后重试。')
              else if (sessions.isEmpty)
                const Text('暂无逐次阅读明细。旧版仅保留累计时长和最近阅读时间。')
              else
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: listHeight),
                  child: ListView.separated(
                    primary: false,
                    shrinkWrap: true,
                    itemCount: sessions.length,
                    separatorBuilder: (_, _) => const HairlineDivider(),
                    itemBuilder: (context, index) {
                      final session = sessions[index];
                      return MinimalSettingRow(
                        title: _formatTimestamp(session.startedAtEpochMs),
                        trailing: MinimalPill(
                          label: _formatDuration(session.durationMs),
                        ),
                      );
                    },
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _showRecordMenu() async {
    final chosen = await showFloatingMenu<String>(
      context: context,
      anchorKey: _moreButtonKey,
      items: <FloatingMenuItem<String>>[
        if (widget.onHeatmapFirstChanged != null)
          FloatingMenuItem<String>(
            value: 'order',
            label: widget.heatmapFirst ? '最近阅读置顶' : '热力图置顶',
            icon: Icons.vertical_align_top_rounded,
          ),
        const FloatingMenuItem<String>(
          value: 'goal',
          label: '设置每日目标',
          icon: Icons.flag_outlined,
        ),
        const FloatingMenuItem<String>(
          value: 'clear',
          label: '清空阅读记录',
          icon: Icons.delete_outline_rounded,
          destructive: true,
        ),
      ],
    );
    if (!mounted || chosen == null) {
      return;
    }
    if (chosen == 'order') {
      widget.onHeatmapFirstChanged?.call(!widget.heatmapFirst);
    } else if (chosen == 'goal') {
      _showGoalDialog();
    } else if (chosen == 'clear') {
      await _confirmClear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final now = DateTime.now();
    final todayKey = _formatDateKey(now);
    final monthPrefix = todayKey.substring(0, 8);
    final bottomPadding =
        MediaQuery.paddingOf(context).bottom +
        AdaptiveShell.floatingDockReserveHeight +
        24;

    final dailyMap = <String, int>{
      for (final d in widget.dailyRecords) d.date: d.readTimeMs,
    };

    final todayMs = dailyMap[todayKey] ?? 0;
    // Use calendar dates so daylight-saving transitions never repeat a day.
    final today = DateTime.utc(now.year, now.month, now.day);
    int timeAgo(int days) =>
        dailyMap[_formatDateKey(today.subtract(Duration(days: days)))] ?? 0;
    var weekMs = 0;
    for (var i = 0; i < now.weekday; i++) {
      weekMs += timeAgo(i);
    }
    var streak = 0;
    while (timeAgo(streak) > 0) {
      streak++;
    }
    var monthMs = 0;
    var activeDays = 0;
    var dailySumMs = 0;
    for (final entry in widget.dailyRecords) {
      if (entry.readTimeMs > 0) {
        activeDays++;
        dailySumMs += entry.readTimeMs;
        if (entry.date.startsWith(monthPrefix)) {
          monthMs += entry.readTimeMs;
        }
      }
    }
    final bookSumMs = widget.bookRecords.fold<int>(
      0,
      (sum, item) => sum + item.readTimeMs,
    );
    final totalMs = dailySumMs > bookSumMs ? dailySumMs : bookSumMs;

    final topRanked = widget.bookRecords
        .where((r) => r.readTimeMs > 0)
        .toList(growable: false)
      ..sort((a, b) {
        final byTime = b.readTimeMs.compareTo(a.readTimeMs);
        if (byTime != 0) return byTime;
        return b.lastReadAtEpochMs.compareTo(a.lastReadAtEpochMs);
      });
    final ranking = topRanked.take(5).toList(growable: false);

    final goalMs = (widget.dailyGoalMinutes * 60000).clamp(60000, 86400000);
    final goalProgress = (todayMs / goalMs).clamp(0.0, 1.0);
    final heatmap = SliverPadding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
      sliver: SliverToBoxAdapter(
        child: FloatingCard(
          elevated: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              MinimalSectionHeader(
                title: '阅读热力图',
                subtitle: _selectedDaySummary ?? '最近 12 周',
              ),
              const SizedBox(height: 12),
              _buildHeatmapGrid(context, now, dailyMap, goalMs),
            ],
          ),
        ),
      ),
    );

    final topPadding = MediaQuery.paddingOf(context).top;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        ColoredBox(
          color: tokens.canvasBg,
          child: Padding(
            padding: EdgeInsets.fromLTRB(20, topPadding + 12, 12, 12),
            child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      '阅读统计',
                      style: Theme.of(context).textTheme.headlineMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${now.year}年${now.month.toString().padLeft(2, '0')}月${now.day.toString().padLeft(2, '0')}日',
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall?.copyWith(color: tokens.inkMuted),
                    ),
                  ],
                ),
              ),
              IconButton(
                key: _moreButtonKey,
                tooltip: '阅读记录菜单',
                icon: Icon(Icons.more_vert_rounded, color: tokens.inkPrimary),
                onPressed: () => unawaited(_showRecordMenu()),
              ),
            ],
          ),
        ),
        ),
        const HairlineDivider(),
        Expanded(
          child: CustomScrollView(
            slivers: <Widget>[
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                sliver: SliverToBoxAdapter(
                  child: _ReadingOverview(
                    today: _formatDuration(todayMs),
                    week: _formatDuration(weekMs),
                    total: _formatDuration(totalMs),
                    streak: '${streak}天',
                    goalMinutes: widget.dailyGoalMinutes,
                    progress: goalProgress,
                    onGoal: _showGoalDialog,
                  ),
                ),
              ),
              if (widget.heatmapFirst) heatmap,
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
                sliver: SliverToBoxAdapter(
                  child: MinimalSectionHeader(
                    title: '最近阅读',
                    subtitle: _showHint && widget.bookRecords.isNotEmpty
                        ? '长按书籍可查看明细或删除记录'
                        : null,
                    trailingLabel: widget.bookRecords.isEmpty ? null : '全部',
                    onTrailingTap: _showAllBooks,
                  ),
                ),
              ),
              if (widget.bookRecords.isEmpty)
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  sliver: SliverToBoxAdapter(
                    child: FloatingCard(
                      elevated: false,
                      child: Text(
                        '暂无书籍阅读记录',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  ),
                )
              else
                SliverToBoxAdapter(child: _buildRecentBooks(context)),
              if (ranking.isNotEmpty)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                  sliver: SliverToBoxAdapter(
                    child: _buildReadingRanking(context, ranking),
                  ),
                ),
              if (!widget.heatmapFirst) heatmap,
              SliverPadding(
                padding: EdgeInsets.fromLTRB(20, 14, 20, bottomPadding),
                sliver: SliverToBoxAdapter(
                  child: FloatingCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        MinimalSectionHeader(
                          title: '近期日统计',
                          subtitle:
                              '本月阅读 ${_formatDuration(monthMs)} · 活跃天数 ${activeDays}天',
                        ),
                        const SizedBox(height: 8),
                        if (widget.dailyRecords.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Text(
                              '暂无每日阅读记录',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          )
                        else
                          ...widget.dailyRecords
                              .take(14)
                              .map(
                                (day) => MinimalSettingRow(
                                  title: day.date,
                                  trailing: MinimalPill(
                                    label: _formatDuration(day.readTimeMs),
                                  ),
                                ),
                              ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  String _lastRead(ReadRecord record) {
    if (record.lastReadAtEpochMs <= 0) return '暂无阅读时间';
    final stamp = _formatTimestamp(record.lastReadAtEpochMs);
    final now = DateTime.now();
    if (stamp.startsWith(_formatDateKey(now))) {
      return '今天 ' + stamp.substring(11);
    }
    final yesterday = DateTime(now.year, now.month, now.day - 1);
    if (stamp.startsWith(_formatDateKey(yesterday))) {
      return '昨天 ' + stamp.substring(11);
    }
    return stamp.startsWith(now.year.toString()) ? stamp.substring(5) : stamp;
  }

  Future<void> _showAllBooks() async {
    _dismissHint();
    final id = await showFloatingSheet<String>(
      context: context,
      title: '全部最近阅读',
      builder: (sheet) => SizedBox(
        height: MediaQuery.sizeOf(sheet).height * .55,
        child: ListView.separated(
          primary: false,
          itemCount: widget.bookRecords.length,
          separatorBuilder: (_, _) => const HairlineDivider(),
          itemBuilder: (_, index) {
            final record = widget.bookRecords[index];
            final chapter = widget.chapterTitles[record.bookId]?.trim();
            final text = Theme.of(context).textTheme;
            return AppPressInkWell(
              onTap: widget.onOpenBook == null
                  ? null
                  : () => Navigator.of(sheet).pop(record.bookId),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: 12,
                  horizontal: 8,
                ),
                child: Row(
                  children: [
                    _recordCover(
                      record,
                      widget.localBookIds.contains(record.bookId),
                      58,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(record.bookTitle, style: text.titleSmall),
                          if (record.author.trim().isNotEmpty)
                            Text(record.author.trim(), style: text.bodySmall),
                          if (chapter != null && chapter.isNotEmpty)
                            Text(chapter, style: text.bodySmall),
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 12,
                            children: [
                              Text(
                                '累计阅读 ${_formatDuration(record.readTimeMs)}',
                                style: text.labelMedium,
                              ),
                              Text(
                                _lastRead(record),
                                style: text.labelMedium?.copyWith(
                                  color: context.tokens.accent,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
    if (mounted && id != null) widget.onOpenBook?.call(id);
  }

  Widget _buildReadingRanking(
    BuildContext context,
    List<ReadRecord> ranking,
  ) {
    final tokens = context.tokens;
    final text = Theme.of(context).textTheme;
    final maxMs = ranking.first.readTimeMs;
    return FloatingCard(
      key: const ValueKey('reading-ranking-card'),
      elevated: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const MinimalSectionHeader(
            title: '阅读排行',
            subtitle: '按累计时长 · 前五名',
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < ranking.length; i++) ...<Widget>[
            if (i > 0) const HairlineDivider(),
            _buildRankingRow(
              context: context,
              tokens: tokens,
              text: text,
              rank: i + 1,
              record: ranking[i],
              ratio: maxMs > 0
                  ? (ranking[i].readTimeMs / maxMs).clamp(0.06, 1.0)
                  : 0.0,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildRankingRow({
    required BuildContext context,
    required AppTokens tokens,
    required TextTheme text,
    required int rank,
    required ReadRecord record,
    required double ratio,
  }) {
    final isTopThree = rank <= 3;
    return AppPressInkWell(
      key: ValueKey('reading-rank-$rank-${record.bookId}'),
      borderRadius: BorderRadius.circular(10),
      onTap: widget.onOpenBook == null
          ? null
          : () => widget.onOpenBook!(record.bookId),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: <Widget>[
            Container(
              width: 24,
              height: 24,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: isTopThree
                    ? tokens.accentSoft
                    : tokens.cardSurfaceSubtle,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '$rank',
                style: text.labelMedium?.copyWith(
                  color: isTopThree ? tokens.accent : tokens.inkMuted,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 10),
            _recordCover(
              record,
              widget.localBookIds.contains(record.bookId),
              30,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    record.bookTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.titleSmall?.copyWith(
                      color: tokens.inkPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: SizedBox(
                      height: 4,
                      width: double.infinity,
                      child: ColoredBox(
                        color: tokens.cardSurfaceSubtle,
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: FractionallySizedBox(
                            widthFactor: ratio,
                            heightFactor: 1,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: isTopThree
                                    ? tokens.accent
                                    : tokens.inkMuted.withValues(alpha: 0.45),
                                borderRadius: BorderRadius.circular(99),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            MinimalPill(
              label: _formatDuration(record.readTimeMs),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRecentBooks(BuildContext context) {
    final titleHeight = MediaQuery.textScalerOf(context).scale(14) * 1.6;
    final scrollBehavior = ScrollConfiguration.of(context);
    return SizedBox(
      height: _recentCoverWidth * 1.4 + 8 + titleHeight,
      child: ScrollConfiguration(
        behavior: scrollBehavior.copyWith(
          dragDevices: {...scrollBehavior.dragDevices, PointerDeviceKind.mouse},
        ),
        child: ListView.separated(
          key: const ValueKey('recent-reading-carousel'),
          scrollDirection: Axis.horizontal,
          primary: false,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          itemCount: widget.bookRecords.length,
          separatorBuilder: (_, _) => const SizedBox(width: 12),
          itemBuilder: (context, index) {
            final record = widget.bookRecords[index];
            return SizedBox(
              width: _recentCoverWidth,
              child: _RecentBookCard(
                key: ValueKey('open-reading-record-' + record.bookId),
                record: record,
                local: widget.localBookIds.contains(record.bookId),
                onOpen: widget.onOpenBook == null
                    ? null
                    : () {
                        _dismissHint();
                        widget.onOpenBook!(record.bookId);
                      },
                onMenu: _pendingDeletes.contains(record.bookId)
                    ? null
                    : (anchor) => unawaited(_showBookMenu(record, anchor)),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildHeatmapGrid(
    BuildContext context,
    DateTime now,
    Map<String, int> dailyMap,
    int goalMs,
  ) {
    final tokens = context.tokens;
    final todayMidnight = DateTime.utc(now.year, now.month, now.day);
    // Align end to today, covering 12 weeks (84 days).
    final start = todayMidnight.subtract(const Duration(days: 83));

    return LayoutBuilder(
      builder: (context, constraints) {
        const weeks = 12;
        const rows = 7;
        const gap = 4.0;
        final rawSize = (constraints.maxWidth - gap * (weeks - 1)) / weeks;
        final cellSize = rawSize.clamp(4.0, 17.0);

        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: List<Widget>.generate(weeks, (w) {
            return Column(
              children: List<Widget>.generate(rows, (d) {
                final day = start.add(Duration(days: w * 7 + d));
                final key = _formatDateKey(day);
                final ms = dailyMap[key] ?? 0;
                final ratio = ms / goalMs;
                final Color color;
                if (ms <= 0) {
                  color = tokens.cardSurfaceSubtle;
                } else if (ratio < 0.35) {
                  color = tokens.accent.withValues(alpha: 0.28);
                } else if (ratio < 0.7) {
                  color = tokens.accent.withValues(alpha: 0.55);
                } else if (ratio < 1.0) {
                  color = tokens.accent.withValues(alpha: 0.8);
                } else {
                  color = tokens.accent;
                }

                return Padding(
                  padding: EdgeInsets.only(bottom: d < rows - 1 ? gap : 0),
                  child: GestureDetector(
                    onTap: () => setState(
                      () =>
                          _selectedDaySummary = '$key: ${_formatDuration(ms)}',
                    ),
                    child: Container(
                      width: cellSize,
                      height: cellSize,
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(
                          color: tokens.hairlineBorder,
                          width: 0.5,
                        ),
                      ),
                    ),
                  ),
                );
              }),
            );
          }),
        );
      },
    );
  }
}

const _recentCoverWidth = 80.0;

Widget _recordCover(ReadRecord record, bool local, double width) =>
    ExcludeSemantics(
      child: MinimalBookCover(
        title: record.bookTitle,
        author: record.author,
        coverUrl: record.coverUrl,
        local: local,
        mediaLabel: '',
        showMediaBadge: false,
        compact: true,
        showEditorialText: false,
        borderRadius: 7,
        width: width,
        height: width * 1.4,
      ),
    );

class _RecentBookCard extends StatefulWidget {
  const _RecentBookCard({
    super.key,
    required this.record,
    required this.local,
    this.onOpen,
    this.onMenu,
  });

  final ReadRecord record;
  final bool local;
  final VoidCallback? onOpen;
  final ValueChanged<GlobalKey>? onMenu;

  @override
  State<_RecentBookCard> createState() => _RecentBookCardState();
}

class _RecentBookCardState extends State<_RecentBookCard> {
  final GlobalKey _anchor = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final tokens = context.tokens;
    return AppPressInkWell(
      key: _anchor,
      borderRadius: BorderRadius.circular(7),
      onTap: widget.onOpen,
      onLongPress: widget.onMenu == null ? null : () => widget.onMenu!(_anchor),
      child: Column(
        children: [
          _recordCover(widget.record, widget.local, _recentCoverWidth),
          const SizedBox(height: 8),
          Expanded(
            child: Text(
              widget.record.bookTitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: text.bodyMedium?.copyWith(
                fontSize: 14,
                height: 1.4,
                color: tokens.inkPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReadingOverview extends StatelessWidget {
  const _ReadingOverview({
    required this.today,
    required this.week,
    required this.total,
    required this.streak,
    required this.onGoal,
    required this.goalMinutes,
    required this.progress,
  });

  final String today;
  final String week;
  final String total;
  final String streak;
  final VoidCallback onGoal;
  final int goalMinutes;
  final double progress;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final text = Theme.of(context).textTheme;
    return FloatingCard(
      key: const ValueKey('reading-overview'),
      elevated: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '今日阅读',
                      style: text.labelMedium?.copyWith(
                        color: tokens.inkSecondary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      today,
                      style: text.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: tokens.inkPrimary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: TextButton(
                  onPressed: onGoal,
                  child: Text('目标 $goalMinutes 分钟', textAlign: TextAlign.end),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(9),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: progress),
              duration: AppMotion.reduced(context)
                  ? Duration.zero
                  : AppMotion.theme,
              curve: AppMotion.settle,
              builder: (_, value, _) => LinearProgressIndicator(
                value: value,
                minHeight: 6,
                color: tokens.accent,
                backgroundColor: tokens.cardSurfaceSubtle,
                semanticsLabel: '今日阅读目标',
              ),
            ),
          ),
          const SizedBox(height: 14),
          const HairlineDivider(),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: _metric(context, '本周阅读', week)),
              const SizedBox(width: 8),
              Expanded(child: _metric(context, '累计阅读', total)),
              const SizedBox(width: 8),
              Expanded(child: _metric(context, '连续阅读', streak)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _metric(BuildContext context, String label, String value) {
    final tokens = context.tokens;
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 2),
        Text(label, style: text.labelSmall?.copyWith(color: tokens.inkMuted)),
      ],
    );
  }
}
