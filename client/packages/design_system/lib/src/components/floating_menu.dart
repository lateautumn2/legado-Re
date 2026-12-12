import 'package:design_system/src/components/hairline_divider.dart';
import 'package:design_system/src/theme/app_motion.dart';
import 'package:design_system/src/tokens/app_tokens.dart';
import 'package:material_ui/material_ui.dart';

class FloatingMenuItem<T> {
  const FloatingMenuItem({
    required this.value,
    required this.label,
    this.icon,
    this.selected = false,
    this.destructive = false,
  });

  final T value;
  final String label;
  final IconData? icon;
  final bool selected;
  final bool destructive;
}

Future<T?> showFloatingMenu<T>({
  required BuildContext context,
  required GlobalKey anchorKey,
  required List<FloatingMenuItem<T>> items,
  double minWidth = 160,
  double maxWidth = 220,
}) {
  if (items.isEmpty) {
    return Future<T?>.value();
  }
  final anchorContext = anchorKey.currentContext;
  final anchorObject = anchorContext?.findRenderObject();
  if (anchorObject is! RenderBox || !anchorObject.hasSize) {
    return Future<T?>.value();
  }

  final overlayObject = Navigator.of(
    context,
    rootNavigator: true,
  ).context.findRenderObject();
  final ancestor = overlayObject is RenderBox ? overlayObject : null;
  final origin = anchorObject.localToGlobal(Offset.zero, ancestor: ancestor);
  final anchorRect = origin & anchorObject.size;

  final reduceMotion = AppMotion.reduced(context);
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: '关闭菜单',
    barrierColor: Colors.black.withValues(alpha: 0.08),
    transitionDuration: reduceMotion ? Duration.zero : AppMotion.menu,
    pageBuilder: (dialogContext, animation, secondaryAnimation) {
      final tokens = dialogContext.tokens;
      final mediaSize = MediaQuery.sizeOf(dialogContext);
      final safePadding = MediaQuery.paddingOf(dialogContext);
      const margin = 12.0;
      const verticalGap = 6.0;

      final availableWidth = (mediaSize.width - margin * 2).clamp(
        120.0,
        double.infinity,
      );
      final effectiveMaxWidth = maxWidth.clamp(120.0, availableWidth);
      final effectiveMinWidth = minWidth.clamp(100.0, effectiveMaxWidth);
      final maxMenuHeight = mediaSize.height * 0.48;

      final alignRight = anchorRect.center.dx >= mediaSize.width * 0.5;
      final estimatedHeight = (items.length * 44.0).clamp(44.0, maxMenuHeight);
      final bottomBound = mediaSize.height - safePadding.bottom - margin;
      final topBound = safePadding.top + margin;
      final spaceBelow = bottomBound - anchorRect.bottom - verticalGap;
      final spaceAbove = anchorRect.top - verticalGap - topBound;
      final showAbove = spaceBelow < estimatedHeight && spaceAbove > spaceBelow;

      final rightPos = alignRight
          ? (mediaSize.width - anchorRect.right).clamp(
              margin,
              mediaSize.width - effectiveMinWidth - margin,
            )
          : null;
      final leftPos = alignRight
          ? null
          : anchorRect.left.clamp(
              margin,
              mediaSize.width - effectiveMinWidth - margin,
            );

      final topPos = showAbove
          ? null
          : (anchorRect.bottom + verticalGap).clamp(
              topBound,
              bottomBound - 48.0,
            );
      final bottomPos = showAbove
          ? (mediaSize.height - anchorRect.top + verticalGap).clamp(
              margin,
              mediaSize.height - topBound - 48.0,
            )
          : null;

      final scale = animation.drive(
        Tween<double>(
          begin: 0.96,
          end: 1.0,
        ).chain(CurveTween(curve: AppMotion.settle)),
      );
      final alignment = Alignment(alignRight ? 1 : -1, showAbove ? 1 : -1);
      return Stack(
        children: <Widget>[
          Positioned(
            left: leftPos,
            right: rightPos,
            top: topPos,
            bottom: bottomPos,
            child: SafeArea(
              top: false,
              bottom: false,
              child: SlideTransition(
                position:
                    Tween<Offset>(
                          begin: Offset(0, showAbove ? .055 : -.055),
                          end: Offset.zero,
                        )
                        .chain(CurveTween(curve: AppMotion.settle))
                        .animate(
                          reduceMotion ? kAlwaysCompleteAnimation : animation,
                        ),
                child: ScaleTransition(
                  scale: reduceMotion
                      ? const AlwaysStoppedAnimation(1.0)
                      : scale,
                  alignment: alignment,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minWidth: effectiveMinWidth,
                      maxWidth: effectiveMaxWidth,
                      maxHeight: maxMenuHeight,
                    ),
                    child: Container(
                      decoration: BoxDecoration(
                        color: tokens.cardSurface,
                        gradient: tokens.surfaceGradient,
                        borderRadius: BorderRadius.circular(tokens.radiusCard),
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
                      child: Material(
                        type: MaterialType.transparency,
                        borderRadius: BorderRadius.circular(16),
                        clipBehavior: Clip.antiAlias,
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: List<Widget>.generate(items.length, (
                              index,
                            ) {
                              final item = items[index];
                              final fgColor = item.destructive
                                  ? Theme.of(dialogContext).colorScheme.error
                                  : (item.selected
                                        ? tokens.accent
                                        : tokens.inkPrimary);
                              return Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: <Widget>[
                                  if (index > 0)
                                    const HairlineDivider(
                                      indent: 14,
                                      endIndent: 14,
                                    ),
                                  InkWell(
                                    onTap: () => Navigator.of(
                                      dialogContext,
                                    ).pop(item.value),
                                    splashColor: tokens.accentSoft,
                                    highlightColor: tokens.accentSoft
                                        .withValues(alpha: 0.4),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 11,
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: <Widget>[
                                          if (item.icon != null) ...<Widget>[
                                            Icon(
                                              item.icon,
                                              size: 18,
                                              color: item.destructive
                                                  ? fgColor
                                                  : (item.selected
                                                        ? tokens.accent
                                                        : tokens.inkSecondary),
                                            ),
                                            const SizedBox(width: 10),
                                          ],
                                          Expanded(
                                            child: Text(
                                              item.label,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                color: fgColor,
                                                fontSize: 13.5,
                                                fontWeight: item.selected
                                                    ? FontWeight.w600
                                                    : FontWeight.w500,
                                              ),
                                            ),
                                          ),
                                          if (item.selected) ...<Widget>[
                                            const SizedBox(width: 8),
                                            Icon(
                                              Icons.check_rounded,
                                              size: 16,
                                              color: tokens.accent,
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              );
                            }),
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
    },
    transitionBuilder: (context, animation, secondaryAnimation, child) =>
        reduceMotion
        ? child
        : FadeTransition(
            opacity: animation.drive(CurveTween(curve: AppMotion.settle)),
            child: child,
          ),
  );
}
