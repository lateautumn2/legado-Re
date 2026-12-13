import 'package:design_system/src/components/hairline_divider.dart';
import 'package:design_system/src/theme/app_component_style.dart';
import 'package:design_system/src/theme/app_motion.dart';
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

/// A single moving selection surface, not two fading highlights. Implicit
/// alignment tweens retarget from the current position on a second tap.
class _NavigationLane extends StatelessWidget {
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
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final tokens = context.tokens;
    final duration = AppMotion.reduced(context) ? Duration.zero : AppMotion.tab;
    final finish = AppComponentStyle.of(context);
    final radius = finish.radius(tokens, AppSurfaceRole.pill);
    final alignment = items.length == 1
        ? 0.0
        : 2 * currentIndex / (items.length - 1) - 1;
    return Stack(
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedAlign(
              duration: duration,
              curve: AppMotion.settle,
              alignment: vertical
                  ? Alignment(0, alignment)
                  : AlignmentDirectional(alignment, 0),
              child: FractionallySizedBox(
                widthFactor: vertical ? 1 : 1 / items.length,
                heightFactor: vertical ? 1 / items.length : 1,
                child: Align(
                  alignment: Alignment.topCenter,
                  child: Padding(
                    padding: EdgeInsets.only(
                      top: finish.underlinedTabs
                          ? 0
                          : vertical
                          ? 10
                          : 3,
                    ),
                    child: Container(
                      key: const ValueKey('nav-indicator'),
                      width: finish.underlinedTabs ? 24 : 50,
                      height: finish.underlinedTabs ? 2 : 28,
                      decoration: finish.underlinedTabs
                          ? BoxDecoration(
                              color: tokens.accent,
                              borderRadius: BorderRadius.circular(2),
                            )
                          : finish.tabDecoration(tokens),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        Flex(
          direction: vertical ? Axis.vertical : Axis.horizontal,
          mainAxisSize: vertical ? MainAxisSize.min : MainAxisSize.max,
          children: List.generate(items.length, (index) {
            final item = items[index];
            final selected = currentIndex == index;
            final color = selected ? tokens.accent : tokens.inkMuted;
            final button = Semantics(
              selected: selected,
              button: true,
              child: AppPressInkWell(
                onTap: () => onSelect(index),
                borderRadius: radius,
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: 2,
                    vertical: vertical ? 14 : 7,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AnimatedScale(
                        duration: duration,
                        curve: Curves.easeOutBack,
                        scale: selected ? 1.12 : 1,
                        child: Icon(
                          selected ? item.selectedIcon : item.icon,
                          size: 20,
                          color: selected && !finish.underlinedTabs
                              ? finish.selectionInk(tokens)
                              : color,
                        ),
                      ),
                      SizedBox(height: vertical ? 6 : 5),
                      Text(
                        item.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: color,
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
            return vertical
                ? SizedBox(width: double.infinity, child: button)
                : Expanded(child: button);
          }),
        ),
      ],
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
  });

  final List<AdaptiveNavItem> items;
  final int currentIndex;
  final ValueChanged<int> onSelect;
  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;

    final finish = AppComponentStyle.of(context);
    return Container(
      margin: embedded
          ? EdgeInsets.zero
          : const EdgeInsets.fromLTRB(22, 0, 22, 14),
      decoration: finish.decoration(tokens, AppSurfaceRole.nav),
      child: finish.adorn(
        tokens,
        AppSurfaceRole.nav,
        Padding(
          padding: EdgeInsets.symmetric(
            horizontal: embedded ? 4 : 6,
            vertical: 6,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: embedded ? double.infinity : items.length * 84.0,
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
        ),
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
    return Container(
      width: 78,
      margin: const EdgeInsets.fromLTRB(16, 16, 8, 16),
      decoration: finish.decoration(tokens, AppSurfaceRole.nav),
      child: finish.adorn(
        tokens,
        AppSurfaceRole.nav,
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
          child: Material(
            type: MaterialType.transparency,
            child: Column(
              children: <Widget>[
                Container(
                  width: 38,
                  height: 38,
                  decoration: finish.tabDecoration(tokens),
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
                      borderRadius: finish.radius(tokens, AppSurfaceRole.pill),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        decoration: finish.decoration(
                          tokens,
                          AppSurfaceRole.pill,
                          elevated: false,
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
                  const HairlineDivider(indent: 8, endIndent: 8),
                  const SizedBox(height: 10),
                  footer!,
                ],
              ],
            ),
          ),
        ),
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
