import 'dart:async';

import 'package:core_domain/core_domain.dart';
import 'package:design_system/src/components/minimal_flat_tab.dart';
import 'package:design_system/src/theme/app_component_style.dart';
import 'package:design_system/src/theme/app_motion.dart';
import 'package:design_system/src/tokens/app_tokens.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

class CapsuleTabItem {
  const CapsuleTabItem({required this.label, this.count});

  final String label;
  final String? count;
}

/// Shared segmented capsule tab bar with a sliding pill indicator and
/// optional horizontal drag scrubbing across equal-width tabs.
class CapsuleTabBar extends StatefulWidget {
  const CapsuleTabBar({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onSelect,
    this.indicatorAlignKey,
    this.height = 40,
    this.padding = const EdgeInsets.all(3),
  });

  final List<CapsuleTabItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelect;
  final Key? indicatorAlignKey;
  final double height;
  final EdgeInsetsGeometry padding;

  @override
  State<CapsuleTabBar> createState() => _CapsuleTabBarState();
}

class _CapsuleTabBarState extends State<CapsuleTabBar> {
  bool _isDragging = false;
  double _dragPos = 0.0;
  int _lastHoveredIndex = 0;
  double _trackWidth = 0.0;

  int _clampedIndex(int index) {
    if (widget.items.isEmpty) return 0;
    return index.clamp(0, widget.items.length - 1);
  }

  double _rawPosForDx(double dx) {
    final count = widget.items.length;
    if (count <= 1 || _trackWidth <= 0) return 0.0;
    final effectiveDx =
        Directionality.of(context) == TextDirection.rtl ? _trackWidth - dx : dx;
    final slotWidth = _trackWidth / count;
    return ((effectiveDx / slotWidth) - 0.5).clamp(0.0, (count - 1).toDouble());
  }

  void _handleDragStart(DragStartDetails details) {
    if (widget.items.length <= 1 || _trackWidth <= 0) return;
    final nextPos = _rawPosForDx(details.localPosition.dx);
    final hovered = _clampedIndex(nextPos.round());
    setState(() {
      _isDragging = true;
      _dragPos = nextPos;
      _lastHoveredIndex = hovered;
    });
    if (hovered != widget.selectedIndex) {
      unawaited(HapticFeedback.selectionClick());
      widget.onSelect(hovered);
    }
  }

  void _handleDragUpdate(DragUpdateDetails details) {
    if (!_isDragging || widget.items.length <= 1 || _trackWidth <= 0) return;
    final nextPos = _rawPosForDx(details.localPosition.dx);
    final hovered = _clampedIndex(nextPos.round());
    setState(() {
      _dragPos = nextPos;
    });
    if (hovered != _lastHoveredIndex) {
      _lastHoveredIndex = hovered;
      if (hovered != widget.selectedIndex) {
        unawaited(HapticFeedback.selectionClick());
        widget.onSelect(hovered);
      }
    }
  }

