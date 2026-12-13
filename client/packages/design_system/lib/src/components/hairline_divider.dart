import 'package:design_system/src/theme/app_component_style.dart';
import 'package:design_system/src/tokens/app_tokens.dart';
import 'package:material_ui/material_ui.dart';

class HairlineDivider extends StatelessWidget {
  const HairlineDivider({
    super.key,
    this.axis = Axis.horizontal,
    this.indent = 0,
    this.endIndent = 0,
    this.color,
    this.structural = false,
  });

  final Axis axis;
  final double indent;
  final double endIndent;
  final Color? color;

  /// Page furniture is user-controlled and must survive style changes.
  final bool structural;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final resolvedColor = color ?? tokens.hairlineBorder;

    if (axis == Axis.vertical) {
      return Padding(
        padding: EdgeInsets.only(top: indent, bottom: endIndent),
        child: SizedBox(
          width: tokens.hairlineWidth,
          child: ColoredBox(color: resolvedColor),
        ),
      );
    }

    final style = AppComponentStyle.of(context);
    final decorative = !structural && color == null;
    if (decorative && !style.ruled) {
      return SizedBox(height: style.optionGap / 2);
    }
    final inset = decorative ? style.rowGutter : 0.0;
    return Padding(
      padding: EdgeInsetsDirectional.only(
        start: indent == 0 ? inset : indent,
        end: endIndent == 0 ? inset : endIndent,
      ),
      child: SizedBox(
        height: tokens.hairlineWidth,
        width: double.infinity,
        child: ColoredBox(color: resolvedColor),
      ),
    );
  }
}
