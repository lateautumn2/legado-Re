import 'package:design_system/src/theme/app_component_style.dart';
import 'package:design_system/src/theme/app_motion.dart';
import 'package:design_system/src/tokens/app_tokens.dart';
import 'package:material_ui/material_ui.dart';

class MinimalFlatTab extends StatelessWidget {
  const MinimalFlatTab({
    required this.label,
    super.key,
    this.count,
    this.padding = EdgeInsets.zero,
    this.showIndicator = false,
    this.suppressBackground = false,
    this.height = 42,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String? count;
  final EdgeInsetsGeometry padding;
  final bool showIndicator;
  final bool suppressBackground;
  final double height;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final finish = AppComponentStyle.of(context);
    final duration = AppMotion.reduced(context) ? Duration.zero : AppMotion.tab;
    final radius = finish.radius(tokens, AppSurfaceRole.pill);
    final activeColor = finish.selectionInk(tokens);
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: Colors.transparent,
        child: AppPressInkWell(
          onTap: onTap,
          borderRadius: radius,
          splashColor: Colors.transparent,
          highlightColor: Colors.transparent,
          hoverColor: Colors.transparent,
          child: SizedBox(
            height: height,
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (!suppressBackground)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: AnimatedOpacity(
                        duration: duration,
                        curve: AppMotion.settle,
                        opacity: selected ? 1 : 0,
                        child: Container(
                          margin: const EdgeInsets.symmetric(
                            vertical: 4,
                            horizontal: 2,
                          ),
                          decoration: finish.tabDecoration(tokens),
                        ),
                      ),
                    ),
                  ),
                Padding(
                  padding: padding,
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: <Widget>[
                          Text(
                            label,
                            maxLines: 1,
                            softWrap: false,
                            style: TextStyle(
                              color: selected ? activeColor : tokens.inkMuted,
                              fontSize: 13.5,
                              fontWeight: selected
                                  ? FontWeight.w600
                                  : FontWeight.w500,
                            ),
                          ),
                          if (count != null) ...[
                            const SizedBox(width: 4),
                            Text(
                              count!,
                              maxLines: 1,
                              softWrap: false,
                              style: TextStyle(
                                color: selected ? activeColor : tokens.inkMuted,
                                fontSize: 11,
                                fontWeight: selected
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                                fontFeatures: const <FontFeature>[
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ],
                        ],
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
  }
}
