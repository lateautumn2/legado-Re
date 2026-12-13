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
        ? tokens.accent
        : tokens.inkPrimary;
    final duration = AppMotion.reduced(context) ? Duration.zero : AppMotion.tab;
    final marker = Icon(
      selected
          ? style.optionMarker
          : style.ruled
          ? Icons.check_box_outline_blank_rounded
          : Icons.circle_outlined,
      color: selected ? foreground : tokens.inkMuted,
      size: 17,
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
                  fontSize: 13.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  fontFamily: style.serif ? 'serif' : null,
                ),
              ),
              if (subtitle != null)
                Text(
                  subtitle!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: tokens.inkMuted),
                ),
            ],
          ),
        ),
        if (selected || trailing != null || multiSelect) ...[
          const SizedBox(width: 8),
          if (trailing != null) trailing!,
          if (trailing != null && (selected || multiSelect))
            const SizedBox(width: 8),
          if (selected || multiSelect) marker,
        ],
      ],
    );
    final shell = AnimatedContainer(
      duration: duration,
      constraints: BoxConstraints(minHeight: style.rowHeight),
      margin: EdgeInsets.symmetric(
        horizontal: style.optionGap,
        vertical: style.optionGap / 3,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: selected || !style.ruled
          ? style.decoration(
              tokens,
              AppSurfaceRole.row,
              selected: selected,
              elevated: false,
            )
          : null,
      child: style.adorn(tokens, AppSurfaceRole.row, content),
    );
    return Semantics(
      selected: multiSelect ? null : selected,
      checked: multiSelect ? selected : null,
      button: onTap != null,
      child: onTap == null
          ? shell
          : AppPressInkWell(
              onTap: onTap,
              borderRadius: style.radius(tokens, AppSurfaceRole.row),
              child: shell,
            ),
    );
  }
}
