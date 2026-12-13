import 'package:design_system/src/theme/app_component_style.dart';
import 'package:design_system/src/theme/app_motion.dart';
import 'package:design_system/src/tokens/app_tokens.dart';
import 'package:material_ui/material_ui.dart';

class MinimalSettingRow extends StatelessWidget {
  const MinimalSettingRow({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    this.trailing,
    this.onTap,
  });

  final String title;
  final String? subtitle;
  final IconData? icon;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;

    final finish = AppComponentStyle.of(context);
    final row = Container(
      constraints: BoxConstraints(minHeight: finish.rowHeight),
      padding: EdgeInsets.symmetric(vertical: 7, horizontal: finish.rowGutter),
      decoration: finish.separateRows
          ? finish.decoration(tokens, AppSurfaceRole.row, elevated: false)
          : null,
      child: Row(
        children: <Widget>[
          if (icon != null) ...<Widget>[
            Container(
              width: 32,
              height: 32,
              decoration: finish.containedIcons
                  ? finish.decoration(
                      tokens,
                      AppSurfaceRole.pill,
                      elevated: false,
                    )
                  : null,
              child: Icon(
                icon,
                size: finish.containedIcons ? 17 : 20,
                color: tokens.accent,
              ),
            ),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  title,
                  style: TextStyle(
                    color: tokens.inkPrimary,
                    fontSize: 15,
                    fontFamily: finish.serif ? 'serif' : null,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                if (subtitle != null && subtitle!.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    style: TextStyle(color: tokens.inkMuted, fontSize: 12),
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null) ...<Widget>[
            const SizedBox(width: 10),
            trailing!,
          ] else if (onTap != null)
            Icon(finish.disclosureIcon, size: 18, color: tokens.inkMuted),
        ],
      ),
    );

    if (onTap == null) {
      return row;
    }

    return AppPressInkWell(
      onTap: onTap,
      borderRadius: finish.radius(tokens, AppSurfaceRole.row),
      child: row,
    );
  }
}
