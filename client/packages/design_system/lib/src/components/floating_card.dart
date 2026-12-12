import 'package:design_system/src/tokens/app_tokens.dart';
import 'package:material_ui/material_ui.dart';

class FloatingCard extends StatelessWidget {
  const FloatingCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.margin,
    this.borderRadius,
    this.backgroundColor,
    this.borderColor,
    this.onTap,
    this.onLongPress,
    this.elevated = true,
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

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final radius = borderRadius ?? tokens.radiusCard;
    final resolvedRadius = BorderRadius.circular(radius);

    Widget content = Padding(
      padding: padding,
      child: child,
    );

    if (onTap != null || onLongPress != null) {
      content = InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: resolvedRadius,
        splashColor: tokens.accentSoft,
        highlightColor: tokens.accentSoft.withValues(alpha: 0.45),
        child: content,
      );
    }

    return Container(
      margin: margin,
      decoration: BoxDecoration(
        color: backgroundColor ?? tokens.cardSurface,
        gradient: backgroundColor == null ? tokens.surfaceGradient : null,
        borderRadius: resolvedRadius,
        border: Border.all(
          color: borderColor ?? tokens.hairlineBorder,
          width: tokens.hairlineWidth,
        ),
        boxShadow: elevated
            ? <BoxShadow>[
                BoxShadow(
                  color: tokens.shadowColor,
                  blurRadius: 24,
                  spreadRadius: -4,
                  offset: const Offset(0, 10),
                ),
                BoxShadow(
                  color: tokens.shadowColor
                      .withValues(alpha: tokens.shadowColor.a * 0.6),
                  blurRadius: 4,
                  offset: const Offset(0, 1.5),
                ),
              ]
            : null,
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: resolvedRadius,
        clipBehavior: Clip.antiAlias,
        child: content,
      ),
    );
  }
}
