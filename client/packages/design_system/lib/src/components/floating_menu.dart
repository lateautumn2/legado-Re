import 'dart:math' as math;

import 'package:design_system/src/components/app_choice_row.dart';
import 'package:design_system/src/components/hairline_divider.dart';
import 'package:design_system/src/theme/app_component_style.dart';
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

  final navigator = Navigator.of(context, rootNavigator: true);
  final overlayObject = navigator.context.findRenderObject();
  final captured = InheritedTheme.capture(from: context, to: navigator.context);
  final tokens = context.tokens;
  final finish = AppComponentStyle.of(context);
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
      final estimatedHeight =
          (items.length * (finish.rowHeight + finish.optionGap)).clamp(
            44.0,
            maxMenuHeight,
          );
      final bottomBound = mediaSize.height - safePadding.bottom - margin;
      final topBound = safePadding.top + margin;
      final spaceBelow = bottomBound - anchorRect.bottom - verticalGap;
      final spaceAbove = anchorRect.top - verticalGap - topBound;
      final showAbove = spaceBelow < estimatedHeight && spaceAbove > spaceBelow;

      final maxHorizontal = math.max(
        margin,
        mediaSize.width - effectiveMaxWidth - margin,
      );
      final rightPos = alignRight
          ? (mediaSize.width - anchorRect.right).clamp(margin, maxHorizontal)
          : null;
      final leftPos = alignRight
          ? null
          : anchorRect.left.clamp(margin, maxHorizontal);

      final maxTop = math.max(topBound, bottomBound - 48.0);
      final maxBottom = math.max(margin, mediaSize.height - topBound - 48.0);
      final topPos = showAbove
          ? null
          : (anchorRect.bottom + verticalGap).clamp(topBound, maxTop);
      final bottomPos = showAbove
          ? (mediaSize.height - anchorRect.top + verticalGap).clamp(
              margin,
              maxBottom,
            )
          : null;

      final scale = animation.drive(
        Tween<double>(
          begin: 0.96,
          end: 1.0,
        ).chain(CurveTween(curve: AppMotion.settle)),
      );
      final alignment = Alignment(alignRight ? 1 : -1, showAbove ? 1 : -1);
      return captured.wrap(
        Stack(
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
                            begin: Offset(0, showAbove ? .04 : -.04),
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
                        decoration: finish.decoration(
                          tokens,
                          AppSurfaceRole.menu,
                        ),
                        child: Material(
                          type: MaterialType.transparency,
                          borderRadius: finish.radius(
                            tokens,
                            AppSurfaceRole.menu,
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: finish.adorn(
                            tokens,
                            AppSurfaceRole.menu,
                            SingleChildScrollView(
                              padding: EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: finish.ruled ? 6 : 4,
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: List<Widget>.generate(items.length, (
                                  index,
                                ) {
                                  final item = items[index];
                                  return Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: <Widget>[
                                      if (index > 0 && finish.ruled)
                                        const HairlineDivider(
                                          indent: 12,
                                          endIndent: 12,
                                        ),
                                      AppChoiceRow(
                                        label: item.label,
                                        icon: item.icon,
                                        selected: item.selected,
                                        destructive: item.destructive,
                                        onTap: () => Navigator.of(
                                          dialogContext,
                                        ).pop(item.value),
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
            ),
          ],
        ),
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