  void _finishDrag([DragEndDetails? details]) {
    if (!_isDragging) return;
    final vx = details?.velocity.pixelsPerSecond.dx ?? 0.0;
    final flingOffset = vx.abs() > 260 ? (vx > 0 ? 0.35 : -0.35) : 0.0;
    final target = _clampedIndex((_dragPos + flingOffset).round());
    setState(() {
      _isDragging = false;
      _lastHoveredIndex = target;
    });
    if (target != widget.selectedIndex) {
      widget.onSelect(target);
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    if (items.isEmpty) return const SizedBox.shrink();
    final tokens = context.tokens;
    final finish = AppComponentStyle.of(context);
    final reduceMotion = AppMotion.reduced(context);
    final radius = finish.radius(tokens, AppSurfaceRole.pill);
    final count = items.length;
    final current = _clampedIndex(widget.selectedIndex);
    final activePos = _isDragging ? _dragPos : current.toDouble();
    final rawAlignX = count <= 1 ? -1.0 : 2 * activePos / (count - 1) - 1;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final alignX = rtl ? -rawAlignX : rawAlignX;

    final isLiquid = finish.style == AppStyle.liquidGlass;
    return Container(
      height: widget.height,
      padding: widget.padding,
      decoration: BoxDecoration(
        color: isLiquid
            ? tokens.cardSurfaceSubtle.withValues(alpha: .58)
            : tokens.cardSurfaceSubtle,
        borderRadius: radius,
        border: isLiquid
            ? Border.all(
                color: Colors.white.withValues(alpha: .16),
                width: .8,
              )
            : null,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          _trackWidth = constraints.maxWidth;
          final innerHeight = (widget.height - widget.padding.vertical)
              .clamp(28.0, 64.0);
          return GestureDetector(
            behavior: HitTestBehavior.translucent,
            onHorizontalDragStart: _handleDragStart,
            onHorizontalDragUpdate: _handleDragUpdate,
            onHorizontalDragEnd: _finishDrag,
            onHorizontalDragCancel: _finishDrag,
            child: Stack(
              children: <Widget>[
                Positioned.fill(
                  child: IgnorePointer(
                    child: AnimatedAlign(
                      key: widget.indicatorAlignKey,
                      duration: (_isDragging || reduceMotion)
                          ? Duration.zero
                          : AppMotion.tab,
                      curve: AppMotion.settle,
                      alignment: Alignment(alignX, 1.0),
                      child: FractionallySizedBox(
                        widthFactor: 1 / count,
                        heightFactor: 1,
                        child: DecoratedBox(
                          decoration: finish.tabDecoration(tokens),
                        ),
                      ),
                    ),
                  ),
                ),
                Row(
                  children: <Widget>[
                    for (var i = 0; i < count; i++)
                      Expanded(
                        child: MinimalFlatTab(
                          label: items[i].label,
                          count: items[i].count,
                          selected:
                              (_isDragging ? _lastHoveredIndex : current) == i,
                          suppressBackground: true,
                          height: innerHeight,
                          onTap: () => widget.onSelect(i),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Scrollable variable-width capsule tab bar with a sliding pill indicator.
class ScrollableCapsuleTabBar extends StatefulWidget {
  const ScrollableCapsuleTabBar({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onSelect,
    this.itemHorizontalPadding = 12,
    this.height = 40,
  });

  final List<CapsuleTabItem> items;
  final int? selectedIndex;
  final ValueChanged<int> onSelect;
  final double itemHorizontalPadding;
  final double height;

  @override
  State<ScrollableCapsuleTabBar> createState() =>
      _ScrollableCapsuleTabBarState();
}

class _ScrollableCapsuleTabBarState extends State<ScrollableCapsuleTabBar> {
  final GlobalKey _stackKey = GlobalKey();
  final List<GlobalKey> _itemKeys = <GlobalKey>[];
  Rect? _indicatorRect;

  @override
  void initState() {
    super.initState();
    _syncKeys();
    _scheduleMeasure();
  }

  @override
  void didUpdateWidget(covariant ScrollableCapsuleTabBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.items.length != widget.items.length) {
      _syncKeys();
    }
    if (oldWidget.selectedIndex != widget.selectedIndex ||
        oldWidget.items.length != widget.items.length) {
      _scheduleMeasure();
    }
  }

  void _syncKeys() {
    while (_itemKeys.length < widget.items.length) {
      _itemKeys.add(GlobalKey());
    }
    if (_itemKeys.length > widget.items.length) {
      _itemKeys.removeRange(widget.items.length, _itemKeys.length);
    }
  }

  void _scheduleMeasure() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final selected = widget.selectedIndex;
      if (selected == null || selected < 0 || selected >= _itemKeys.length) {
        if (_indicatorRect != null) {
          setState(() => _indicatorRect = null);
        }
        return;
      }
      final stackBox =
          _stackKey.currentContext?.findRenderObject() as RenderBox?;
      final itemBox =
          _itemKeys[selected].currentContext?.findRenderObject() as RenderBox?;
      if (stackBox == null ||
          itemBox == null ||
          !stackBox.attached ||
          !itemBox.attached) {
        return;
      }
      final topLeft = stackBox.globalToLocal(itemBox.localToGlobal(Offset.zero));
      final next = topLeft & itemBox.size;
      if (_indicatorRect != next) {
        setState(() => _indicatorRect = next);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    if (items.isEmpty) return const SizedBox.shrink();
    final tokens = context.tokens;
    final finish = AppComponentStyle.of(context);
    final reduceMotion = AppMotion.reduced(context);
    final radius = finish.radius(tokens, AppSurfaceRole.pill);
    final duration = reduceMotion ? Duration.zero : AppMotion.tab;
    final selected = widget.selectedIndex;
    final rect = _indicatorRect;

    final isLiquid = finish.style == AppStyle.liquidGlass;
    return Container(
      height: widget.height,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: isLiquid
            ? tokens.cardSurfaceSubtle.withValues(alpha: .58)
            : tokens.cardSurfaceSubtle,
        borderRadius: radius,
        border: isLiquid
            ? Border.all(
                color: Colors.white.withValues(alpha: .16),
                width: .8,
              )
            : null,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: constraints.maxWidth),
            child: Stack(
              key: _stackKey,
              children: <Widget>[
                if (selected != null && rect != null)
                  AnimatedPositioned(
                    duration: duration,
                    curve: AppMotion.settle,
                    left: rect.left,
                    top: rect.top,
                    width: rect.width,
                    height: rect.height,
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: finish.tabDecoration(tokens),
                      ),
                    ),
                  ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: <Widget>[
                    for (var i = 0; i < items.length; i++)
                      KeyedSubtree(
                        key: _itemKeys[i],
                        child: MinimalFlatTab(
                          label: items[i].label,
                          count: items[i].count,
                          selected: selected == i,
                          suppressBackground: selected != null && rect != null,
                          padding: EdgeInsets.symmetric(
                            horizontal: widget.itemHorizontalPadding,
                          ),
                          height: widget.height - 6,
                          onTap: () => widget.onSelect(i),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Material [TabBar] styled as a sliding capsule track synced with [TabBarView].
class CapsuleMaterialTabBar extends StatelessWidget {
  const CapsuleMaterialTabBar({
    super.key,
    required this.labels,
    this.controller,
    this.isScrollable = false,
  });

  final List<String> labels;
  final TabController? controller;
  final bool isScrollable;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final finish = AppComponentStyle.of(context);
    final radius = finish.radius(tokens, AppSurfaceRole.pill);
    final isLiquid = finish.style == AppStyle.liquidGlass;
    return Container(
      height: 40,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: isLiquid
            ? tokens.cardSurfaceSubtle.withValues(alpha: .58)
            : tokens.cardSurfaceSubtle,
        borderRadius: radius,
        border: isLiquid
            ? Border.all(
                color: Colors.white.withValues(alpha: .16),
                width: .8,
              )
            : null,
      ),
      child: TabBar(
        controller: controller,
        isScrollable: isScrollable,
        tabAlignment: isScrollable ? TabAlignment.start : TabAlignment.fill,
        dividerColor: Colors.transparent,
        dividerHeight: 0,
        indicatorSize: TabBarIndicatorSize.tab,
        indicator: finish.tabDecoration(tokens),
        splashBorderRadius: radius,
        splashFactory: NoSplash.splashFactory,
        overlayColor: const WidgetStatePropertyAll<Color?>(Colors.transparent),
        labelColor: finish.selectionInk(tokens),
        unselectedLabelColor: tokens.inkMuted,
        labelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        unselectedLabelStyle: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w500,
        ),
        labelPadding: EdgeInsets.symmetric(horizontal: isScrollable ? 14 : 6),
        tabs: [
          for (final label in labels) Tab(height: 34, text: label),
        ],
      ),
    );
  }
}
