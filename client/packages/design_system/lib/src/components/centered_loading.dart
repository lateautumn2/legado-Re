import 'package:material_ui/material_ui.dart';

/// A busy indicator centered within the result area it is loading.
class CenteredLoading extends StatelessWidget {
  const CenteredLoading({super.key, this.semanticLabel = '加载中', this.color});

  final String semanticLabel;
  final Color? color;

  @override
  Widget build(BuildContext context) => Center(
    child: SizedBox.square(
      dimension: 28,
      child: CircularProgressIndicator(
        color: color,
        strokeWidth: 2.5,
        semanticsLabel: semanticLabel,
      ),
    ),
  );
}
