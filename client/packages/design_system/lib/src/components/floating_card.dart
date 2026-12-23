import 'package:design_system/src/theme/app_component_style.dart';
import 'package:design_system/src/theme/app_motion.dart';
import 'package:design_system/src/tokens/app_tokens.dart';
import 'package:material_ui/material_ui.dart';

class FloatingCard extends StatelessWidget {
  const FloatingCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppMetrics.cardInset),
    this.margin,
    this.borderRadius,
    this.backgroundColor,
    this.borderColor,
    this.onTap,
    this.onLongPress,
    this.elevated = true,
    this.role = AppSurfaceRole.card,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final double? borderRadius;
  final Color? backgroundColor;
  final Color? borderColor;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool elevated;
  final AppSurfaceRole role;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final finish = AppComponentStyle.of(context);
    final resolvedRadius = finish.radius(tokens, role, borderRadius);

    Widget content = Padding(padding: padding, child: child);

    if (onTap != null || onLongPress != null) {
      content = AppPressInkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: resolvedRadius,
        splashColor: tokens.accentSoft,
        highlightColor: tokens.accentSoft.withValues(alpha: 0.45),
        child: content,
      );
    }

    final face = finish.adorn(
      tokens,
      role,
      Material(
        type: MaterialType.transparency,
        borderRadius: resolvedRadius,
        clipBehavior: Clip.antiAlias,
        child: content,
      ),
      borderRadius: borderRadius,
      elevated: elevated,
    );
    return Container(
      margin: margin,
      decoration: finish.decoration(
        tokens,
        role,
        radius: borderRadius,
        color: backgroundColor,
        borderColor: borderColor,
        elevated: elevated,
      ),
      // Embedded fields opt out of their own outline. Draw one focus ring
      // around the entire control without moving the text or its icons.
      child: role == AppSurfaceRole.input && borderColor == null
          ? Focus(
              canRequestFocus: false,
              skipTraversal: true,
              child: Builder(
                builder: (context) => DecoratedBox(
                  position: DecorationPosition.foreground,
                  decoration: BoxDecoration(
                    borderRadius: resolvedRadius,
                    border: Focus.of(context).hasFocus
                        ? Border.all(color: tokens.accent, width: 1.5)
                        : null,
                  ),
                  child: face,
                ),
              ),
            )
          : face,
    );
  }
}
