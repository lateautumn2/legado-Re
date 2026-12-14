import 'package:design_system/src/theme/app_component_style.dart';
import 'package:design_system/src/theme/app_motion.dart';
import 'package:design_system/src/tokens/app_tokens.dart';
import 'package:material_ui/material_ui.dart';

class MinimalPill extends StatelessWidget {
  const MinimalPill({
    super.key,
    required this.label,
    this.icon,
    this.selected = false,
    this.onTap,
    this.padding = const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
  });

  final String label;
  final IconData? icon;
  final bool selected;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final finish = AppComponentStyle.of(context);

    final textColor = selected
        ? finish.selectionInk(tokens)
        : tokens.inkSecondary;

    final inner = Padding(
      padding: padding,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (icon != null || (selected && onTap != null)) ...<Widget>[
            Icon(icon ?? finish.optionMarker, size: 15, color: textColor),
            const SizedBox(width: 6),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: textColor,
                fontSize: 12.5,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                letterSpacing: 0.1,
              ),
            ),
          ),
        ],
      ),
    );

    final radius = finish.radius(tokens, AppSurfaceRole.pill);
    return AnimatedContainer(
      duration: AppMotion.reduced(context) ? Duration.zero : AppMotion.tab,
      curve: AppMotion.settle,
      decoration: finish.decoration(
        tokens,
        AppSurfaceRole.pill,
        selected: selected,
        elevated: false,
      ),
      child: onTap == null
          ? finish.adorn(tokens, AppSurfaceRole.pill, inner)
          : Material(
              color: Colors.transparent,
              child: AppPressInkWell(
                onTap: onTap,
                borderRadius: radius,
                child: finish.adorn(tokens, AppSurfaceRole.pill, inner),
              ),
            ),
    );
  }
}
