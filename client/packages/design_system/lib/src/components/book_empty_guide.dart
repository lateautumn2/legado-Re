import 'package:design_system/src/tokens/app_tokens.dart';
import 'package:material_ui/material_ui.dart';

class BookEmptyGuide extends StatelessWidget {
  const BookEmptyGuide({
    super.key,
    required this.bottomPadding,
    required this.title,
    required this.message,
    required this.action,
    required this.icon,
    required this.onTap,
    this.illustrationIcon = Icons.auto_stories_outlined,
    this.secondary,
  });

  final double bottomPadding;
  final String title;
  final String message;
  final String action;
  final IconData icon;
  final VoidCallback? onTap;
  final IconData illustrationIcon;
  final Widget? secondary;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final text = Theme.of(context).textTheme;
    return SliverFillRemaining(
      hasScrollBody: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(28, 24, 28, bottomPadding),
        child: Align(
          alignment: const Alignment(0, -.22),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 350),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ExcludeSemantics(
                  child: SizedBox(
                    width: 164,
                    height: 116,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        for (final side in [-1, 1, 0])
                          Transform.translate(
                            offset: Offset(36.0 * side, side == 0 ? -6 : 6),
                            child: Transform.rotate(
                              angle: side * .26,
                              child: Container(
                                width: 70,
                                height: 94,
                                padding: const EdgeInsets.all(5),
                                decoration: BoxDecoration(
                                  color: side == 0
                                      ? tokens.accent
                                      : Color.lerp(
                                          tokens.cardSurface,
                                          tokens.accent,
                                          side < 0 ? .22 : .42,
                                        ),
                                  borderRadius: BorderRadius.circular(9),
                                  border: Border.all(
                                    color: tokens.canvasBg,
                                    width: 2,
                                  ),
                                ),
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    border: Border.all(
                                      color: tokens.canvasBg.withValues(
                                        alpha: .45,
                                      ),
                                    ),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: side == 0
                                      ? Icon(
                                          illustrationIcon,
                                          color: tokens.canvasBg,
                                          size: 32,
                                        )
                                      : null,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: text.titleLarge,
                ),
                const SizedBox(height: 10),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: text.bodyMedium,
                ),
                if (onTap != null) ...[
                  const SizedBox(height: 24),
                  FilledButton.icon(
                    onPressed: onTap,
                    icon: Icon(icon, size: 20),
                    label: Text(action),
                    style: FilledButton.styleFrom(
                      textStyle: text.titleSmall,
                      minimumSize: const Size(172, 48),
                    ),
                  ),
                ],
                if (secondary != null) ...[
                  const SizedBox(height: 6),
                  secondary!,
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
