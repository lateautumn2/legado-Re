import 'dart:async';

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
    this.onOpenBook,
  });

  final List<ReadRecord> bookRecords;
  final List<ReadRecordDaily> dailyRecords;
  final int dailyGoalMinutes;
  final ValueChanged<int> onChangeDailyGoal;
  final Future<void> Function() onClearRecords;
  final ValueChanged<String>? onOpenBook;

  @override
  State<ReadRecordScreen> createState() => _ReadRecordScreenState();
}

class _ReadRecordScreenState extends State<ReadRecordScreen> {
  final GlobalKey _moreButtonKey = GlobalKey();
  String? _selectedDaySummary;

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
    return '$m-$d $hh:$mm';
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
            children: presets.map((mins) {
              return MinimalPill(
                label: '$mins 分钟',
                selected: widget.dailyGoalMinutes == mins,
                onTap: () {
                  widget.onChangeDailyGoal(mins);
                  Navigator.of(sheetContext).pop();
                },
              );
            }).toList(growable: false),
          );
        },
      ),
    );
  }

  Future<void> _confirmClear() async {
    final confirmed = await showDialog<bool>(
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

  Future<void> _showRecordMenu() async {
    final chosen = await showFloatingMenu<String>(
      context: context,
      anchorKey: _moreButtonKey,
      items: const <FloatingMenuItem<String>>[
        FloatingMenuItem<String>(
          value: 'goal',
          label: '设置每日目标',
          icon: Icons.flag_outlined,
        ),
        FloatingMenuItem<String>(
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
    if (chosen == 'goal') {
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

    final goalMs = (widget.dailyGoalMinutes * 60000).clamp(60000, 86400000);
    final goalProgress = (todayMs / goalMs).clamp(0.0, 1.0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 12, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      '${now.year}年${now.month.toString().padLeft(2, '0')}月${now.day.toString().padLeft(2, '0')}日',
                      style: Theme.of(context)
                          .textTheme
                          .headlineMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      totalMs > 0
                          ? '今日目标 ${widget.dailyGoalMinutes} 分钟 - 已完成 ${(goalProgress * 100).round()}%'
                          : '实际阅读书籍时将自动记录时长与热力图',
                      style: Theme.of(context).textTheme.bodySmall,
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
        const HairlineDivider(),
        Expanded(
          child: ListView(
            padding: EdgeInsets.fromLTRB(20, 14, 20, bottomPadding),
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: _StatCard(
                      label: '今日阅读',
                      value: _formatDuration(todayMs),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _StatCard(
                      label: '本月阅读',
                      value: _formatDuration(monthMs),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: <Widget>[
                  Expanded(
                    child: _StatCard(
                      label: '累计阅读',
                      value: _formatDuration(totalMs),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _StatCard(
                      label: '活跃天数',
                      value: '$activeDays天',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              // Heatmap FloatingCard
              FloatingCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    MinimalSectionHeader(
                      title: '阅读热力图',
                      subtitle: _selectedDaySummary ?? '最近 12 周每日阅读分布',
                    ),
                    const SizedBox(height: 14),
                    _buildHeatmapGrid(context, now, dailyMap, goalMs),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              // Recent books card
              FloatingCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    const MinimalSectionHeader(title: '最近阅读书籍'),
                    const SizedBox(height: 8),
                    if (widget.bookRecords.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text(
                          '暂无书籍阅读记录',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      )
                    else
                      ...List<Widget>.generate(widget.bookRecords.length, (index) {
                        final rec = widget.bookRecords[index];
                        return Column(
                          children: <Widget>[
                            if (index > 0) const HairlineDivider(),
                            MinimalSettingRow(
                              title: rec.bookTitle,
                              subtitle: rec.author.isEmpty
                                  ? _formatTimestamp(rec.lastReadAtEpochMs)
                                  : '${rec.author} - ${_formatTimestamp(rec.lastReadAtEpochMs)}',
                              trailing: MinimalPill(
                                label: _formatDuration(rec.readTimeMs),
                              ),
                              onTap: widget.onOpenBook == null
                                  ? null
                                  : () => widget.onOpenBook!(rec.bookId),
                            ),
                          ],
                        );
                      }),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              // Daily breakdown
              FloatingCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    const MinimalSectionHeader(title: '近期日统计'),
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
                      ...widget.dailyRecords.take(14).map(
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
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildHeatmapGrid(
    BuildContext context,
    DateTime now,
    Map<String, int> dailyMap,
    int goalMs,
  ) {
    final tokens = context.tokens;
    final todayMidnight = DateTime(now.year, now.month, now.day);
    // Align end to today, covering 12 weeks (84 days).
    final start = todayMidnight.subtract(const Duration(days: 83));

    return LayoutBuilder(
      builder: (context, constraints) {
        const weeks = 12;
        const rows = 7;
        const gap = 4.0;
        final rawSize = (constraints.maxWidth - gap * (weeks - 1)) / weeks;
        final cellSize = rawSize.clamp(10.0, 22.0);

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
                      () => _selectedDaySummary = '$key: ${_formatDuration(ms)}',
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

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return FloatingCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context)
                .textTheme
                .titleMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
