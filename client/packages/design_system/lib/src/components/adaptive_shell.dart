import 'dart:async';
import 'dart:math' as math;

import 'package:core_domain/core_domain.dart';
import 'package:design_system/src/components/hairline_divider.dart';
import 'package:design_system/src/theme/app_component_style.dart';
import 'package:design_system/src/theme/app_motion.dart';
import 'package:design_system/src/theme/app_theme.dart';
import 'package:design_system/src/tokens/app_tokens.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

class AdaptiveNavItem {
  const AdaptiveNavItem({
    required this.label,
    this.shortLabel,
    required this.icon,
    required this.selectedIcon,
  });

  final String label;
  final String? shortLabel;
  final IconData icon;
  final IconData selectedIcon;
}

/// A single moving liquid-glass selection surface, not two fading highlights.
/// Supports both retargetable tap glides and direct horizontal scrubbing.
class _NavigationLane extends StatefulWidget {
  const _NavigationLane({
    required this.items,
    required this.currentIndex,
    required this.onSelect,
    this.vertical = false,
  });

  final List<AdaptiveNavItem> items;
  final int currentIndex;
  final ValueChanged<int> onSelect;
  final bool vertical;

  @override
  State<_NavigationLane> createState() => _NavigationLaneState();
}

class _NavigationLaneState extends State<_NavigationLane>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late double _fromPos;
  late double _toPos;
  late double _position;
  double _travel = 0.0;
  bool _isDragging = false;
  double _dragStretch = 0.0;
  int _lastHoveredIndex = 0;
  bool _reduceMotion = false;
  double _laneWidth = 0.0;

  @override
  void initState() {
    super.initState();
    final initial = _clampedIndex(widget.currentIndex).toDouble();
    _fromPos = initial;
    _toPos = initial;
    _position = initial;
    _lastHoveredIndex = initial.round();
    _controller = AnimationController(
      vsync: this,
      value: 1.0,
      duration: AppMotion.tab,
    )..addListener(_handleTick);
  }

  int _clampedIndex(int index) {
    if (widget.items.isEmpty) return 0;
    return index.clamp(0, widget.items.length - 1);
  }

  void _handleTick() {
    if (_isDragging) return;
    final t = AppMotion.settle.transform(_controller.value);
    setState(() {
      _position = _fromPos + (_toPos - _fromPos) * t;
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = AppMotion.reduced(context);
    if (_reduceMotion && !_isDragging) {
      _controller.stop();
      _controller.value = 1.0;
      final target = _clampedIndex(widget.currentIndex).toDouble();
      _fromPos = target;
      _toPos = target;
      _position = target;
      _travel = 0.0;
    }
  }

  @override
  void didUpdateWidget(covariant _NavigationLane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.items.isEmpty) return;
    final target = _clampedIndex(widget.currentIndex);
    if (!_isDragging &&
        (oldWidget.currentIndex != widget.currentIndex ||
            oldWidget.items.length != widget.items.length)) {
      if (_controller.isAnimating && (_toPos - target).abs() < 0.001) {
        return;
      }
      _animateTo(target);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _animateTo(int targetIndex) {
    final target = _clampedIndex(targetIndex).toDouble();
    if (_reduceMotion) {
      _controller.stop();
      _controller.value = 1.0;
      setState(() {
        _fromPos = target;
        _toPos = target;
        _position = target;
        _travel = 0.0;
      });
      return;
    }
    _fromPos = _position.clamp(0.0, math.max(0.0, widget.items.length - 1.0));
    _toPos = target;
    _travel = (_toPos - _fromPos).abs();
    if (_travel < 0.001) {
      _controller.value = 1.0;
      setState(() {
        _position = target;
        _travel = 0.0;
      });
      return;
    }
    _controller.forward(from: 0.0);
  }

  double _rawPosForDx(double dx) {
    final count = widget.items.length;
    if (count <= 1 || _laneWidth <= 0) return 0.0;
    final effectiveDx =
        Directionality.of(context) == TextDirection.rtl ? _laneWidth - dx : dx;
    final slotWidth = _laneWidth / count;
    final raw = (effectiveDx / slotWidth) - 0.5;
    final maxIdx = (count - 1).toDouble();
    if (raw < 0.0) {
      return _reduceMotion ? 0.0 : (raw * 0.18).clamp(-0.06, 0.0);
    }
    if (raw > maxIdx) {
      return _reduceMotion
          ? maxIdx
          : maxIdx + ((raw - maxIdx) * 0.18).clamp(0.0, 0.06);
    }
    return raw;
  }

  void _handleDragStart(DragStartDetails details) {
    if (widget.vertical || widget.items.length <= 1 || _laneWidth <= 0) return;
    _controller.stop();
    final nextPos = _rawPosForDx(details.localPosition.dx);
    final hovered = _clampedIndex(nextPos.round());
    setState(() {
      _isDragging = true;
      _dragStretch = 0.0;
      _position = nextPos;
      _lastHoveredIndex = hovered;
    });
    if (hovered != widget.currentIndex) {
      unawaited(HapticFeedback.selectionClick());
      widget.onSelect(hovered);
    }
  }

  void _handleDragUpdate(DragUpdateDetails details) {
    if (!_isDragging || widget.items.length <= 1 || _laneWidth <= 0) return;
    final slotWidth = _laneWidth / widget.items.length;
    final nextPos = _rawPosForDx(details.localPosition.dx);
    final deltaSlots = (details.primaryDelta ?? 0.0).abs() / slotWidth;
    final targetStretch = (deltaSlots * 3.8).clamp(0.0, 1.0);
    final nextStretch = _reduceMotion
        ? 0.0
        : (_dragStretch * 0.55 + targetStretch * 0.45).clamp(0.0, 1.0);
    final hovered = _clampedIndex(nextPos.round());
    setState(() {
      _position = nextPos;
      _dragStretch = nextStretch;
    });
    if (hovered != _lastHoveredIndex) {
      _lastHoveredIndex = hovered;
      if (hovered != widget.currentIndex) {
        unawaited(HapticFeedback.selectionClick());
        widget.onSelect(hovered);
      }
    }
  }

  void _finishDrag([DragEndDetails? details]) {
    if (!_isDragging) return;
    final vx = details?.velocity.pixelsPerSecond.dx ?? 0.0;
    final flingOffset = _reduceMotion
        ? 0.0
        : (vx.abs() > 260 ? (vx > 0 ? 0.35 : -0.35) : 0.0);
    final target = _clampedIndex((_position + flingOffset).round());
    setState(() {
      _isDragging = false;
      _dragStretch = 0.0;
      _lastHoveredIndex = target;
    });
    if (target != widget.currentIndex) {
      widget.onSelect(target);
    }
    _animateTo(target);
  }

  BoxDecoration _indicatorDecoration(
    AppComponentStyle finish,
    AppTokens tokens,
    double lift,
  ) {
    if (finish.underlinedTabs) {
      return BoxDecoration(
        color: tokens.accent,
        borderRadius: BorderRadius.circular(2),
      );
    }
    final base = finish.tabDecoration(tokens);
    if (finish.style != AppStyle.liquidGlass || lift <= 0.001) {
      return base;
    }
    final activeFill = Color.alphaBlend(
      tokens.accent.withValues(alpha: .24),
      tokens.cardSurface.withValues(alpha: .76),
    );
    final rimColor = Color.lerp(
      Colors.white.withValues(alpha: .72),
      tokens.accent.withValues(alpha: .45),
      0.30,
    )!;
    final lifted = BoxDecoration(
      color: activeFill,
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: <Color>[
          Colors.white.withValues(alpha: .34),
          Colors.white.withValues(alpha: .06),
          tokens.accent.withValues(alpha: .18),
        ],
        stops: const [0, .5, 1],
      ),
      borderRadius: base.borderRadius,
      border: Border.all(
        color: rimColor.withValues(alpha: .58),
        width: 1.0,
      ),
      boxShadow: <BoxShadow>[
        BoxShadow(
          color: tokens.accent.withValues(alpha: .22),
          blurRadius: 14,
          spreadRadius: -2,
          offset: const Offset(0, 3),
        ),
      ],
    );
    return BoxDecoration.lerp(base, lifted, lift.clamp(0.0, 1.0)) ?? base;
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    if (items.isEmpty) return const SizedBox.shrink();
    final tokens = context.tokens;
    final finish = AppComponentStyle.of(context);
    final radius = finish.radius(tokens, AppSurfaceRole.pill);
    final vertical = widget.vertical;
    final count = items.length;
    final alignment = count == 1
        ? 0.0
        : 2 * _position / (count - 1) - 1;

    final flight = (!_reduceMotion && _controller.isAnimating)
        ? math.sin(math.pi * AppMotion.settle.transform(_controller.value))
        : 0.0;
    final stretch = _reduceMotion
        ? 0.0
        : (_isDragging
              ? _dragStretch
              : flight * (_travel.clamp(0.5, 2.5) / 2.5));
    final lift = _reduceMotion
        ? 0.0
        : (_isDragging
              ? 1.0
              : flight * (_travel.clamp(0.5, 2.0) / 2.0));

    final lane = Stack(
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final slotW = vertical
                    ? constraints.maxWidth
                    : constraints.maxWidth / count;
                final slotH = vertical
                    ? constraints.maxHeight / count
                    : constraints.maxHeight;
                final baseW = finish.underlinedTabs
                    ? (vertical ? 2.0 : 24.0)
                    : math.max(48.0, slotW - 6.0);
                final baseH = finish.underlinedTabs
                    ? (vertical ? 20.0 : 2.0)
                    : (vertical
                          ? math.min(60.0, math.max(46.0, slotH - 10.0))
                          : math.max(44.0, slotH - 2.0));
                final indicatorWidth = finish.underlinedTabs
                    ? (vertical ? baseW : baseW + 10.0 * stretch)
                    : (vertical
                          ? baseW
                          : baseW + 16.0 * stretch + 4.0 * lift);
                final indicatorHeight = finish.underlinedTabs
                    ? (vertical ? baseH + 8.0 * stretch : baseH)
                    : (vertical
                          ? baseH + 10.0 * stretch + 4.0 * lift
                          : baseH - 2.0 * stretch + 2.0 * lift);
                final slotAlign = finish.underlinedTabs
                    ? Alignment.topCenter
                    : Alignment.center;

                return Align(
                  alignment: vertical
                      ? Alignment(0, alignment)
                      : AlignmentDirectional(alignment, 0),
                  child: FractionallySizedBox(
                    widthFactor: vertical ? 1 : 1 / count,
                    heightFactor: vertical ? 1 / count : 1,
                    child: Align(
                      alignment: slotAlign,
                      child: OverflowBox(
                        alignment: slotAlign,
                        minWidth: 0,
                        maxWidth: vertical ? null : double.infinity,
                        minHeight: 0,
                        maxHeight: vertical ? double.infinity : null,
                        child: Transform.scale(
                          scale: 1.0 + 0.05 * lift,
                          child: Container(
                            key: const ValueKey('nav-indicator'),
                            width: indicatorWidth,
                            height: indicatorHeight,
                            decoration: _indicatorDecoration(
                              finish,
                              tokens,
                              lift,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        Flex(
          direction: vertical ? Axis.vertical : Axis.horizontal,
          mainAxisSize: vertical ? MainAxisSize.min : MainAxisSize.max,
          children: List.generate(count, (index) {
            final item = items[index];
            final focus = (1.0 - (_position - index).abs()).clamp(0.0, 1.0);
            final selected = _isDragging
                ? _lastHoveredIndex == index
                : widget.currentIndex == index;
            final activeColor = finish.underlinedTabs
                ? tokens.accent
                : finish.selectionInk(tokens);
            final color = Color.lerp(tokens.inkMuted, activeColor, focus)!;
            final itemScale = _reduceMotion
                ? 1.0
                : 1.0 + (_isDragging ? 0.05 * focus : 0.03 * flight * focus);
            final button = Semantics(
              selected: selected,
              button: true,
              child: AppPressInkWell(
                onTap: () => widget.onSelect(index),
                borderRadius: radius,
                splashColor: Colors.transparent,
                highlightColor: Colors.transparent,
                hoverColor: Colors.transparent,
                focusColor: Colors.transparent,
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: 2,
                    vertical: vertical ? 14 : 7,
                  ),
                  child: Transform.scale(
                    scale: itemScale,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Transform.scale(
                          scale: _reduceMotion ? 1 : 1 + .06 * focus,
                          child: Icon(
                            focus >= 0.5 ? item.selectedIcon : item.icon,
                            size: 20,
                            color: color,
                          ),
                        ),
                        SizedBox(height: vertical ? 6 : 5),
                        LayoutBuilder(
                          builder: (context, slot) {
                            final size = MediaQuery.textScalerOf(
                              context,
                            ).scale(AppMetrics.caption);
                            final compact =
                                !vertical &&
                                size * item.label.runes.length > slot.maxWidth;
                            return Text(
                              compact
                                  ? item.shortLabel ?? item.label
                                  : item.label,
                              semanticsLabel: item.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: color,
                                fontSize: AppMetrics.caption,
                                fontWeight: focus >= 0.5
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
            return vertical
                ? SizedBox(width: double.infinity, child: button)
                : Expanded(child: button);
          }),
        ),
      ],
    );

    if (vertical) return lane;
    return LayoutBuilder(
      builder: (context, constraints) {
        _laneWidth = constraints.maxWidth;
        return GestureDetector(
          behavior: HitTestBehavior.translucent,
          onHorizontalDragStart: _handleDragStart,
          onHorizontalDragUpdate: _handleDragUpdate,
          onHorizontalDragEnd: _finishDrag,
          onHorizontalDragCancel: _finishDrag,
          child: lane,
        );
      },
    );
  }
}

class FloatingBottomDock extends StatelessWidget {
  const FloatingBottomDock({
    super.key,
    required this.items,
    required this.currentIndex,
    required this.onSelect,
    this.embedded = false,
    this.collapsed = false,
    this.collapseProgress,
    this.onExpandRequested,
  });

  final List<AdaptiveNavItem> items;
  final int currentIndex;
  final ValueChanged<int> onSelect;
  final bool embedded;
  final bool collapsed;

  /// Shared animated value in `[0, 1]` where `0` is expanded and `1` is
  /// collapsed. Falls back to [collapsed] when rendered standalone.
  final double? collapseProgress;
  final VoidCallback? onExpandRequested;

  static const double expandedHeight = 70.0;
  static const double collapsedWidth = 74.0;
  static const double collapsedHeight = 54.0;

  static double expandedHeightFor(BuildContext context) {
    final captionHeight =
        MediaQuery.textScalerOf(context).scale(AppMetrics.caption) * 1.6;
    // 12 (dock vertical pad) + 14 (lane vertical pad) + 20 (icon) + 5 (gap).
    return math.max(expandedHeight, 51.0 + captionHeight);
  }

  static double collapsedHeightFor(BuildContext context) {
    final captionHeight =
        MediaQuery.textScalerOf(context).scale(AppMetrics.caption - 0.5) * 1.35;
    // 8 (vertical breathing room) + 20 (icon) + 3 (gap).
    return math.max(collapsedHeight, 31.0 + captionHeight);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final finish = AppComponentStyle.of(context);
    final activeIndex = items.isEmpty
        ? 0
        : currentIndex.clamp(0, items.length - 1);
    final activeItem = items.isEmpty ? null : items[activeIndex];
    final dockRadius = finish.radius(tokens, AppSurfaceRole.nav);
    final t = (collapseProgress ?? (collapsed ? 1.0 : 0.0)).clamp(0.0, 1.0);
    final resolvedExpandedHeight = expandedHeightFor(context);
    final resolvedCollapsedHeight = collapsedHeightFor(context);

    Widget buildExpanded(double fullWidth) => SizedBox(
          width: fullWidth,
          height: resolvedExpandedHeight,
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: embedded ? 4 : 6,
              vertical: 6,
            ),
            child: Material(
              type: MaterialType.transparency,
              child: _NavigationLane(
                items: items,
                currentIndex: currentIndex,
                onSelect: onSelect,
              ),
            ),
          ),
        );

    Widget buildCollapsed() {
      if (activeItem == null) return const SizedBox.shrink();
      final activeColor = finish.underlinedTabs
          ? tokens.accent
          : finish.selectionInk(tokens);
      return SizedBox(
        key: const ValueKey('dock-collapsed-pill'),
        width: collapsedWidth,
        height: resolvedCollapsedHeight,
        child: Material(
          type: MaterialType.transparency,
          child: Semantics(
            button: true,
            selected: true,
            label: '${activeItem.label}，点按展开菜单栏',
            child: AppPressInkWell(
              borderRadius: dockRadius,
              onTap: onExpandRequested,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(
                    activeItem.selectedIcon,
                    size: 20,
                    color: activeColor,
                  ),
                  const SizedBox(height: 3),
                  Text(
                    activeItem.shortLabel ?? activeItem.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: activeColor,
                      fontSize: AppMetrics.caption - 0.5,
                      fontWeight: FontWeight.w600,
                      height: 1.05,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxAvailable = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : items.length * 84.0;
        final fullWidth = embedded
            ? maxAvailable
            : math.min(maxAvailable, items.length * 84.0 + 12.0);
        final targetWidth = collapsedWidth.clamp(0.0, fullWidth);
        final width = fullWidth + (targetWidth - fullWidth) * t;
        final height =
            resolvedExpandedHeight +
            (resolvedCollapsedHeight - resolvedExpandedHeight) * t;

        // Smooth layered crossfade with zero abrupt switch or clipped pop-in:
        // - Expanded lane fades out fast on collapse and glides in gently as
        //   the pill finishes opening on expand.
        // - Collapsed capsule holds left edge and fades cleanly across mid-arc.
        final expandedOpacity = Curves.easeOutCubic.transform(
          (1.0 - t / 0.52).clamp(0.0, 1.0),
        );
        final collapsedOpacity = Curves.easeOutCubic.transform(
          ((t - 0.42) / 0.44).clamp(0.0, 1.0),
        );
        final expandedDx = -10.0 * t;

        return Align(
          alignment: Alignment.centerLeft,
          child: Container(
            key: const ValueKey('floating-bottom-dock'),
            width: width.clamp(0.0, fullWidth),
            height: height,
            margin: embedded
                ? EdgeInsets.zero
                : const EdgeInsets.fromLTRB(22, 0, 22, 14),
            decoration: finish.decoration(tokens, AppSurfaceRole.nav),
            child: finish.adorn(
              tokens,
              AppSurfaceRole.nav,
              ClipRRect(
                borderRadius: dockRadius,
                child: Stack(
                  clipBehavior: Clip.hardEdge,
                  alignment: Alignment.centerLeft,
                  children: <Widget>[
                    if (expandedOpacity > 0.005)
                      Positioned(
                        left: 0,
                        top: (height - resolvedExpandedHeight) * 0.5,
                        width: fullWidth,
                        height: resolvedExpandedHeight,
                        child: IgnorePointer(
                          ignoring: t > 0.35,
                          child: ExcludeSemantics(
                            excluding: t > 0.35,
                            child: Opacity(
                              opacity: expandedOpacity,
                              child: Transform.translate(
                                offset: Offset(expandedDx, 0),
                                child: buildExpanded(fullWidth),
                              ),
                            ),
                          ),
                        ),
                      ),
                    if (collapsedOpacity > 0.005)
                      Positioned(
                        left: 0,
                        top: (height - resolvedCollapsedHeight) * 0.5,
                        width: targetWidth,
                        height: resolvedCollapsedHeight,
                        child: IgnorePointer(
                          ignoring: t < 0.65,
                          child: ExcludeSemantics(
                            excluding: t < 0.65,
                            child: Opacity(
                              opacity: collapsedOpacity,
                              child: buildCollapsed(),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _FloatingSearchOrb extends StatelessWidget {
  const _FloatingSearchOrb({
    required this.onTap,
    required this.tooltip,
    this.onLongPress,
  });

  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;

    final finish = AppComponentStyle.of(context);
    final radius = finish.radius(tokens, AppSurfaceRole.nav);
    return Tooltip(
      message: tooltip,
      child: Container(
        width: 54,
        height: 54,
        decoration: finish.decoration(tokens, AppSurfaceRole.nav),
        child: finish.adorn(
          tokens,
          AppSurfaceRole.nav,
          Material(
            type: MaterialType.transparency,
            child: AppPressInkWell(
              borderRadius: radius,
              onTap: onTap,
              onLongPress: onLongPress,
              child: Icon(
                Icons.search_rounded,
                size: 22,
                color: tokens.inkPrimary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class FloatingSideRail extends StatelessWidget {
  const FloatingSideRail({
    super.key,
    required this.items,
    required this.currentIndex,
    required this.onSelect,
    this.onSearchTap,
    this.onSearchLongPress,
    this.searchTooltip = '搜索 (长按打开 AI 助手)',
    this.footer,
  });

  final List<AdaptiveNavItem> items;
  final int currentIndex;
  final ValueChanged<int> onSelect;
  final VoidCallback? onSearchTap;
  final VoidCallback? onSearchLongPress;
  final String searchTooltip;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final finish = AppComponentStyle.of(context);
    final isDark = ThemeData.estimateBrightnessForColor(tokens.canvasBg) ==
        Brightness.dark;
    final isEditorial = finish.style == AppStyle.editorial;
    final isLiquid = finish.style == AppStyle.liquidGlass;
    final isAurora = finish.style == AppStyle.aurora;

    final double? railRadius = isEditorial
        ? 0.0
        : (isLiquid ? 28.0 : (isAurora ? null : 24.0));
    final railMargin = isEditorial
        ? EdgeInsets.zero
        : const EdgeInsets.fromLTRB(14, 14, 8, 14);
    final railDecoration = isEditorial
        ? BoxDecoration(
            color: Color.alphaBlend(
              tokens.cardSurface.withValues(alpha: isDark ? .55 : .88),
              tokens.canvasBg,
            ),
            border: Border(
              right: BorderSide(
                color: tokens.hairlineBorder.withValues(alpha: .85),
                width: tokens.hairlineWidth,
              ),
            ),
          )
        : finish.decoration(
            tokens,
            AppSurfaceRole.nav,
            radius: railRadius,
          );

    final brandRadius = isEditorial
        ? BorderRadius.circular(10)
        : BorderRadius.circular(isLiquid ? 13 : 12);
    final brandDecoration = BoxDecoration(
      color: tokens.accent.withValues(
        alpha: isDark ? (isLiquid ? .20 : .16) : (isLiquid ? .13 : .10),
      ),
      borderRadius: brandRadius,
      border: isLiquid || isAurora
          ? Border.all(
              color: tokens.accent.withValues(alpha: isDark ? .30 : .20),
              width: 0.8,
            )
          : (isEditorial
                ? Border.all(
                    color: tokens.hairlineBorder.withValues(alpha: .8),
                    width: tokens.hairlineWidth,
                  )
                : null),
    );

    final searchRadius = finish.radius(tokens, AppSurfaceRole.pill);
    final searchDecoration = isLiquid
        ? BoxDecoration(
            color: isDark
                ? Colors.white.withValues(alpha: .08)
                : Colors.white.withValues(alpha: .46),
            borderRadius: searchRadius,
            border: Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: .16)
                  : Colors.white.withValues(alpha: .72),
              width: 0.85,
            ),
          )
        : isEditorial
        ? BoxDecoration(
            color: Colors.transparent,
            borderRadius: searchRadius,
            border: Border.all(
              color: tokens.hairlineBorder.withValues(alpha: .9),
              width: tokens.hairlineWidth,
            ),
          )
        : isAurora
        ? BoxDecoration(
            color: Color.alphaBlend(
              tokens.accent.withValues(alpha: isDark ? .12 : .08),
              tokens.cardSurfaceSubtle,
            ),
            borderRadius: searchRadius,
          )
        : finish.decoration(
            tokens,
            AppSurfaceRole.pill,
            elevated: false,
          );

    final dividerColor = isLiquid
        ? (isDark
              ? Colors.white.withValues(alpha: .14)
              : Colors.black.withValues(alpha: .08))
        : null;

    final railContent = Padding(
      padding: EdgeInsets.fromLTRB(8, isEditorial ? 18 : 16, 8, isEditorial ? 16 : 12),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          children: <Widget>[
            Container(
              key: const ValueKey('side-rail-brand'),
              width: 38,
              height: 38,
              decoration: brandDecoration,
              child: Icon(
                Icons.menu_book_outlined,
                size: 19,
                color: tokens.accent,
              ),
            ),
            if (onSearchTap != null) ...<Widget>[
              const SizedBox(height: 12),
              Tooltip(
                message: searchTooltip,
                child: AppPressInkWell(
                  onTap: onSearchTap,
                  onLongPress: onSearchLongPress,
                  borderRadius: searchRadius,
                  child: Container(
                    key: const ValueKey('side-rail-search'),
                    width: 44,
                    height: 36,
                    alignment: Alignment.center,
                    decoration: searchDecoration,
                    child: Icon(
                      Icons.search_rounded,
                      size: 19,
                      color: tokens.inkPrimary,
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            Expanded(
              child: SingleChildScrollView(
                child: _NavigationLane(
                  items: items,
                  currentIndex: currentIndex,
                  onSelect: onSelect,
                  vertical: true,
                ),
              ),
            ),
            if (footer != null) ...<Widget>[
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: dividerColor != null
                    ? Container(height: 0.7, color: dividerColor)
                    : const HairlineDivider(),
              ),
              const SizedBox(height: 8),
              footer!,
            ],
          ],
        ),
      ),
    );

    return Container(
      key: const ValueKey('floating-side-rail'),
      width: isEditorial ? 76 : 78,
      margin: railMargin,
      decoration: railDecoration,
      child: isEditorial
          ? railContent
          : finish.adorn(
              tokens,
              AppSurfaceRole.nav,
              railContent,
              borderRadius: railRadius,
            ),
    );
  }
}

/// Switches between live branch Navigators without discarding their stacks.
class AdaptiveBranchTransition extends StatefulWidget {
  const AdaptiveBranchTransition({
    super.key,
    required this.currentIndex,
    required this.branches,
  });

  final int currentIndex;
  final List<Widget> branches;

  @override
  State<AdaptiveBranchTransition> createState() =>
      _AdaptiveBranchTransitionState();
}

class _AdaptiveBranchTransitionState extends State<AdaptiveBranchTransition>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _progress;
  bool _forward = true;
  bool _reduceMotion = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      value: 1,
      duration: AppMotion.tab,
    );
    _progress = _controller.drive(CurveTween(curve: AppMotion.settle));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = AppMotion.reduced(context);
    if (_reduceMotion) {
      _controller.stop();
      _controller.value = 1;
    }
  }

  @override
  void didUpdateWidget(covariant AdaptiveBranchTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentIndex == widget.currentIndex) return;
    _forward = widget.currentIndex > oldWidget.currentIndex;
    if (!_reduceMotion) _controller.forward(from: 0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final span = (36 / MediaQuery.sizeOf(context).width).clamp(.025, .09);
    final slide = Tween<Offset>(
      begin: Offset(_forward != rtl ? span : -span, 0),
      end: Offset.zero,
    ).animate(_progress);
    // A branch stays mounted to retain its navigator, but only the selected
    // branch may paint. Exposed space shows the canvas, never the old text.
    return ColoredBox(
      color: context.tokens.canvasBg,
      child: ClipRect(
        child: Stack(
          fit: StackFit.expand,
          children: [
            for (var index = 0; index < widget.branches.length; index++)
              _branch(index, slide),
          ],
        ),
      ),
    );
  }

  Widget _branch(int index, Animation<Offset> slide) {
    final active = index == widget.currentIndex;
    return Offstage(
      key: ValueKey<int>(index),
      offstage: !active,
      child: TickerMode(
        enabled: active,
        child: ExcludeFocus(
          excluding: !active,
          child: ExcludeSemantics(
            excluding: !active,
            child: IgnorePointer(
              ignoring: !active,
              child: SlideTransition(
                position: active
                    ? slide
                    : const AlwaysStoppedAnimation(Offset.zero),
                child: FadeTransition(
                  opacity: active ? _progress : kAlwaysCompleteAnimation,
                  child: widget.branches[index],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class AdaptiveShell extends StatefulWidget {
  const AdaptiveShell({
    super.key,
    required this.items,
    required this.currentIndex,
    required this.onSelect,
    required this.body,
    this.onSearchTap,
    this.onSearchLongPress,
    this.searchTooltip = '搜索 (长按打开 AI 助手)',
    this.railFooter,
    this.wideBreakpoint = 720,
  });

  final List<AdaptiveNavItem> items;
  final int currentIndex;
  final ValueChanged<int> onSelect;
  final Widget body;
  final VoidCallback? onSearchTap;
  final VoidCallback? onSearchLongPress;
  final String searchTooltip;
  final Widget? railFooter;
  final double wideBreakpoint;

  static const double floatingDockReserveHeight = 84.0;

  @override
  State<AdaptiveShell> createState() => _AdaptiveShellState();
}

class _AdaptiveShellState extends State<AdaptiveShell>
    with SingleTickerProviderStateMixin {
  static const double _collapseThreshold = 24.0;
  static const double _expandThreshold = 14.0;
  static const Duration _collapseDuration = Duration(milliseconds: 260);
  static const Duration _expandDuration = Duration(milliseconds: 340);

  bool _dockCollapsed = false;
  double _scrollAccumulator = 0.0;
  late final AnimationController _collapseController = AnimationController(
    vsync: this,
    duration: _collapseDuration,
    reverseDuration: _expandDuration,
    value: 0.0,
  );
  late final Animation<double> _collapseCurve = CurvedAnimation(
    parent: _collapseController,
    curve: Curves.easeInOutCubic,
    reverseCurve: const Cubic(0.16, 1.0, 0.30, 1.0),
  );

  @override
  void dispose() {
    _collapseController.dispose();
    super.dispose();
  }

  void _setCollapsed(bool collapsed) {
    if (_dockCollapsed == collapsed) return;
    _dockCollapsed = collapsed;
    final reduced = AppMotion.reduced(context);
    if (reduced) {
      _collapseController.value = collapsed ? 1.0 : 0.0;
    } else if (collapsed) {
      unawaited(_collapseController.forward());
    } else {
      unawaited(_collapseController.reverse());
    }
  }

  @override
  void didUpdateWidget(covariant AdaptiveShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentIndex != widget.currentIndex && _dockCollapsed) {
      _scrollAccumulator = 0.0;
      _setCollapsed(false);
    }
  }

  void _expandDock() {
    _scrollAccumulator = 0.0;
    _setCollapsed(false);
  }

  bool _isFromPopupRoute(BuildContext? notificationContext) {
    if (notificationContext == null) return false;
    final route = ModalRoute.of(notificationContext);
    return route is PopupRoute<dynamic>;
  }

  bool _handleScroll(ScrollNotification notification) {
    // Only the primary vertical page scroll view drives dock contraction.
    // Ignore horizontal carousels, nested scrollers, and modal bottom sheets
    // (such as Discover's source picker mounted on a nested branch navigator).
    if (notification.metrics.axis != Axis.vertical) return false;
    if (notification.depth != 0) return false;
    if (_isFromPopupRoute(notification.context)) return false;

    final pixels = notification.metrics.pixels;
    if (pixels <= 8.0) {
      _scrollAccumulator = 0.0;
      if (_dockCollapsed && mounted) {
        _setCollapsed(false);
      }
      return false;
    }
    if (notification.metrics.outOfRange) return false;

    if (notification is ScrollUpdateNotification) {
      final delta = notification.scrollDelta;
      if (delta == null || delta == 0) return false;

      if ((delta > 0 && _scrollAccumulator < 0) ||
          (delta < 0 && _scrollAccumulator > 0)) {
        _scrollAccumulator = 0.0;
      }
      _scrollAccumulator += delta;

      if (!_dockCollapsed && _scrollAccumulator >= _collapseThreshold) {
        _scrollAccumulator = 0.0;
        if (mounted) _setCollapsed(true);
      } else if (_dockCollapsed && _scrollAccumulator <= -_expandThreshold) {
        _scrollAccumulator = 0.0;
        if (mounted) _setCollapsed(false);
      }
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isLiquid = tokens.appStyle == AppStyle.liquidGlass;

    Widget wrapBackdrop(Widget content) {
      if (!isLiquid) return content;
      return Stack(
        fit: StackFit.expand,
        children: <Widget>[
          const Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(child: _LiquidGlassBackdrop()),
            ),
          ),
          content,
        ],
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= widget.wideBreakpoint;
        final overlayStyle =
            AppTheme.systemOverlayStyleFor(Theme.of(context).brightness);
        if (isWide) {
          return AnnotatedRegion<SystemUiOverlayStyle>(
            value: overlayStyle,
            child: Scaffold(
              backgroundColor: tokens.canvasBg,
              body: wrapBackdrop(
                Row(
                  children: <Widget>[
                    SafeArea(
                      right: false,
                      child: FloatingSideRail(
                        items: widget.items,
                        currentIndex: widget.currentIndex,
                        onSelect: widget.onSelect,
                        onSearchTap: widget.onSearchTap,
                        onSearchLongPress: widget.onSearchLongPress,
                        searchTooltip: widget.searchTooltip,
                        footer: widget.railFooter,
                      ),
                    ),
                    Expanded(child: widget.body),
                  ],
                ),
              ),
            ),
          );
        }

        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: overlayStyle,
          child: Scaffold(
            backgroundColor: tokens.canvasBg,
            extendBody: true,
            body: wrapBackdrop(
              NotificationListener<ScrollNotification>(
                onNotification: _handleScroll,
                child: widget.body,
              ),
            ),
            bottomNavigationBar: SafeArea(
              top: false,
              child: widget.onSearchTap == null
                  ? AnimatedBuilder(
                      animation: _collapseCurve,
                      builder: (context, _) => Align(
                        alignment: Alignment.bottomLeft,
                        heightFactor: 1.0,
                        child: FloatingBottomDock(
                          items: widget.items,
                          currentIndex: widget.currentIndex,
                          onSelect: widget.onSelect,
                          collapsed: _dockCollapsed,
                          collapseProgress: _collapseCurve.value,
                          onExpandRequested: _expandDock,
                        ),
                      ),
                    )
                  : Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                      child: Builder(
                        builder: (context) {
                          final dockHeight =
                              FloatingBottomDock.expandedHeightFor(context);
                          return SizedBox(
                            height: dockHeight,
                            child: LayoutBuilder(
                              builder: (context, barConstraints) {
                                final dockMaxWidth = math.max(
                                  0.0,
                                  barConstraints.maxWidth - 64.0,
                                );
                                return AnimatedBuilder(
                                  animation: _collapseCurve,
                                  builder: (context, orbChild) {
                                    final t =
                                        _collapseCurve.value.clamp(0.0, 1.0);
                                    final orbVisible =
                                        (1.0 - t).clamp(0.0, 1.0);
                                    return Stack(
                                      clipBehavior: Clip.none,
                                      children: <Widget>[
                                        Positioned(
                                          left: 0,
                                          bottom: 0,
                                          width: dockMaxWidth,
                                          height: dockHeight,
                                          child: Align(
                                            alignment: Alignment.centerLeft,
                                            child: FloatingBottomDock(
                                              items: widget.items,
                                              currentIndex: widget.currentIndex,
                                              onSelect: widget.onSelect,
                                              embedded: true,
                                              collapsed: _dockCollapsed,
                                              collapseProgress: t,
                                              onExpandRequested: _expandDock,
                                            ),
                                          ),
                                        ),
                                        Positioned(
                                          right: 0,
                                          top: (dockHeight - 54.0) * 0.5,
                                          width: 54.0 * orbVisible,
                                          height: 54.0,
                                      child: KeyedSubtree(
                                        key: const ValueKey(
                                          'dock-search-orb-slot',
                                        ),
                                        child: orbVisible <= 0.01
                                            ? const SizedBox.shrink()
                                            : IgnorePointer(
                                                ignoring: _dockCollapsed,
                                                child: ExcludeSemantics(
                                                  excluding: _dockCollapsed,
                                                  child: Opacity(
                                                    opacity: Curves.easeOutCubic
                                                        .transform(orbVisible),
                                                    child: Transform.translate(
                                                      offset: Offset(
                                                        14.0 * t,
                                                        0,
                                                      ),
                                                      child: Transform.scale(
                                                        scale: 0.72 +
                                                            0.28 * orbVisible,
                                                        child: OverflowBox(
                                                          minWidth: 54,
                                                          maxWidth: 54,
                                                          minHeight: 54,
                                                          maxHeight: 54,
                                                          child: orbChild,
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
                              },
                              child: _FloatingSearchOrb(
                                onTap: widget.onSearchTap!,
                                onLongPress: widget.onSearchLongPress,
                                tooltip: widget.searchTooltip,
                              ),
                            );
                          },
                        ),
                      );
                    },
                  ),
                ),
            ),
          ),
        );
      },
    );
  }
}

class _LiquidGlassBackdrop extends StatelessWidget {
  const _LiquidGlassBackdrop();

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isDark = ThemeData.estimateBrightnessForColor(tokens.canvasBg) ==
        Brightness.dark;
    final accent = tokens.accent;
    final secondary = Color.lerp(
      accent,
      isDark ? Colors.white : Colors.black,
      0.25,
    )!;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: const Alignment(-0.75, -0.70),
          radius: 1.05,
          colors: <Color>[
            accent.withValues(alpha: isDark ? .09 : .055),
            Colors.transparent,
          ],
        ),
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(0.82, 0.78),
            radius: 0.95,
            colors: <Color>[
              secondary.withValues(alpha: isDark ? .07 : .045),
              Colors.transparent,
            ],
          ),
        ),
      ),
    );
  }
}
