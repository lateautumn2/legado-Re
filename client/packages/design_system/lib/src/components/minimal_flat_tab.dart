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
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String? count;
  final EdgeInsetsGeometry padding;
  final bool showIndicator;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final finish = AppComponentStyle.of(context);
    final duration = AppMotion.reduced(context) ? Duration.zero : AppMotion.tab;
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: Colors.transparent,
        child: AppPressInkWell(
          onTap: onTap,
          splashColor: tokens.accentSoft,
          highlightColor: tokens.accentSoft.withValues(alpha: 0.45),
          child: SizedBox(
            height: 48,
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (!finish.underlinedTabs)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: AnimatedOpacity(
                        duration: duration,
                        opacity: selected ? 1 : 0,
                        child: Container(
                          margin: const EdgeInsets.symmetric(
                            vertical: 6,
                            horizontal: 2,
                          ),
                          decoration: finish.tabDecoration(tokens),
                        ),
                      ),
                    ),
                  ),
                Padding(
                  padding: padding.add(const EdgeInsets.only(bottom: 2)),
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
                              color: selected
                                  ? finish.underlinedTabs
                                        ? tokens.accent
                                        : finish.selectionInk(tokens)
                                  : tokens.inkMuted,
                              fontSize: 14,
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
                                color: selected
                                    ? finish.underlinedTabs
                                          ? tokens.accent
                                          : finish.selectionInk(tokens)
                                    : tokens.inkMuted,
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
                if (showIndicator && finish.underlinedTabs)
                  Positioned(
                    bottom: 0,
                    child: AnimatedContainer(
                      duration: duration,
                      width: selected ? 40 : 0,
                      height: 2.5,
                      decoration: BoxDecoration(
                        color: tokens.accent,
                        borderRadius: finish.radius(
                          tokens,
                          AppSurfaceRole.pill,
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
