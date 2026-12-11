import 'package:design_system/src/components/hairline_divider.dart';
import 'package:design_system/src/tokens/app_tokens.dart';
import 'package:material_ui/material_ui.dart';

class AdaptiveNavItem {
  const AdaptiveNavItem({
    required this.label,
    required this.icon,
    required this.selectedIcon,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

List<BoxShadow> _floatingDockShadows(AppTokens tokens) {
  return <BoxShadow>[
    BoxShadow(
      color: tokens.shadowColor,
      blurRadius: 28,
      spreadRadius: -4,
      offset: const Offset(0, 12),
    ),
    BoxShadow(
      color: tokens.shadowColor.withValues(alpha: tokens.shadowColor.a * 0.6),
      blurRadius: 6,
      offset: const Offset(0, 2),
    ),
  ];
}

class FloatingBottomDock extends StatelessWidget {
  const FloatingBottomDock({
    super.key,
    required this.items,
    required this.currentIndex,
    required this.onSelect,
    this.embedded = false,
  });

  final List<AdaptiveNavItem> items;
  final int currentIndex;
  final ValueChanged<int> onSelect;
  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;

    return Container(
      margin: embedded
          ? EdgeInsets.zero
          : const EdgeInsets.fromLTRB(22, 0, 22, 14),
      padding: EdgeInsets.symmetric(horizontal: embedded ? 4 : 6, vertical: 6),
      decoration: BoxDecoration(
        color: tokens.cardSurface,
        borderRadius: BorderRadius.circular(tokens.radiusDock),
        border: Border.all(
          color: tokens.hairlineBorder,
          width: tokens.hairlineWidth,
        ),
        boxShadow: _floatingDockShadows(tokens),
      ),
      child: Row(
        mainAxisSize: embedded ? MainAxisSize.max : MainAxisSize.min,
        children: List<Widget>.generate(items.length, (index) {
          final item = items[index];
          final selected = index == currentIndex;
          final fgColor = selected ? tokens.accent : tokens.inkMuted;

          final button = InkWell(
            onTap: () => onSelect(index),
            borderRadius: BorderRadius.circular(tokens.radiusDock - 6),
            child: AnimatedContainer(
              duration:
                  (MediaQuery.disableAnimationsOf(context) ||
                      MediaQuery.reduceMotionOf(context))
                  ? Duration.zero
                  : const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              padding: EdgeInsets.symmetric(
                horizontal: embedded ? 4 : 14,
                vertical: 6,
              ),
              decoration: BoxDecoration(
                color: selected ? tokens.accentSoft : Colors.transparent,
                borderRadius: BorderRadius.circular(tokens.radiusDock - 6),
                border: Border.all(
                  color: selected
                      ? tokens.accent.withValues(alpha: 0.25)
                      : Colors.transparent,
                  width: tokens.hairlineWidth,
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(
                    selected ? item.selectedIcon : item.icon,
                    size: 20,
                    color: fgColor,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    item.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: fgColor,
                      fontSize: 10.5,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          );

          return embedded ? Expanded(child: button) : Flexible(child: button);
        }),
      ),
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

    return Tooltip(
      message: tooltip,
      child: Container(
        width: 54,
        height: 54,
        decoration: BoxDecoration(
          color: tokens.cardSurface,
          shape: BoxShape.circle,
          border: Border.all(
            color: tokens.hairlineBorder,
            width: tokens.hairlineWidth,
          ),
          boxShadow: _floatingDockShadows(tokens),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            customBorder: const CircleBorder(),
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

    return Container(
      width: 78,
      margin: const EdgeInsets.fromLTRB(16, 16, 8, 16),
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
      decoration: BoxDecoration(
        color: tokens.cardSurface,
        borderRadius: BorderRadius.circular(tokens.radiusCard + 4),
        border: Border.all(
          color: tokens.hairlineBorder,
          width: tokens.hairlineWidth,
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: tokens.shadowColor,
            blurRadius: 24,
            spreadRadius: -4,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        children: <Widget>[
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: tokens.accentSoft,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: tokens.accent.withValues(alpha: 0.3),
                width: tokens.hairlineWidth,
              ),
            ),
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
              child: InkWell(
                onTap: onSearchTap,
                onLongPress: onSearchLongPress,
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    color: tokens.cardSurfaceSubtle,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: tokens.hairlineBorder,
                      width: tokens.hairlineWidth,
                    ),
                  ),
                  child: Icon(
                    Icons.search_rounded,
                    size: 19,
                    color: tokens.inkPrimary,
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 16),
          Expanded(
            child: Column(
              children: List<Widget>.generate(items.length, (index) {
                final item = items[index];
                final selected = index == currentIndex;
                final fgColor = selected ? tokens.accent : tokens.inkMuted;

                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: InkWell(
                    onTap: () => onSelect(index),
                    borderRadius: BorderRadius.circular(14),
                    child: AnimatedContainer(
                      duration:
                          (MediaQuery.disableAnimationsOf(context) ||
                              MediaQuery.reduceMotionOf(context))
                          ? Duration.zero
                          : const Duration(milliseconds: 180),
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(
                        color: selected
                            ? tokens.accentSoft
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: selected
                              ? tokens.accent.withValues(alpha: 0.25)
                              : Colors.transparent,
                          width: tokens.hairlineWidth,
                        ),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Icon(
                            selected ? item.selectedIcon : item.icon,
                            size: 20,
                            color: fgColor,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            item.label,
                            style: TextStyle(
                              color: fgColor,
                              fontSize: 11,
                              fontWeight: selected
                                  ? FontWeight.w600
                                  : FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }),
            ),
          ),
          if (footer != null) ...<Widget>[
            const HairlineDivider(indent: 8, endIndent: 8),
            const SizedBox(height: 10),
            footer!,
          ],
        ],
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
      duration: const Duration(milliseconds: 210),
    );
    _progress = _controller.drive(CurveTween(curve: Curves.easeOutCubic));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion =
        (MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.reduceMotionOf(context));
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
    final slide = Tween<Offset>(
      begin: Offset(_forward != rtl ? 0.026 : -0.026, 0),
      end: Offset.zero,
    ).animate(_progress);
    // A branch stays mounted to retain its navigator, but only the selected
    // branch may paint. Exposed space shows the canvas, never the old text.
    return ColoredBox(
      color: context.tokens.canvasBg,
      child: Stack(
        clipBehavior: Clip.hardEdge,
        fit: StackFit.expand,
        children: [
          for (var index = 0; index < widget.branches.length; index++)
            _branch(index, slide),
        ],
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
                child: widget.branches[index],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class AdaptiveShell extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final tokens = context.tokens;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= wideBreakpoint;
        if (isWide) {
          return Scaffold(
            backgroundColor: tokens.canvasBg,
            body: SafeArea(
              child: Row(
                children: <Widget>[
                  FloatingSideRail(
                    items: items,
                    currentIndex: currentIndex,
                    onSelect: onSelect,
                    onSearchTap: onSearchTap,
                    onSearchLongPress: onSearchLongPress,
                    searchTooltip: searchTooltip,
                    footer: railFooter,
                  ),
                  Expanded(child: body),
                ],
              ),
            ),
          );
        }

        return Scaffold(
          backgroundColor: tokens.canvasBg,
          extendBody: true,
          body: SafeArea(bottom: false, child: body),
          bottomNavigationBar: SafeArea(
            top: false,
            child: onSearchTap == null
                ? Align(
                    alignment: Alignment.bottomCenter,
                    heightFactor: 1.0,
                    child: FloatingBottomDock(
                      items: items,
                      currentIndex: currentIndex,
                      onSelect: onSelect,
                    ),
                  )
                : Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: FloatingBottomDock(
                            items: items,
                            currentIndex: currentIndex,
                            onSelect: onSelect,
                            embedded: true,
                          ),
                        ),
                        const SizedBox(width: 10),
                        _FloatingSearchOrb(
                          onTap: onSearchTap!,
                          onLongPress: onSearchLongPress,
                          tooltip: searchTooltip,
                        ),
                      ],
                    ),
                  ),
          ),
        );
      },
    );
  }
}
