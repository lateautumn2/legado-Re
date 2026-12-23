import 'dart:math' as math;
import 'dart:ui';

import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reader_engine/reader_engine.dart';

class ReaderHeadOverlay extends StatelessWidget {
  const ReaderHeadOverlay({
    super.key,
    required this.book,
    required this.chapterTitle,
    required this.isRefreshing,
    required this.onBack,
    required this.onTapChangeSource,
    required this.onTapRefresh,
    required this.onTapMore,
  });

  final Book book;
  final String chapterTitle;
  final bool isRefreshing;
  final VoidCallback onBack;
  final VoidCallback onTapChangeSource;
  final VoidCallback onTapRefresh;
  final VoidCallback onTapMore;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final subLine = chapterTitle.trim().isEmpty
        ? book.originName
        : '${book.originName} · $chapterTitle';

    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: FloatingCard(
              padding: const EdgeInsets.fromLTRB(6, 7, 8, 7),
              borderRadius: 16,
              role: AppSurfaceRole.nav,
              child: Row(
                children: <Widget>[
                  Semantics(
                    label: '返回',
                    button: true,
                    child: IconButton(
                      tooltip: '返回',
                      onPressed: onBack,
                      constraints: const BoxConstraints(
                        minWidth: AppMetrics.tapTarget,
                        minHeight: AppMetrics.tapTarget,
                      ),
                      padding: EdgeInsets.zero,
                      icon: const Icon(Icons.arrow_back_rounded, size: 20),
                      visualDensity: VisualDensity.standard,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          book.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: tokens.inkPrimary,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          subLine,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: tokens.inkMuted,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 4),
                  _HeadIconButton(
                    tooltip: '换源',
                    semanticLabel: '换源',
                    icon: Icons.swap_horiz_rounded,
                    color: book.isLocal
                        ? tokens.inkMuted.withValues(alpha: 0.40)
                        : tokens.inkSecondary,
                    onTap: onTapChangeSource,
                  ),
                  const SizedBox(width: 2),
                  _HeadIconButton(
                    tooltip: '刷新',
                    semanticLabel: '刷新',
                    icon: Icons.refresh_rounded,
                    color: tokens.inkSecondary,
                    loading: isRefreshing,
                    onTap: isRefreshing ? null : onTapRefresh,
                  ),
                  const SizedBox(width: 2),
                  _HeadIconButton(
                    tooltip: '更多',
                    semanticLabel: '更多',
                    icon: Icons.more_horiz_rounded,
                    color: tokens.inkSecondary,
                    onTap: onTapMore,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HeadIconButton extends StatelessWidget {
  const _HeadIconButton({
    required this.tooltip,
    required this.semanticLabel,
    required this.icon,
    required this.color,
    this.loading = false,
    this.onTap,
  });

  final String tooltip;
  final String semanticLabel;
  final IconData icon;
  final Color color;
  final bool loading;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Semantics(
      label: semanticLabel,
      button: true,
      enabled: onTap != null,
      child: Tooltip(
        message: tooltip,
        child: InkResponse(
          onTap: onTap,
          radius: 20,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: AppMetrics.tapTarget, minHeight: AppMetrics.tapTarget),
            child: SizedBox(
              width: 38,
              height: 38,
              child: Center(
                child: loading
                    ? SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 1.8,
                          color: tokens.accent,
                        ),
                      )
                    : Icon(icon, size: 20, color: color),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ReaderBottomDock extends StatefulWidget {
  const ReaderBottomDock({
    super.key,
    required this.chapterIndex,
    required this.totalChapters,
    required this.chapterTitleForIndex,
    required this.pageIndex,
    required this.totalPages,
    required this.progress,
    required this.sliderMode,
    required this.onPreviousChapter,
    required this.onNextChapter,
    required this.onJumpToChapter,
    required this.onJumpToPage,
    required this.onToggleSliderMode,
    required this.onOpenToc,
    required this.onOpenTypography,
    required this.onOpenAi,
    required this.onOpenSettings,
  });

  final int chapterIndex;
  final int totalChapters;
  final String Function(int index) chapterTitleForIndex;
  final int pageIndex;
  final int totalPages;
  final double progress;
  final ReaderMenuSliderMode sliderMode;
  final VoidCallback? onPreviousChapter;
  final VoidCallback? onNextChapter;
  final ValueChanged<int> onJumpToChapter;
  final ValueChanged<int> onJumpToPage;
  final VoidCallback onToggleSliderMode;
  final VoidCallback onOpenToc;
  final VoidCallback onOpenTypography;
  final VoidCallback onOpenAi;
  final VoidCallback onOpenSettings;

  @override
  State<ReaderBottomDock> createState() => _ReaderBottomDockState();
}

class _ReaderBottomDockState extends State<ReaderBottomDock> {
  double? _dragValue;

  @override
  void didUpdateWidget(covariant ReaderBottomDock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.sliderMode != widget.sliderMode) {
      _dragValue = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isChapterMode = widget.sliderMode == ReaderMenuSliderMode.chapter;
    final maxCount = isChapterMode
        ? math.max(1, widget.totalChapters)
        : math.max(1, widget.totalPages);
    final rawCurrent = isChapterMode
        ? widget.chapterIndex.clamp(0, maxCount - 1)
        : widget.pageIndex.clamp(0, maxCount - 1);
    final canSlide = maxCount > 1;
    final sliderMax = canSlide ? (maxCount - 1).toDouble() : 1.0;
    final sliderVal = canSlide
        ? (_dragValue ?? rawCurrent.toDouble()).clamp(0.0, sliderMax)
        : 0.0;
    final previewIdx = sliderVal.round().clamp(0, maxCount - 1);

    final statusLabel = isChapterMode
        ? '第 ${rawCurrent + 1} / $maxCount 章'
        : '第 ${rawCurrent + 1} / $maxCount 页 · ${(widget.progress * 100).toStringAsFixed(1)}%';

    final String previewLabel;
    if (isChapterMode) {
      final chTitle = widget.chapterTitleForIndex(previewIdx);
      previewLabel = chTitle.isEmpty
          ? '第 ${previewIdx + 1} 章'
          : '第 ${previewIdx + 1} 章 · $chTitle';
    } else {
      final chapterCount = math.max(1, widget.totalChapters);
      final pct = (((widget.chapterIndex + (previewIdx + 1) / maxCount) /
                  chapterCount)
              .clamp(0.0, 1.0) *
          100);
      previewLabel = '第 ${previewIdx + 1} / $maxCount 页 · ${pct.toStringAsFixed(1)}%';
    }

    final tooltipBg =
        isDark ? const Color(0xFF232732) : const Color(0xFF1F2024);
    final tooltipFg =
        isDark ? const Color(0xFFEEF0F4) : const Color(0xFFF6F7F9);

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (_dragValue != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 320),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: tooltipBg,
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          previewLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: tooltipFg,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w500,
                            fontFeatures: const <FontFeature>[
                              FontFeature.tabularFigures(),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                FloatingCard(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 9),
                  borderRadius: 22,
                  role: AppSurfaceRole.nav,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          IconButton(
                            tooltip: '上一章',
                            onPressed: widget.onPreviousChapter,
                            icon: const Icon(
                              Icons.chevron_left_rounded,
                              size: 20,
                            ),
                            visualDensity: VisualDensity.standard,
                          ),
                          Expanded(
                            child: SliderTheme(
                              data: SliderTheme.of(context).copyWith(
                                trackHeight: 3.0,
                                thumbShape: const RoundSliderThumbShape(
                                  enabledThumbRadius: 7.0,
                                ),
                                overlayShape: const RoundSliderOverlayShape(
                                  overlayRadius: 14.0,
                                ),
                                activeTrackColor: tokens.accent,
                                inactiveTrackColor: tokens.hairlineBorder,
                                thumbColor: tokens.accent,
                              ),
                              child: Slider(
                                value: sliderVal,
                                min: 0.0,
                                max: sliderMax,
                                onChangeStart: canSlide
                                    ? (v) => setState(() => _dragValue = v)
                                    : null,
                                onChanged: canSlide
                                    ? (v) => setState(() => _dragValue = v)
                                    : null,
                                onChangeEnd: canSlide
                                    ? (v) {
                                        final target = v.round().clamp(0, maxCount - 1);
                                        setState(() => _dragValue = null);
                                        if (isChapterMode) {
                                          widget.onJumpToChapter(target);
                                        } else {
                                          widget.onJumpToPage(target);
                                        }
                                      }
                                    : null,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: '下一章',
                            onPressed: widget.onNextChapter,
                            icon: const Icon(
                              Icons.chevron_right_rounded,
                              size: 20,
                            ),
                            visualDensity: VisualDensity.standard,
                          ),
                        ],
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          Text(
                            statusLabel,
                            style: TextStyle(
                              color: tokens.inkMuted,
                              fontSize: 10.5,
                              fontFeatures: const <FontFeature>[
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          MinimalPill(
                            label: isChapterMode ? '按章节' : '按分页',
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            onTap: widget.onToggleSliderMode,
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      const HairlineDivider(),
                      const SizedBox(height: 6),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: _DockActionItem(
                              icon: Icons.format_list_bulleted_rounded,
                              label: '目录',
                              onTap: widget.onOpenToc,
                            ),
                          ),
                          Expanded(
                            child: _DockActionItem(
                              icon: Icons.text_fields_rounded,
                              label: '排版',
                              onTap: widget.onOpenTypography,
                            ),
                          ),
                          Expanded(
                            child: _DockActionItem(
                              icon: Icons.auto_awesome_outlined,
                              label: 'AI',
                              onTap: widget.onOpenAi,
                            ),
                          ),
                          Expanded(
                            child: _DockActionItem(
                              icon: Icons.tune_rounded,
                              label: '设置',
                              onTap: widget.onOpenSettings,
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
        ),
      ),
    );
  }
}

class _DockActionItem extends StatelessWidget {
  const _DockActionItem({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return AppPressInkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(icon, size: 19, color: tokens.inkSecondary),
            const SizedBox(height: 3),
            Text(
              label,
              style: TextStyle(
                color: tokens.inkSecondary,
                fontSize: 11,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ReaderRightEdgeDock extends StatelessWidget {
  const ReaderRightEdgeDock({
    super.key,
    required this.isTtsActive,
    required this.isAutoTurnActive,
    required this.autoTurnSeconds,
    required this.isDarkTheme,
    required this.onToggleTts,
    required this.onToggleAutoTurn,
    required this.onToggleDayNight,
  });

  final bool isTtsActive;
  final bool isAutoTurnActive;
  final int autoTurnSeconds;
  final bool isDarkTheme;
  final VoidCallback onToggleTts;
  final VoidCallback onToggleAutoTurn;
  final VoidCallback onToggleDayNight;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isLiquid = tokens.appStyle == AppStyle.liquidGlass;
    final isDark = ThemeData.estimateBrightnessForColor(tokens.canvasBg) ==
        Brightness.dark;
    const dockRadius = BorderRadius.only(
      topLeft: Radius.circular(18),
      bottomLeft: Radius.circular(18),
    );
    final edgeBorder = isLiquid
        ? Colors.white.withValues(alpha: isDark ? 0.28 : 0.70)
        : tokens.hairlineBorder;
    final inner = Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        _EdgeDockButton(
          icon: isTtsActive
              ? Icons.headphones_rounded
              : Icons.headphones_outlined,
          tooltip: '听书',
          selected: isTtsActive,
          onTap: onToggleTts,
        ),
        SizedBox(
          width: 30,
          child: Divider(
            height: tokens.hairlineWidth,
            thickness: tokens.hairlineWidth,
            color: tokens.hairlineBorder,
          ),
        ),
        _EdgeDockButton(
          icon: isAutoTurnActive
              ? Icons.pause_circle_outline_rounded
              : Icons.play_circle_outline_rounded,
          tooltip: isAutoTurnActive ? '暂停自动阅读（每 $autoTurnSeconds 秒）' : '自动阅读',
          selected: isAutoTurnActive,
          onTap: onToggleAutoTurn,
        ),
        SizedBox(
          width: 30,
          child: Divider(
            height: tokens.hairlineWidth,
            thickness: tokens.hairlineWidth,
            color: tokens.hairlineBorder,
          ),
        ),
        _EdgeDockButton(
          icon: isDarkTheme
              ? Icons.light_mode_outlined
              : Icons.dark_mode_outlined,
          tooltip: isDarkTheme ? '切换白天模式' : '切换夜间模式',
          selected: false,
          onTap: onToggleDayNight,
        ),
      ],
    );
    final glassBody = ClipRRect(
      borderRadius: dockRadius,
      child: BackdropFilter(
        enabled: isLiquid,
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: Container(
          decoration: BoxDecoration(
            color: isLiquid
                ? tokens.cardSurface.withValues(alpha: isDark ? 0.44 : 0.36)
                : tokens.cardSurface.withValues(alpha: 0.94),
            borderRadius: dockRadius,
            border: Border(
              top: BorderSide(color: edgeBorder, width: tokens.hairlineWidth),
              left: BorderSide(color: edgeBorder, width: tokens.hairlineWidth),
              bottom: BorderSide(
                color: edgeBorder,
                width: tokens.hairlineWidth,
              ),
            ),
          ),
          child: inner,
        ),
      ),
    );
    if (isLiquid) {
      return CustomPaint(
        painter: _OuterOverlayShadowPainter(
          radius: dockRadius,
          color: tokens.shadowColor.withValues(alpha: isDark ? 0.40 : 0.14),
          blurRadius: 18,
          offset: const Offset(-2, 6),
        ),
        child: glassBody,
      );
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: dockRadius,
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: tokens.shadowColor,
            blurRadius: 18,
            offset: const Offset(-2, 6),
          ),
        ],
      ),
      child: glassBody,
    );
  }
}

class _EdgeDockButton extends StatelessWidget {
  const _EdgeDockButton({
    required this.icon,
    required this.tooltip,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final fg = selected ? tokens.accent : tokens.inkSecondary;

    return Semantics(
      button: true,
      selected: selected,
      child: Tooltip(
        message: tooltip,
        child: Material(
          color: selected ? tokens.accentSoft : Colors.transparent,
          child: AppPressInkWell(
            onTap: onTap,
            child: SizedBox(
              width: AppMetrics.tapTarget,
              height: AppMetrics.tapTarget,
              child: Icon(icon, size: 22, color: fg),
            ),
          ),
        ),
      ),
    );
  }
}

class ReaderLockOverlay extends StatefulWidget {
  const ReaderLockOverlay({
    super.key,
    required this.onUnlock,
    required this.onLockedTapHint,
  });

  final VoidCallback onUnlock;
  final VoidCallback onLockedTapHint;

  @override
  State<ReaderLockOverlay> createState() => _ReaderLockOverlayState();
}

class _ReaderLockOverlayState extends State<ReaderLockOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController;
  late final Animation<double> _scaleAnim;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
    );
    _scaleAnim = TweenSequence<double>(<TweenSequenceItem<double>>[
      TweenSequenceItem<double>(
        tween: Tween<double>(begin: 1.0, end: 1.08),
        weight: 50,
      ),
      TweenSequenceItem<double>(
        tween: Tween<double>(begin: 1.08, end: 1.0),
        weight: 50,
      ),
    ]).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeOutCubic),
    );
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  void _triggerPulse() {
    _pulseController.forward(from: 0.0);
    widget.onLockedTapHint();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _triggerPulse,
          onLongPress: _triggerPulse,
          onHorizontalDragStart: (_) => _triggerPulse(),
          onVerticalDragStart: (_) => _triggerPulse(),
          child: const SizedBox.expand(),
        ),
        Positioned(
          right: 18,
          bottom: 34 + bottomInset,
          child: ScaleTransition(
            scale: _scaleAnim,
            child: Semantics(
              label: '点击解锁屏幕',
              button: true,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: BackdropFilter(
                  filter: ImageFilter.blur(
                    sigmaX: tokens.appStyle == AppStyle.liquidGlass ? 12 : 10,
                    sigmaY: tokens.appStyle == AppStyle.liquidGlass ? 12 : 10,
                  ),
                  child: Material(
                    color: tokens.appStyle == AppStyle.liquidGlass
                        ? tokens.cardSurface.withValues(
                            alpha: ThemeData.estimateBrightnessForColor(
                                      tokens.canvasBg,
                                    ) ==
                                    Brightness.dark
                                ? 0.44
                                : 0.42,
                          )
                        : tokens.cardSurface.withValues(alpha: 0.80),
                    shape: StadiumBorder(
                      side: BorderSide(
                        color: tokens.appStyle == AppStyle.liquidGlass
                            ? Colors.white.withValues(
                                alpha: ThemeData.estimateBrightnessForColor(
                                          tokens.canvasBg,
                                        ) ==
                                        Brightness.dark
                                    ? 0.30
                                    : 0.72,
                              )
                            : tokens.hairlineBorder,
                        width: tokens.hairlineWidth,
                      ),
                    ),
                    child: AppPressInkWell(
                      onTap: widget.onUnlock,
                      onLongPress: widget.onUnlock,
                      customBorder: const StadiumBorder(),
                      child: SizedBox(
                        height: 44,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Icon(
                                Icons.lock_open_rounded,
                                size: 17,
                                color: tokens.accent,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                '点击解锁',
                                style: TextStyle(
                                  color: tokens.inkPrimary,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class ReaderSelectionActionBubble extends StatelessWidget {
  const ReaderSelectionActionBubble({
    super.key,
    required this.selectionInfo,
    required this.viewportSize,
    this.bottomObstacleHeight = 0.0,
    required this.onCopy,
    required this.onReadAloud,
    required this.onDict,
    required this.onSearch,
    required this.onPurify,
    required this.onNote,
  });

  final ReaderSelectionInfo selectionInfo;
  final Size viewportSize;
  final double bottomObstacleHeight;
  final VoidCallback onCopy;
  final VoidCallback onReadAloud;
  final VoidCallback onDict;
  final VoidCallback onSearch;
  final VoidCallback onPurify;
  final VoidCallback onNote;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final safePadding = MediaQuery.paddingOf(context);
    final rect = selectionInfo.selectionRect;
    const bubbleHeight = 52.0;
    const itemWidth = 52.0;
    final availableWidth =
        math.max(120.0, viewportSize.width - safePadding.horizontal - 20.0);
    final bubbleWidth = math.min(availableWidth, itemWidth * 6 + 12.0);
    final minLeft = safePadding.left + 10.0;
    final maxLeft = math.max(
      minLeft,
      viewportSize.width - safePadding.right - bubbleWidth - 10.0,
    );
    final rawLeft = rect.center.dx - bubbleWidth / 2;
    final left = rawLeft.clamp(minLeft, maxLeft).toDouble();
    final minTop = safePadding.top + 12.0;
    final maxTop = math.max(
      minTop,
      viewportSize.height -
          safePadding.bottom -
          bottomObstacleHeight -
          bubbleHeight -
          12.0,
    );
    final flipBelow = rect.top - bubbleHeight - 14.0 < minTop;
    final top = (flipBelow
            ? (rect.bottom + 14.0).clamp(minTop, maxTop)
            : (rect.top - bubbleHeight - 14.0).clamp(minTop, maxTop))
        .toDouble();
    final arrowLocalX =
        (rect.center.dx - left).clamp(18.0, bubbleWidth - 18.0).toDouble();

    final actions = <({IconData icon, String label, VoidCallback onTap})>[
      (icon: Icons.copy_rounded, label: '复制', onTap: onCopy),
      (icon: Icons.record_voice_over_outlined, label: '朗读', onTap: onReadAloud),
      (icon: Icons.menu_book_outlined, label: '字典', onTap: onDict),
      (icon: Icons.search_rounded, label: '搜索', onTap: onSearch),
      (icon: Icons.cleaning_services_outlined, label: '净化', onTap: onPurify),
      (icon: Icons.edit_note_rounded, label: '笔记', onTap: onNote),
    ];

    final isLiquid = tokens.appStyle == AppStyle.liquidGlass;
    final isDark = ThemeData.estimateBrightnessForColor(tokens.canvasBg) ==
        Brightness.dark;
    final bubbleFill = isLiquid
        ? tokens.cardSurface.withValues(alpha: isDark ? 0.48 : 0.44)
        : tokens.cardSurface;
    final bubbleBorder = isLiquid
        ? Colors.white.withValues(alpha: isDark ? 0.28 : 0.72)
        : tokens.hairlineBorder;
    final bubbleRow = Row(
      children: actions.map((action) {
        return Expanded(
          child: Semantics(
            label: action.label,
            button: true,
            child: AppPressInkWell(
              onTap: action.onTap,
              borderRadius: BorderRadius.circular(10),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Icon(action.icon, size: 17, color: tokens.inkPrimary),
                  const SizedBox(height: 2),
                  Text(
                    action.label,
                    maxLines: 1,
                    style: TextStyle(
                      color: tokens.inkSecondary,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }).toList(growable: false),
    );
    const cardRadius = BorderRadius.all(Radius.circular(16));
    final cardBody = ClipRRect(
      borderRadius: cardRadius,
      child: BackdropFilter(
        enabled: isLiquid,
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: Container(
          width: bubbleWidth,
          height: bubbleHeight,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            color: bubbleFill,
            borderRadius: cardRadius,
            border: Border.all(
              color: bubbleBorder,
              width: tokens.hairlineWidth,
            ),
          ),
          child: bubbleRow,
        ),
      ),
    );
    final card = isLiquid
        ? CustomPaint(
            painter: _OuterOverlayShadowPainter(
              radius: cardRadius,
              color: tokens.shadowColor.withValues(alpha: isDark ? 0.34 : 0.14),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
            child: cardBody,
          )
        : DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: cardRadius,
              boxShadow: <BoxShadow>[
                BoxShadow(
                  color: tokens.shadowColor.withValues(alpha: 0.22),
                  blurRadius: 24,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: cardBody,
          );

    final triangle = Transform.rotate(
      angle: math.pi / 4,
      child: Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(
          color: isLiquid
              ? tokens.cardSurface.withValues(alpha: isDark ? 0.72 : 0.78)
              : bubbleFill,
          border: Border(
            top: flipBelow
                ? BorderSide(color: bubbleBorder, width: tokens.hairlineWidth)
                : BorderSide.none,
            left: flipBelow
                ? BorderSide(color: bubbleBorder, width: tokens.hairlineWidth)
                : BorderSide.none,
            right: !flipBelow
                ? BorderSide(color: bubbleBorder, width: tokens.hairlineWidth)
                : BorderSide.none,
            bottom: !flipBelow
                ? BorderSide(color: bubbleBorder, width: tokens.hairlineWidth)
                : BorderSide.none,
          ),
        ),
      ),
    );

    return Positioned(
      left: left,
      top: flipBelow ? top - 5 : top,
      child: SizedBox(
        width: bubbleWidth,
        height: bubbleHeight + 10,
        child: Stack(
          clipBehavior: Clip.none,
          children: <Widget>[
            Positioned(
              left: arrowLocalX - 5,
              top: flipBelow ? 0 : bubbleHeight - 5,
              child: triangle,
            ),
            Positioned(
              left: 0,
              top: flipBelow ? 5 : 0,
              child: card,
            ),
          ],
        ),
      ),
    );
  }
}

class _OuterOverlayShadowPainter extends CustomPainter {
  const _OuterOverlayShadowPainter({
    required this.radius,
    required this.color,
    required this.blurRadius,
    required this.offset,
  });

  final BorderRadius radius;
  final Color color;
  final double blurRadius;
  final Offset offset;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || color.a == 0) return;
    final rect = Offset.zero & size;
    final rrect = radius.toRRect(rect);
    final pad = blurRadius * 2 + offset.distance + 4;
    final outer = rect.inflate(pad);
    final clip = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(outer)
      ..addRRect(rrect);

    canvas.save();
    canvas.clipPath(clip);
    canvas.drawRRect(
      rrect.shift(offset),
      Paint()
        ..color = color
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, blurRadius * 0.55),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_OuterOverlayShadowPainter oldDelegate) =>
      radius != oldDelegate.radius ||
      color != oldDelegate.color ||
      blurRadius != oldDelegate.blurRadius ||
      offset != oldDelegate.offset;
}
