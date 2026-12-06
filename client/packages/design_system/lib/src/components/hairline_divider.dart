import 'package:design_system/src/tokens/app_tokens.dart';
import 'package:material_ui/material_ui.dart';

class HairlineDivider extends StatelessWidget {
  const HairlineDivider({
    super.key,
    this.axis = Axis.horizontal,
    this.indent = 0,
    this.endIndent = 0,
    this.color,
  });

  final Axis axis;
  final double indent;
  final double endIndent;
  final Color? color;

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

    return Padding(
      padding: EdgeInsets.only(left: indent, right: endIndent),
      child: SizedBox(
        height: tokens.hairlineWidth,
        width: double.infinity,
        child: ColoredBox(color: resolvedColor),
      ),
    );
  }
}
