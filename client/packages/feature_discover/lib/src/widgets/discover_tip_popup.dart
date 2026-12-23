import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';

class DiscoverTipPopup extends StatefulWidget {
  const DiscoverTipPopup({
    super.key,
    required this.message,
    this.isError = false,
    required this.onDismiss,
  });

  final String message;
  final bool isError;
  final VoidCallback onDismiss;

  @override
  State<DiscoverTipPopup> createState() => _DiscoverTipPopupState();
}

class _DiscoverTipPopupState extends State<DiscoverTipPopup>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _opacity;
  late final Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: AppMotion.dialog,
    );
    final curved = CurvedAnimation(
      parent: _controller,
      curve: AppMotion.settle,
    );
    _opacity = curved;
    _slide = Tween<Offset>(
      begin: const Offset(0, -0.14),
      end: Offset.zero,
    ).animate(curved);
    _controller.forward();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppMotion.reduced(context) && _controller.isAnimating) {
      _controller.value = 1.0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final finish = AppComponentStyle.of(context);
    final errorColor = Theme.of(context).colorScheme.error;
    final toneColor = widget.isError ? errorColor : tokens.accent;
    final badgeBg = widget.isError
        ? errorColor.withValues(alpha: 0.14)
        : tokens.accentSoft;
    final radius = finish.radius(tokens, AppSurfaceRole.menu);
    final topOffset = MediaQuery.paddingOf(context).top + 16;

    return Positioned(
      top: topOffset,
      left: 20,
      right: 20,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440, maxHeight: 220),
          child: FadeTransition(
            opacity: _opacity,
            child: SlideTransition(
              position: _slide,
              child: DecoratedBox(
                key: const Key('discover-tip-popup'),
                decoration: finish.decoration(
                  tokens,
                  AppSurfaceRole.menu,
                  elevated: true,
                ),
                child: Material(
                  type: MaterialType.transparency,
                  shape: RoundedRectangleBorder(borderRadius: radius),
                  clipBehavior: Clip.antiAlias,
                  child: finish.adorn(
                    tokens,
                    AppSurfaceRole.menu,
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Container(
                            width: 28,
                            height: 28,
                            margin: const EdgeInsets.only(top: 1),
                            decoration: BoxDecoration(
                              color: badgeBg,
                              borderRadius: BorderRadius.circular(9),
                            ),
                            child: Icon(
                              widget.isError
                                  ? Icons.error_outline_rounded
                                  : Icons.tips_and_updates_outlined,
                              size: 16,
                              color: toneColor,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Flexible(
                            fit: FlexFit.loose,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  widget.isError ? '操作失败' : '操作提示',
                                  style: Theme.of(context)
                                      .textTheme
                                      .labelMedium
                                      ?.copyWith(
                                        color: toneColor,
                                        fontWeight: FontWeight.w600,
                                      ),
                                ),
                                const SizedBox(height: 2),
                                Flexible(
                                  fit: FlexFit.loose,
                                  child: SingleChildScrollView(
                                    child: Text(
                                      widget.message,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(
                                            color: tokens.inkPrimary,
                                            height: 1.4,
                                          ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 4),
                          IconButton(
                            onPressed: widget.onDismiss,
                            tooltip: '关闭提示',
                            visualDensity: VisualDensity.compact,
                            icon: Icon(
                              Icons.close_rounded,
                              size: 16,
                              color: tokens.inkMuted,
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
    );
  }
}
