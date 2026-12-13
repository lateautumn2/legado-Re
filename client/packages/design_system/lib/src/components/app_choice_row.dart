import 'package:core_domain/core_domain.dart';
import 'package:design_system/src/theme/app_component_style.dart';
import 'package:design_system/src/theme/app_motion.dart';
import 'package:design_system/src/tokens/app_tokens.dart';
import 'package:material_ui/material_ui.dart';

/// Shared row/selection treatment for popovers, bottom sheets and previews.
class AppChoiceRow extends StatelessWidget {
  const AppChoiceRow({
    super.key,
    required this.label,
    this.icon,
    this.subtitle,
    this.multiSelect = false,
    this.selected = false,
    this.destructive = false,
    this.onTap,
    this.leading,
    this.trailing,
  });

  final String label;
  final IconData? icon;
  final String? subtitle;
  final bool multiSelect;
  final bool selected;
  final bool destructive;
  final VoidCallback? onTap;
  final Widget? leading;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final style = AppComponentStyle.of(context);
    final foreground = destructive
        ? Theme.of(context).colorScheme.error
        : selected
        ? style.selectionInk(tokens)
        : tokens.inkPrimary;
    final duration = AppMotion.reduced(context) ? Duration.zero : AppMotion.tab;
    final square =
        style.style == AppStyle.material || style.style == AppStyle.geometric;
    final marker = Icon(
      selected
          ? multiSelect && square
                ? Icons.check_box_rounded
                : style.optionMarker
          : style.serif
          ? Icons.bookmark_border_rounded
          : square
          ? Icons.check_box_outline_blank_rounded
          : Icons.circle_outlined,
      color: selected ? foreground : tokens.inkMuted,
      size: 20,
    );
    final content = Row(
      children: [
        if (leading != null) ...[leading!, const SizedBox(width: 8)],
        if (icon != null) ...[
          Icon(icon, size: 18, color: foreground),
          const SizedBox(width: 9),
        ],
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: foreground,
                  fontSize: 15,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  fontFamily: style.serif ? 'serif' : null,
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 3),
                Text(
                  subtitle!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: selected ? tokens.inkSecondary : tokens.inkMuted,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (selected || trailing != null || multiSelect) ...[
          const SizedBox(width: 8),
          if (trailing != null)
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 92),
              child: trailing!,
            ),
          if (trailing != null && (selected || multiSelect))
            const SizedBox(width: 8),
          if (selected || multiSelect) marker,
        ],
      ],
    );
    final shell = AnimatedContainer(
      duration: duration,
      constraints: BoxConstraints(minHeight: style.rowHeight),
      margin: EdgeInsets.symmetric(vertical: style.optionGap / 2),
      padding: EdgeInsets.symmetric(horizontal: style.rowGutter, vertical: 8),
      decoration: selected || style.separateRows
          ? style.decoration(
              tokens,
              AppSurfaceRole.row,
              selected: selected,
              elevated: false,
            )
          : null,
      child: content,
    );
    final rail = selected && style.style == AppStyle.geometric;
    final row = rail
        ? Stack(
            children: [
              shell,
              PositionedDirectional(
                start: 0,
                top: style.optionGap / 2,
                bottom: style.optionGap / 2,
                width: 3,
                child: ColoredBox(color: tokens.accent),
              ),
            ],
          )
        : shell;
    return Semantics(
      selected: multiSelect ? null : selected,
      checked: multiSelect ? selected : null,
      button: onTap != null,
      child: onTap == null
          ? row
          : AppPressInkWell(
              onTap: onTap,
              borderRadius: style.radius(tokens, AppSurfaceRole.row),
              child: row,
            ),
    );
  }
}
