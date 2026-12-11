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
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          splashColor: tokens.accentSoft,
          highlightColor: tokens.accentSoft.withValues(alpha: 0.45),
          child: SizedBox(
            height: 44,
            child: Stack(
              alignment: Alignment.center,
              children: [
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
                                  ? tokens.inkPrimary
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
                                    ? tokens.accent
                                    : tokens.inkMuted.withValues(alpha: 0.80),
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
                if (selected && showIndicator)
                  Positioned(
                    bottom: 0,
                    child: Container(
                      width: 26,
                      height: 2.5,
                      decoration: BoxDecoration(
                        color: tokens.accent,
                        borderRadius: BorderRadius.circular(99),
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
